import 'dart:convert';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:file_picker/file_picker.dart';
import 'package:dio/dio.dart';
import 'package:pdfx/pdfx.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

 import '../models/import_models.dart';
import '../../../core/services/mistral_service.dart';
import '../../../core/services/groq_service.dart';

final importProvider = StateNotifierProvider<ImportNotifier, ImportState>((ref) {
  return ImportNotifier();
});

class ImportNotifier extends StateNotifier<ImportState> {
  ImportNotifier() : super(ImportState());

  final _mistralService = MistralService();
  final _groqService = GroqService();

  // -------------------------------------------------------------------
  // Constants & Patterns
  // -------------------------------------------------------------------

  // Patterns for local (RegExp) fallback
  // Strict: no I, O, Q (true VIN charset)
  static final _vinStrictRegex = RegExp(r'(?<![A-Z0-9])([A-HJ-NPR-Z0-9]{16}[A-HJ-NPR-Z0-9])(?![A-Z0-9])');

  // Relaxed: allow I, O, Q for OCR correction — but first char must be letter
  static final _vinRelaxedRegex = RegExp(r'(?<![A-Z0-9])([A-Z][A-Z0-9]{16})(?![A-Z0-9])');

  // -------------------------------------------------------------------
  // File Picking
  // -------------------------------------------------------------------

  Future<void> pickFiles() async {
    state = state.copyWith(phase: ImportPhase.selecting);

    try {
      final result = await FilePicker.platform.pickFiles(
        allowMultiple: true,
        type: FileType.custom,
        allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png', 'webp', 'docx', 'txt', 'csv'],
        withData: true,
      );

      if (result == null || result.files.isEmpty) {
        state = state.copyWith(phase: ImportPhase.idle);
        return;
      }

      final newFiles = result.files.map((f) => ImportFile(
        name: f.name,
        sizeBytes: f.size,
        path: f.path ?? '',
        platformFile: f,
      )).toList();

      state = state.copyWith(
        fileQueue: [...state.fileQueue, ...newFiles],
        phase: ImportPhase.idle,
      );
    } catch (e) {
      state = state.copyWith(
        errorMessage: 'Erreur lors de la sélection: $e',
        phase: ImportPhase.idle,
      );
    }
  }

  void removeFile(int index) {
    final newList = [...state.fileQueue];
    newList.removeAt(index);
    state = state.copyWith(fileQueue: newList);
  }

  // -------------------------------------------------------------------
  // Main Processing Loop (Hybrid)
  // -------------------------------------------------------------------

  Future<void> processQueue() async {
    if (state.fileQueue.isEmpty) return;

    state = state.copyWith(
      phase: ImportPhase.processing,
      totalProgress: 0.0,
      errorMessage: null,
      reviewItems: [], 
    );

    final List<ExtractedVehicle> allExtracted = [];

    for (int i = 0; i < state.fileQueue.length; i++) {
        final file = state.fileQueue[i];
        if (file.status == FileStatus.done || file.status == FileStatus.processing) continue;

        _updateFile(i, status: FileStatus.processing, progress: 0.1);
        
        try {
            final bytes = file.platformFile.bytes;
            if (bytes == null) throw Exception('Impossible de lire les octets');

            final extension = file.name.split('.').last.toLowerCase();
            String fullMarkdown = '';
            List<ExtractedVehicle> localResults = [];

            // --- STAGE 1: LOCAL PASS ---
            state = state.copyWith(processingStep: '${file.name}: Détection locale...');
            
            if (extension == 'docx') {
                final text = await _extractTextFromDocx(bytes);
                localResults = _extractVehiclesLocally(text, file.name);
                fullMarkdown = text;
            } else if (['txt', 'csv'].contains(extension)) {
                final text = utf8.decode(bytes, allowMalformed: true);
                localResults = _extractVehiclesLocally(text, file.name);
                fullMarkdown = text;
            }

            // --- STAGE 2: AI PASS ---
            List<ExtractedVehicle> aiResults = [];
            bool isVisualDocument = extension == 'pdf' || ['jpg', 'jpeg', 'png', 'webp'].contains(extension);

            if (isVisualDocument) {
                state = state.copyWith(processingStep: '${file.name}: Analyse IA (OCR)...');
                
                try {
                    String aiMarkdown = '';
                    if (extension == 'pdf') {
                        // Render PDF to images for OCR
                        final base64Pages = await _renderPdfToBase64Images(bytes, file.name);
                        if (base64Pages.isNotEmpty) {
                          for (int j = 0; j < base64Pages.length; j++) {
                              _updateFile(i, progress: (j + 1) / base64Pages.length * 0.7);
                              final md = await _mistralService.performOcr(base64Pages[j], 'image/jpeg');
                              aiMarkdown += '--- PAGE ${j + 1} ---\n$md\n\n';
                          }
                        } else {
                          // If rendering failed, use text extraction if available
                          aiMarkdown = fullMarkdown;
                        }
                    } else {
                        final compressed = await _compressImage(bytes);
                        final b64 = base64Encode(compressed);
                        final mime = extension == 'png' ? 'image/png' : 'image/jpeg';
                        aiMarkdown = await _mistralService.performOcr(b64, mime);
                    }

                    if (aiMarkdown.isNotEmpty) {
                        state = state.copyWith(processingStep: '${file.name}: Extraction IA...');
                        final categories = await _getCompanyCategories();
                        final categoriesJson = jsonEncode(categories);
                        final groqResponse = await _groqService.extractVehicles(aiMarkdown, categoriesJson);
                        
                        final list = groqResponse['vehicles'] as List? ?? [];
                        aiResults = list.map((v) => ExtractedVehicle.fromJson(v, file.name)).toList();
                    }
                } catch (e, stackTrace) {
                    debugPrint('AI Phase EXCEPTION: $e\n$stackTrace');
                    _updateFile(i,
                      status: FileStatus.error,
                      errorMessage: 'AI: ${e.toString()}',
                    );
                    rethrow;
                }
            } else if (fullMarkdown.isNotEmpty) {
                // Text models refinement
                try {
                    state = state.copyWith(processingStep: '${file.name}: Raffinement IA...');
                    final categoriesJson = jsonEncode(await _getCompanyCategories());
                    final groqResponse = await _groqService.extractVehicles(fullMarkdown, categoriesJson);
                    final list = groqResponse['vehicles'] as List? ?? [];
                    aiResults = list.map((v) => ExtractedVehicle.fromJson(v, file.name)).toList();
                } catch (e, stackTrace) {
                    debugPrint('AI Refinement EXCEPTION: $e\n$stackTrace');
                }
            }

            // --- STAGE 3: MERGE ---
            final merged = _mergeResults(localResults, aiResults);
            
            if (merged.isEmpty) {
                _updateFile(i, status: FileStatus.empty, vehiclesFound: 0, progress: 1.0);
            } else {
                allExtracted.addAll(merged);
                _updateFile(i, status: FileStatus.done, vehiclesFound: merged.length, progress: 1.0);
            }

        } catch (e, stackTrace) {
            debugPrint('File ${file.name} EXCEPTION: $e\n$stackTrace');
            _updateFile(i,
              status: FileStatus.error,
              errorMessage: 'Erreur: ${e.toString()}',
            );
        }

        state = state.copyWith(totalProgress: (i + 1) / state.fileQueue.length);
    }

    state = state.copyWith(
        phase: ImportPhase.reviewing,
        reviewItems: allExtracted,
    );
  }

  // -------------------------------------------------------------------
  // Local (RegExp) Engine
  // -------------------------------------------------------------------

  List<ExtractedVehicle> _extractVehiclesLocally(String text, String sourceFileName) {
    final Set<String> seenVins = {};
    final List<ExtractedVehicle> vehicles = [];

    // Improved local matching
    final allMatches = [
      ..._vinStrictRegex.allMatches(text),
      ..._vinRelaxedRegex.allMatches(text),
    ];

    for (final match in allMatches) {
      final rawVin = match.group(0)!;
      final normalised = _normaliseVin(rawVin);
      
      if (normalised != null && !seenVins.contains(normalised)) {
        seenVins.add(normalised);
        vehicles.add(ExtractedVehicle(
          vin: normalised,
          vessel: _extractVesselLocally(text),
          model: _extractModelNearVin(text, match.start),
          type: 'recente',
          sourceFileName: sourceFileName,
          vinValid: true,
        ));
      }
    }

    return vehicles;
  }

  String? _extractVesselLocally(String text) {
    final vesselRegex = RegExp(
      r'(?:vessel|navire|ocean\s*vessel|v/v)\s*[:\-]?\s*([A-Z0-9][A-Z0-9\s\.\-]{2,30})',
      caseSensitive: false,
    );
    final match = vesselRegex.firstMatch(text);
    return match?.group(1)?.trim();
  }

  String? _extractModelNearVin(String text, int vinStart) {
    final contextStart = (vinStart - 100).clamp(0, text.length);
    final contextEnd = (vinStart + 100).clamp(0, text.length);
    final context = text.substring(contextStart, contextEnd);

    final modelRegex = RegExp(
      r'(?:model|modèle|marca|brand)\s*[:\-]?\s*([A-Z0-9][A-Z0-9\s\-]{2,20})',
      caseSensitive: false,
    );
    final match = modelRegex.firstMatch(context);
    return match?.group(1)?.trim();
  }

  // -------------------------------------------------------------------
  // Format Specific Helpers
  // -------------------------------------------------------------------

  Future<List<String>> _renderPdfToBase64Images(Uint8List pdfBytes, String fileName) async {
    try {
      final document = await PdfDocument.openData(pdfBytes);
      final List<String> base64Images = [];
      // Only First 5 pages for cost/speed
      final maxPages = document.pagesCount > 5 ? 5 : document.pagesCount;
      for (int i = 0; i < maxPages; i++) {
        final page = await document.getPage(i + 1);
        final image = await page.render(width: page.width * 2.0, height: page.height * 2.0, format: PdfPageImageFormat.jpeg, quality: 85);
        if (image != null) {
          base64Images.add(base64Encode(image.bytes));
        }
        await page.close();
      }
      await document.close();
      return base64Images;
    } catch (e) {
      if (kDebugMode) debugPrint('PDF Render failed: $e');
      return [];
    }
  }


  Future<String> _extractTextFromDocx(Uint8List bytes) async {
    try {
      final archive = ZipDecoder().decodeBytes(bytes);
      final docFile = archive.findFile('word/document.xml');
      if (docFile == null) return '';
      final xml = XmlDocument.parse(utf8.decode(docFile.content as List<int>));
      return xml.findAllElements('w:t').map((e) => e.innerText).join(' ');
    } catch (_) { return ''; }
  }

  Future<Uint8List> _compressImage(Uint8List bytes) async {
    if (kIsWeb) return bytes;
    try {
      return await FlutterImageCompress.compressWithList(bytes, quality: 80, minWidth: 1200, minHeight: 1200);
    } catch (_) { return bytes; }
  }

  // -------------------------------------------------------------------
  // VIN & Results Management
  // -------------------------------------------------------------------

  String? _normaliseVin(String? raw) {
    if (raw == null || raw.isEmpty) return null;

    // Take only the part before / (strips engine number suffix)
    String v = raw.split('/').first.trim().toUpperCase();

    // Remove spaces, dashes and other non-alphanumeric chars
    v = v.replaceAll(RegExp(r'[^A-Z0-9]'), '');

    // Fix common OCR substitutions BEFORE length check
    v = v.replaceAll('O', '0').replaceAll('I', '1').replaceAll('Q', '0');

    // Must be exactly 17 chars after normalisation
    if (v.length != 17) {
      if (kDebugMode) debugPrint('[VIN] Rejected: "$raw" → "$v" (${v.length} chars)');
      return null;
    }

    // First character of a VIN must be a letter (WMI world manufacturer)
    if (RegExp(r'^[0-9]').hasMatch(v)) {
      if (kDebugMode) debugPrint('[VIN] Rejected (starts with digit): $v');
      return null;
    }

    return v;
  }

  List<ExtractedVehicle> _mergeResults(List<ExtractedVehicle> local, List<ExtractedVehicle> ai) {
    final Map<String, ExtractedVehicle> merged = {};
    for (final v in ai) {
      if (v.vin != null) merged[v.vin!] = v;
    }
    for (final v in local) {
      if (v.vin != null && !merged.containsKey(v.vin)) {
        merged[v.vin!] = v;
      } else if (v.vin != null && merged.containsKey(v.vin)) {
        // Enrich AI result with local vessel/model if AI missed them
        if (merged[v.vin!]!.vessel == null) merged[v.vin!]!.vessel = v.vessel;
        if (merged[v.vin!]!.model == null) merged[v.vin!]!.model = v.model;
      }
    }
    return merged.values.toList();
  }

  // -------------------------------------------------------------------
  // Helpers
  // -------------------------------------------------------------------

  Future<List<Map<String, dynamic>>> _getCompanyCategories() async {
    try {
      final supabase = Supabase.instance.client;
      final session = supabase.auth.currentSession;
      if (session == null) return [];

      final response = await supabase
          .from('vehicle_categories')
          .select('id, name, keywords')
          .order('name');

      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      if (kDebugMode) debugPrint('[IMPORT] Failed to fetch categories: $e');
      return [];
    }
  }

  void _updateFile(int index, {FileStatus? status, String? errorMessage, int? vehiclesFound, double? progress}) {
    final newList = [...state.fileQueue];
    newList[index] = newList[index].copyWith(
      status: status, errorMessage: errorMessage, vehiclesFound: vehiclesFound, progress: progress);
    state = state.copyWith(fileQueue: newList);
  }

  void toggleSelection(int index) {
    final newList = [...state.reviewItems];
    newList[index].selected = !newList[index].selected;
    state = state.copyWith(reviewItems: newList);
  }

  void updateReviewItem(int index, {String? model, String? vessel, String? category}) {
    final newList = [...state.reviewItems];
    if (model != null) newList[index].model = model;
    if (vessel != null) newList[index].vessel = vessel;
    if (category != null) newList[index].suggestedCategory = category;
    state = state.copyWith(reviewItems: newList);
  }

  Future<void> importSelected() async {
    final selected = state.reviewItems.where((v) => v.selected && v.vinValid).toList();
    if (selected.isEmpty) return;

    state = state.copyWith(phase: ImportPhase.importing, errorMessage: null);

    final supabase = Supabase.instance.client;
    final List<String> failedVins = [];
    int successCount = 0;

    final companyId = supabase.auth.currentUser?.id; // TODO: Ensure correct companyId retrieval

    for (final vehicle in selected) {
      try {
        // 1. Upsert vessel
        String? vesselId;
        if (vehicle.vessel != null && vehicle.vessel!.isNotEmpty) {
          final vesselResponse = await supabase
              .from('vessels')
              .upsert(
                {'company_id': companyId, 'name': vehicle.vessel},
                onConflict: 'company_id,name',
              )
              .select('id')
              .single();
          vesselId = vesselResponse['id'] as String?;
        }

        // 2. Resolve category id
        String? categoryId;
        if (vehicle.suggestedCategory != null) {
          final catResponse = await supabase
              .from('vehicle_categories')
              .select('id')
              .eq('name', vehicle.suggestedCategory!)
              .maybeSingle();
          categoryId = catResponse?['id'] as String?;
        }

        // 3. Upsert vehicle
        if (vehicle.vin != null && vehicle.vin!.length == 17) {
          await supabase.from('vehicles').upsert({
            'vin': vehicle.vin,
            'company_id': companyId,
            'vessel_id': vesselId,
            'category_id': categoryId,
            'model': vehicle.model,
            'state': (vehicle.reserveMatched ?? false) ? 'found' : 'pending',
            'reserve_matched': vehicle.reserveMatched,
          }, onConflict: 'vin,company_id');
          successCount++;
        }
      } catch (e) {
        if (kDebugMode) debugPrint('[IMPORT] Failed to insert ${vehicle.vin}: $e');
        if (vehicle.vin != null) failedVins.add(vehicle.vin!);
      }
    }

    // Run reserve auto-match
    final newVins = selected
        .where((v) => v.vin != null && !failedVins.contains(v.vin))
        .map((v) => v.vin!)
        .toList();

    if (newVins.isNotEmpty && companyId != null) {
      try {
        await supabase.rpc('match_reserve_on_import', params: {
          'p_company_id': companyId,
          'p_vins': newVins,
        });
      } catch (e) {
        if (kDebugMode) debugPrint('[IMPORT] Reserve match RPC failed: $e');
      }
    }

    state = state.copyWith(
      phase: ImportPhase.done,
      importedCount: successCount,
      failedVins: failedVins,
    );
  }
}
