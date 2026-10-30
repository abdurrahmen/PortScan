import 'dart:convert';
import 'dart:io';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:file_picker/file_picker.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

import '../models/import_models.dart';
import '../../../core/services/gemini_service.dart';
import '../../../core/services/session_service.dart';
import '../../../core/services/push_notification_service.dart';
import '../../../core/utils/vin_utils.dart';
import '../../../data/repositories/vehicle_repository.dart';
import '../../../data/repositories/vessel_repository.dart';

final importProvider = StateNotifierProvider<ImportNotifier, ImportState>((ref) {
  return ImportNotifier(ref);
});

class ImportNotifier extends StateNotifier<ImportState> {
  ImportNotifier(this._ref) : super(ImportState());

  final Ref _ref;

  // GeminiService is constructed lazily per-queue-run so it always picks
  // up the latest key (from Supabase companies table or .env.local fallback).
  // Do NOT cache it as a final field.

  String? get _companyId {
    final session = _ref.read(sessionProvider);
    if (session == null || session.companyId.isEmpty) return null;
    return session.companyId;
  }

  /// Reset the import flow to its initial state (used for cancellation).
  void resetState() {
    state = ImportState();
  }

  // ──────────────────────────────────────────────────────────────────────
  // Regex fallback patterns (Stage 1 — still runs for .docx/.txt/.csv)
  // ──────────────────────────────────────────────────────────────────────

  // Strict: no I, O, Q (true VIN charset)
  static final _vinStrictRegex =
      RegExp(r'(?<![A-Z0-9])([A-HJ-NPR-Z0-9]{16}[A-HJ-NPR-Z0-9])(?![A-Z0-9])');

  // Relaxed: allow I, O, Q for OCR correction — but first char must be letter
  static final _vinRelaxedRegex =
      RegExp(r'(?<![A-Z0-9])([A-Z][A-Z0-9]{16})(?![A-Z0-9])');

  // ──────────────────────────────────────────────────────────────────────
  // File Picking & Ingestion
  // ──────────────────────────────────────────────────────────────────────

  /// Adds a list of [XFile]s to the queue (from file_selector or drag-and-drop).
  Future<void> addXFiles(List<XFile> files) async {
    if (files.isEmpty) return;
    state = state.copyWith(errorMessage: null);

    const allowedExtensions = {'pdf', 'jpg', 'jpeg', 'png', 'webp', 'docx', 'txt', 'csv'};
    final List<ImportFile> newFiles = [];

    for (final f in files) {
      final ext = f.name.split('.').last.toLowerCase();
      if (!allowedExtensions.contains(ext)) {
        continue;
      }

      try {
        final bytes = await f.readAsBytes();
        final length = bytes.length;
        newFiles.add(ImportFile(
          name: f.name,
          sizeBytes: length,
          path: kIsWeb ? '' : f.path,
          platformFile: PlatformFile(
            name: f.name,
            size: length,
            path: kIsWeb ? null : f.path,
            bytes: bytes,
          ),
        ));
      } catch (e) {
        debugPrint('[IMPORT] Impossible de lire le fichier "${f.name}": $e');
      }
    }

    if (newFiles.isEmpty) {
      state = state.copyWith(
        errorMessage: 'Aucun fichier compatible sélectionné (formats acceptés: PDF, Images, DOCX, TXT, CSV).',
      );
      return;
    }

    state = state.copyWith(
      fileQueue: [...state.fileQueue, ...newFiles],
      phase: ImportPhase.idle,
    );
  }

  Future<void> pickFiles() async {
    state = state.copyWith(phase: ImportPhase.selecting, errorMessage: null);

    try {
      // 1. Try file_selector first (native & standard on Web and Desktop: Linux, macOS, Windows)
      List<XFile> files = [];
      try {
        const typeGroup = XTypeGroup(
          label: 'Documents & Images',
          extensions: ['pdf', 'jpg', 'jpeg', 'png', 'webp', 'docx', 'txt', 'csv'],
        );
        files = await openFiles(acceptedTypeGroups: const [typeGroup]);
      } catch (e) {
        debugPrint('[IMPORT] file_selector openFiles failed: $e');
      }

      if (files.isNotEmpty) {
        await addXFiles(files);
        return;
      }

      // If user cancelled on Web or Desktop, simply return to idle
      if (kIsWeb ||
          defaultTargetPlatform == TargetPlatform.linux ||
          defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.macOS) {
        state = state.copyWith(phase: ImportPhase.idle);
        return;
      }

      // 2. Mobile fallback (Android / iOS):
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

      final List<ImportFile> newFiles = [];
      for (final f in result.files) {
        Uint8List? bytes = f.bytes;
        if (!kIsWeb && (bytes == null || bytes.isEmpty) && (f.path != null && f.path!.isNotEmpty)) {
          try {
            final ioFile = File(f.path!);
            if (await ioFile.exists()) {
              bytes = await ioFile.readAsBytes();
            }
          } catch (e) {
            debugPrint('[IMPORT] Impossible de lire les octets depuis ${f.path}: $e');
          }
        }

        newFiles.add(ImportFile(
          name: f.name,
          sizeBytes: f.size,
          path: f.path ?? '',
          platformFile: PlatformFile(
            name: f.name,
            size: f.size,
            path: f.path,
            bytes: bytes,
          ),
        ));
      }

      state = state.copyWith(
        fileQueue: [...state.fileQueue, ...newFiles],
        phase: ImportPhase.idle,
      );
    } catch (e) {
      debugPrint('[IMPORT] Erreur lors de la sélection des fichiers: $e');
      String msg = 'Erreur lors de la sélection: $e';
      if (e.toString().contains('zenity') || e.toString().contains('kdialog')) {
        msg = 'Outil de sélection absent sur Linux. Installez zenity ("sudo pacman -S zenity" ou "sudo apt install zenity").';
      }
      state = state.copyWith(
        errorMessage: msg,
        phase: ImportPhase.idle,
      );
    }
  }

  void removeFile(int index) {
    final newList = [...state.fileQueue];
    newList.removeAt(index);
    state = state.copyWith(fileQueue: newList);
  }

  /// Updates the transiteur name for a specific file in the queue.
  void setFileTransiteur(int index, String transiteur) {
    final newList = [...state.fileQueue];
    newList[index] = newList[index].copyWith(transiteur: transiteur);
    state = state.copyWith(fileQueue: newList);
  }

  /// Returns true if every file in the queue has a non-empty transiteur.
  bool get allFilesHaveTransiteur =>
      state.fileQueue.isNotEmpty &&
      state.fileQueue.every((f) => f.transiteur.trim().isNotEmpty);

  // ──────────────────────────────────────────────────────────────────────
  // Main Processing Loop
  // ──────────────────────────────────────────────────────────────────────

  Future<void> processQueue() async {
    if (state.fileQueue.isEmpty) return;

    state = state.copyWith(
      phase: ImportPhase.processing,
      totalProgress: 0.0,
      errorMessage: null,
      reviewItems: [],
    );

    // Resolve the Gemini key once per queue run (Supabase key > .env fallback).
    final resolvedKey = await _resolveGeminiKey();
    final geminiService = GeminiService(apiKey: resolvedKey);

    final List<ExtractedVehicle> allExtracted = [];

    for (int i = 0; i < state.fileQueue.length; i++) {
      final file = state.fileQueue[i];
      if (file.status == FileStatus.done || file.status == FileStatus.processing) {
        continue;
      }

      _updateFile(i, status: FileStatus.processing, progress: 0.1);

      try {
        Uint8List? bytes = file.platformFile.bytes;
        if (!kIsWeb && (bytes == null || bytes.isEmpty) && file.path.isNotEmpty) {
          try {
            final ioFile = File(file.path);
            if (await ioFile.exists()) {
              bytes = await ioFile.readAsBytes();
            }
          } catch (e) {
            debugPrint('[IMPORT] Impossible de lire le fichier "${file.path}": $e');
          }
        }

        if (bytes == null || bytes.isEmpty) {
          throw GeminiException(
            code: 0,
            kind: GeminiErrorKind.badRequest,
            message: '❌ Impossible de lire "${file.name}" (${_formatSize(file.sizeBytes)}). '
                'Le fichier est peut-être vide ou corrompu. Essayez de le resélectionner.',
          );
        }

        final extension = file.name.split('.').last.toLowerCase();
        String fullMarkdown = '';
        List<ExtractedVehicle> localResults = [];

        // ── STAGE 1: Local regex pass (free, offline, instant) ────────────
        // Runs for text-based formats only.  Provides fallback VINs and
        // enriches AI results in the merge step.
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

        // ── STAGE 2: Single Gemini call ────────────────────────────────────
        // One call per file — no page-by-page loop, no separate OCR stage.
        List<ExtractedVehicle> aiResults = [];
        final isVisualDocument = extension == 'pdf' ||
            ['jpg', 'jpeg', 'png', 'webp'].contains(extension);

        try {
          final categoriesJson = jsonEncode(await _getCompanyCategories());
          Map<String, dynamic> geminiResponse;

          if (isVisualDocument) {
            // PDF or image — send the whole file directly; Gemini reads natively.
            state = state.copyWith(
                processingStep: '${file.name}: Analyse avec Gemini...');

            final String mimeType;
            final Uint8List dataToSend;

            if (extension == 'pdf') {
              mimeType = 'application/pdf';
              dataToSend = bytes; // send raw PDF — no per-page rendering needed
            } else {
              mimeType = extension == 'png' ? 'image/png' : 'image/jpeg';
              dataToSend = await _compressImage(bytes);
            }

            geminiResponse = await geminiService.extractVehiclesFromDocument(
              fileBytes: dataToSend,
              mimeType: mimeType,
              categoriesJson: categoriesJson,
            );
          } else if (fullMarkdown.isNotEmpty) {
            // docx/txt/csv — already have text, send it directly.
            state = state.copyWith(
                processingStep: '${file.name}: Analyse avec Gemini...');
            geminiResponse = await geminiService.extractVehiclesFromText(
              text: fullMarkdown,
              categoriesJson: categoriesJson,
            );
          } else {
            geminiResponse = {'vehicles': []};
          }

          final list = geminiResponse['vehicles'] as List? ?? [];
          aiResults = list
              .map((v) => ExtractedVehicle.fromJson(v as Map<String, dynamic>, file.name))
              .toList();

          // Stamp the per-file transiteur onto every vehicle extracted from
          // this file. Overrides any transiteur Gemini may have extracted,
          // since the user entered it explicitly.
          if (file.transiteur.isNotEmpty) {
            for (final v in aiResults) {
              v.transiteur = file.transiteur;
            }
            for (final v in localResults) {
              v.transiteur = file.transiteur;
            }
          }
        } catch (e, stackTrace) {
          final errorMsg = _describeError(e);
          if (kDebugMode) {
            debugPrint('[GEMINI] Extraction failed for ${file.name}: $errorMsg\n$stackTrace');
          }
          // Don't rethrow — let local results survive even if AI fails.
          if (localResults.isEmpty) {
            _updateFile(i, status: FileStatus.error, errorMessage: errorMsg);
            state = state.copyWith(
                totalProgress: (i + 1) / state.fileQueue.length);
            continue;
          }
        }

        // ── STAGE 3: Merge local + AI results ─────────────────────────────
        final merged = _mergeResults(localResults, aiResults);

        if (merged.isEmpty) {
          _updateFile(i, status: FileStatus.empty, vehiclesFound: 0, progress: 1.0);
        } else {
          allExtracted.addAll(merged);
          _updateFile(i, status: FileStatus.done, vehiclesFound: merged.length, progress: 1.0);
        }
      } catch (e, stackTrace) {
        final errorMsg = _describeError(e);
        if (kDebugMode) {
          debugPrint('[IMPORT] File ${file.name} ERROR: $errorMsg\n$stackTrace');
        }
        _updateFile(i, status: FileStatus.error, errorMessage: errorMsg);
      }

      state = state.copyWith(totalProgress: (i + 1) / state.fileQueue.length);
    }

    final enriched = await _enrichReviewItems(allExtracted);

    state = state.copyWith(
      phase: ImportPhase.reviewing,
      reviewItems: enriched,
    );
  }

  // ──────────────────────────────────────────────────────────────────────
  // Key resolution
  // ──────────────────────────────────────────────────────────────────────

  /// Prefers the key stored in the companies table (boss-editable via Settings).
  /// Falls back to GEMINI_API_KEY in .env.local.
  Future<String> _resolveGeminiKey() async {
    try {
      final companyId = _companyId;
      if (companyId != null) {
        final supabase = Supabase.instance.client;
        final company = await supabase
            .from('companies')
            .select('gemini_api_key')
            .eq('id', companyId)
            .maybeSingle();
        final storedKey = company?['gemini_api_key'] as String?;
        if (storedKey != null && storedKey.isNotEmpty) {
          if (kDebugMode) debugPrint('[GEMINI] Using key from companies table');
          return storedKey;
        }
      }
    } catch (_) {}
    if (kDebugMode) debugPrint('[GEMINI] Using key from .env.local');
    return dotenv.env['GEMINI_API_KEY'] ?? '';
  }

  // ──────────────────────────────────────────────────────────────────────
  // Enrichment (unchanged)
  // ──────────────────────────────────────────────────────────────────────

  Future<List<ExtractedVehicle>> _enrichReviewItems(
      List<ExtractedVehicle> items) async {
    final companyId = _companyId;
    if (companyId == null) return items;

    final supabase = Supabase.instance.client;
    final Set<String> existingVins = {};
    final Set<String> reserveVins = {};

    try {
      final existing = await supabase
          .from('vehicles')
          .select('vin')
          .eq('company_id', companyId);
      for (final row in existing as List) {
        existingVins.add(row['vin'] as String);
      }

      final reserve = await supabase
          .from('reserve_inspections')
          .select('vin')
          .eq('company_id', companyId)
          .eq('state', 'captured');
      for (final row in reserve as List) {
        final vin = row['vin'] as String?;
        if (vin != null) reserveVins.add(vin);
      }
    } catch (e) {
      if (kDebugMode) debugPrint('[IMPORT] Enrichment failed: $e');
    }

    return items.map((v) {
      final normalised = v.vin != null ? VinUtils.normalise(v.vin) : null;
      v.vin = normalised;
      v.vinValid = normalised != null && normalised.length == 17;
      if (normalised != null) {
        v.alreadyExists = existingVins.contains(normalised);
        v.reserveMatched = reserveVins.contains(normalised);
      }
      return v;
    }).toList();
  }

  // ──────────────────────────────────────────────────────────────────────
  // Local (RegExp) Engine — unchanged
  // ──────────────────────────────────────────────────────────────────────

  List<ExtractedVehicle> _extractVehiclesLocally(
      String text, String sourceFileName) {
    final Set<String> seenVins = {};
    final List<ExtractedVehicle> vehicles = [];

    final allMatches = [
      ..._vinStrictRegex.allMatches(text),
      ..._vinRelaxedRegex.allMatches(text),
    ];

    for (final match in allMatches) {
      final rawVin = match.group(0)!;
      final normalised = VinUtils.normalise(rawVin);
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
    return vesselRegex.firstMatch(text)?.group(1)?.trim();
  }

  String? _extractModelNearVin(String text, int vinStart) {
    final contextStart = (vinStart - 100).clamp(0, text.length);
    final contextEnd = (vinStart + 100).clamp(0, text.length);
    final context = text.substring(contextStart, contextEnd);
    final modelRegex = RegExp(
      r'(?:model|modèle|marca|brand)\s*[:\-]?\s*([A-Z0-9][A-Z0-9\s\-]{2,20})',
      caseSensitive: false,
    );
    final candidate = modelRegex.firstMatch(context)?.group(1)?.trim();
    return looksLikeGarbageModelCode(candidate) ? null : candidate;
  }

  // ──────────────────────────────────────────────────────────────────────
  // Format-specific helpers — unchanged (docx, image compression)
  // ──────────────────────────────────────────────────────────────────────

  Future<String> _extractTextFromDocx(Uint8List bytes) async {
    try {
      // Offload heavy zip decompression & XML DOM parsing to a background isolate
      return await compute(_parseDocxBytesSync, bytes);
    } catch (e) {
      if (kDebugMode) debugPrint('[IMPORT] DOCX extraction failed: $e');
      return '';
    }
  }

  Future<Uint8List> _compressImage(Uint8List bytes) async {
    if (kIsWeb) return bytes;
    try {
      return await FlutterImageCompress.compressWithList(
          bytes, quality: 80, minWidth: 1200, minHeight: 1200);
    } catch (_) {
      return bytes;
    }
  }



  List<ExtractedVehicle> _mergeResults(
      List<ExtractedVehicle> local, List<ExtractedVehicle> ai) {
    final Map<String, ExtractedVehicle> merged = {};
    for (final v in ai) {
      if (v.vin != null) merged[v.vin!] = v;
    }
    for (final v in local) {
      if (v.vin != null && !merged.containsKey(v.vin)) {
        merged[v.vin!] = v;
      } else if (v.vin != null && merged.containsKey(v.vin)) {
        if (merged[v.vin!]!.vessel == null) merged[v.vin!]!.vessel = v.vessel;
        if (merged[v.vin!]!.model == null) merged[v.vin!]!.model = v.model;
      }
    }
    return merged.values.toList();
  }

  // ──────────────────────────────────────────────────────────────────────
  // Helpers
  // ──────────────────────────────────────────────────────────────────────

  Future<List<Map<String, dynamic>>> _getCompanyCategories() async {
    try {
      final companyId = _companyId;
      if (companyId == null) return [];
      final supabase = Supabase.instance.client;
      final response = await supabase
          .from('vehicle_categories')
          .select('id, name, keywords')
          .eq('company_id', companyId)
          .order('name');
      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      if (kDebugMode) debugPrint('[IMPORT] Failed to fetch categories: $e');
      return [];
    }
  }

  /// Formats a byte count as a human-readable size (e.g. "2.4 MB").
  String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
  }

  /// Converts any exception into a specific, user-readable message.
  /// Handles [GeminiException] with typed error kinds first,
  /// then falls back to string-based matching for other exceptions.
  String _describeError(Object e) {
    // ── Typed Gemini errors (most precise) ──────────────────────────────
    if (e is GeminiException) {
      return e.message; // Already fully human-readable from GeminiService
    }

    final raw = e.toString();

    // ── File-level errors ────────────────────────────────────────────────
    if (raw.contains('Impossible de lire') ||
        raw.contains('octets') ||
        raw.contains('bytes == null') ||
        raw.contains('null check')) {
      return '❌ Lecture impossible : le fichier ne peut pas être lu. '
          'Essayez de le resélectionner ou vérifiez qu\'il n\'est pas corrompu.';
    }

    // ── Clé manquante ────────────────────────────────────────────────────
    if (raw.contains('GEMINI_API_KEY') ||
        raw.contains('manquante') ||
        raw.contains('Paramètres')) {
      return '🔑 Clé Gemini manquante. '
          'Ajoutez GEMINI_API_KEY dans .env.local ou via Paramètres → Clé API Gemini.';
    }

    // ── Auth / key invalid ───────────────────────────────────────────────
    if (raw.contains('401') || raw.contains('403') ||
        raw.contains('invalide') || raw.contains('expirée')) {
      return '🔑 Clé Gemini invalide ou expirée. '
          'Mettez à jour votre clé dans Paramètres → Clé API Gemini.';
    }

    // ── Quota / rate limit ───────────────────────────────────────────────
    if (raw.contains('429') || raw.contains('quota') ||
        raw.contains('Quota') || raw.contains('rate') ||
        raw.contains('RESOURCE_EXHAUSTED')) {
      return '⏳ Quota Gemini atteint (429). '
          'Patientez quelques secondes puis réessayez. '
          'Vérifiez votre quota sur aistudio.google.com.';
    }

    // ── File too large ───────────────────────────────────────────────────
    if (raw.contains('413') || raw.contains('trop volumineux') ||
        raw.contains('too large') || raw.contains('REQUEST_TOO_LARGE')) {
      return '📦 Fichier trop volumineux pour l\'API Gemini. '
          'Compressez le PDF ou découpez-le en parties (max ~20 MB).';
    }

    // ── Bad request (protected PDF, unsupported format) ──────────────────
    if (raw.contains('400') || raw.contains('INVALID_ARGUMENT') ||
        raw.contains('invalide') && raw.contains('requête')) {
      return '⚠️ Le fichier n\'a pas pu être traité. '
          'Vérifiez qu\'il n\'est pas protégé par un mot de passe '
          'et que le format est bien PDF, JPEG, PNG ou WEBP.';
    }

    // ── Google server error ──────────────────────────────────────────────
    if (raw.contains('500') || raw.contains('503') ||
        raw.contains('serveur') || raw.contains('INTERNAL') ||
        raw.contains('UNAVAILABLE')) {
      return '🌐 Erreur serveur Google. Réessayez dans quelques instants.';
    }

    // ── Timeout ──────────────────────────────────────────────────────────
    if (raw.contains('TimeoutException') || raw.contains('timeout') ||
        raw.contains('Délai')) {
      return '⏱️ Délai d\'attente dépassé. '
          'Le fichier est peut-être trop volumineux ou votre connexion est lente. '
          'Réessayez avec une connexion plus rapide.';
    }

    // ── Network ──────────────────────────────────────────────────────────
    if (raw.contains('SocketException') || raw.contains('ClientException') ||
        raw.contains('réseau') || raw.contains('connection') ||
        raw.contains('NetworkException')) {
      return '📡 Pas de connexion réseau. '
          'Vérifiez votre WiFi ou données mobiles puis réessayez.';
    }

    // ── Document blocked by safety filters ───────────────────────────────
    if (raw.contains('blockReason') || raw.contains('rejeté') ||
        raw.contains('SAFETY') || raw.contains('PROHIBITED')) {
      return '🚫 Document rejeté par les filtres Gemini. '
          'Le contenu du fichier a déclenché un filtre de sécurité.';
    }

    // ── DOCX/XML parse failure ───────────────────────────────────────────
    if (raw.contains('XmlParserException') || raw.contains('word/document') ||
        raw.contains('ZipDecoder')) {
      return '📄 Impossible de lire le fichier DOCX. '
          'Le fichier est peut-être corrompu ou n\'est pas un vrai DOCX.';
    }

    // ── Fallback — show the raw message but clean it up ──────────────────
    final clean = raw
        .replaceFirst('Exception: ', '')
        .replaceFirst('FormatException: ', '')
        .trim();
    return clean.isNotEmpty ? clean : 'Erreur inconnue. Réessayez.';
  }

  void _updateFile(int index,
      {FileStatus? status,
      String? errorMessage,
      int? vehiclesFound,
      double? progress}) {
    final newList = [...state.fileQueue];
    newList[index] = newList[index].copyWith(
        status: status,
        errorMessage: errorMessage,
        vehiclesFound: vehiclesFound,
        progress: progress);
    state = state.copyWith(fileQueue: newList);
  }

  // ──────────────────────────────────────────────────────────────────────
  // Public API — unchanged signatures
  // ──────────────────────────────────────────────────────────────────────

  void toggleSelection(int index) {
    final newList = [...state.reviewItems];
    newList[index].selected = !newList[index].selected;
    state = state.copyWith(reviewItems: newList);
  }

  void updateReviewItem(int index,
      {String? model, String? vessel, String? category, String? ownerName}) {
    final newList = [...state.reviewItems];
    if (model != null) newList[index].model = model;
    if (vessel != null) newList[index].vessel = vessel;
    if (category != null) newList[index].suggestedCategory = category;
    if (ownerName != null) {
      final clean = ownerName.trim();
      newList[index].ownerName = clean.isEmpty ? null : clean.toUpperCase();
    }
    state = state.copyWith(reviewItems: newList);
  }

  void applyOwnerToAll(String ownerName, {String? sourceFileName}) {
    final clean = ownerName.trim();
    final cleanOwner = clean.isEmpty ? null : clean.toUpperCase();
    final newList = [...state.reviewItems];
    for (int i = 0; i < newList.length; i++) {
      if (sourceFileName == null || newList[i].sourceFileName == sourceFileName) {
        newList[i].ownerName = cleanOwner;
      }
    }
    state = state.copyWith(reviewItems: newList);
  }

  Future<void> importSelected() async {
    final selected = state.reviewItems
        .where((v) => v.selected && v.vinValid && !v.alreadyExists)
        .toList();
    if (selected.isEmpty) {
      state = state.copyWith(
          errorMessage: 'Aucun véhicule valide sélectionné à importer.');
      return;
    }

    final companyId = _companyId;
    if (companyId == null) {
      state = state.copyWith(errorMessage: 'Session expirée. Reconnectez-vous.');
      return;
    }

    state = state.copyWith(phase: ImportPhase.importing, errorMessage: null);

    final supabase = Supabase.instance.client;
    final List<String> failedVins = [];
    int successCount = 0;
    String? importedVesselId;
    String? lastError;

    for (final vehicle in selected) {
      try {
        final vin = vehicle.vin;
        if (vin == null || vin.length != 17) continue;
        // Skip non-standard identifiers (equipment serials) that can't satisfy the 17-char constraint
        if (vehicle.vinType == 'non_standard') continue;

        final vesselName = (vehicle.vessel?.trim().isNotEmpty == true)
            ? vehicle.vessel!.trim()
            : 'Import ${DateTime.now().toLocal().toString().substring(0, 10)}';

        String? vesselId;

        // Stage 1: Try fuzzy match against existing vessels
        try {
          final matchResult = await supabase.rpc('find_matching_vessel', params: {
            'p_company_id': companyId,
            'p_candidate_name': vesselName,
          });
          if (matchResult != null) {
            vesselId = matchResult as String;
          }
        } catch (e) {
          if (kDebugMode) debugPrint('[IMPORT] find_matching_vessel RPC failed: $e — falling back to upsert');
        }

        // Stage 2: Direct lookup by name first
        if (vesselId == null) {
          try {
            final existing = await supabase
                .from('vessels')
                .select('id')
                .eq('company_id', companyId)
                .eq('name', vesselName)
                .maybeSingle();
            vesselId = existing?['id'] as String?;
          } catch (e) {
            if (kDebugMode) debugPrint('[IMPORT] Vessel lookup failed: $e');
          }
        }

        // Stage 3: If no existing vessel found, try upsert / insert
        if (vesselId == null) {
          try {
            final vesselResponse = await supabase
                .from('vessels')
                .upsert(
                  {
                    'company_id': companyId,
                    'name': vesselName,
                    'source': 'ai_import',
                    'status': 'active',
                  },
                  onConflict: 'company_id,name',
                )
                .select('id')
                .maybeSingle();
            vesselId = vesselResponse?['id'] as String?;
          } catch (e) {
            if (kDebugMode) debugPrint('[IMPORT] Vessel upsert failed: $e — trying plain insert');
            try {
              final inserted = await supabase
                  .from('vessels')
                  .insert({
                    'company_id': companyId,
                    'name': vesselName,
                    'source': 'ai_import',
                    'status': 'active',
                  })
                  .select('id')
                  .maybeSingle();
              vesselId = inserted?['id'] as String?;
            } catch (_) {}
          }
        }

        // Stage 4: Final fallback re-select
        if (vesselId == null) {
          final existing = await supabase
              .from('vessels')
              .select('id')
              .eq('company_id', companyId)
              .eq('name', vesselName)
              .maybeSingle();
          vesselId = existing?['id'] as String?;
        }

        if (vesselId == null) {
          throw Exception('Impossible de créer ou trouver le navire "$vesselName"');
        }

        String? categoryId;
        if (vehicle.suggestedCategory != null &&
            vehicle.suggestedCategory!.isNotEmpty) {
          try {
            final catResponse = await supabase
                .from('vehicle_categories')
                .select('id')
                .eq('company_id', companyId)
                .eq('name', vehicle.suggestedCategory!)
                .maybeSingle();
            categoryId = catResponse?['id'] as String?;
          } catch (_) {}
        }

        final insertMap = <String, dynamic>{
          'vin': vin,
          'company_id': companyId,
          'vessel_id': vesselId,
          'category_id': categoryId,
          'model': vehicle.model,
          'state': 'pending',
          'reserve_matched': false,
        };
        if (vehicle.transiteur != null && vehicle.transiteur!.trim().isNotEmpty) {
          insertMap['transiteur'] = vehicle.transiteur!.trim();
        }

        try {
          await supabase.from('vehicles').upsert(insertMap, onConflict: 'vin,company_id');
        } catch (insertError) {
          final errStr = insertError.toString().toLowerCase();
          // If the DB is missing the 'transiteur' column, retry without it
          if (errStr.contains('transiteur')) {
            insertMap.remove('transiteur');
            await supabase.from('vehicles').upsert(insertMap, onConflict: 'vin,company_id');
          } else {
            rethrow;
          }
        }

        importedVesselId = vesselId;
        successCount++;
      } catch (e) {
        lastError = e.toString();
        debugPrint('[IMPORT] Failed to insert ${vehicle.vin}: $e');
        if (vehicle.vin != null) failedVins.add(vehicle.vin!);
      }
    }

    final importedVins = selected
        .where((v) => v.vin != null && !failedVins.contains(v.vin))
        .map((v) => v.vin!)
        .toList();

    // Guarded update of owner_name per distinct owner: only set if owner_name in DB is currently null
    final Map<String, List<String>> ownerToVins = {};
    for (final v in selected) {
      final o = v.ownerName?.trim();
      final vin = v.vin;
      if (o != null && o.isNotEmpty && vin != null && vin.length == 17 && !failedVins.contains(vin)) {
        ownerToVins.putIfAbsent(o, () => []).add(vin);
      }
    }
    for (final entry in ownerToVins.entries) {
      try {
        await supabase
            .from('vehicles')
            .update({'owner_name': entry.key})
            .eq('company_id', companyId)
            .inFilter('vin', entry.value)
            .isFilter('owner_name', null);
      } catch (e) {
        if (kDebugMode) debugPrint('[IMPORT] Failed to update owner_name for ${entry.value}: $e');
      }
    }

    if (importedVins.isNotEmpty) {
      try {
        final result = await supabase.rpc('match_reserve_on_import', params: {
          'p_company_id': companyId,
          'p_vins': importedVins,
        });

        final List<dynamic> rows = result as List<dynamic>? ?? [];
        for (final row in rows) {
          final matched = row['matched'] as bool? ?? false;
          final rId = row['reserve_id'] as String?;
          final matchedVin = row['vin'] as String?;
          if (matched && rId != null && matchedVin != null) {
            final inspection = await supabase
                .from('reserve_inspections')
                .select('member_id, model')
                .eq('id', rId)
                .maybeSingle();

            if (inspection != null) {
              final recipientId = inspection['member_id'] as String;
              final model = inspection['model'] as String? ?? 'Véhicule';
              final shortVin = matchedVin.length > 6
                  ? matchedVin.substring(matchedVin.length - 6)
                  : matchedVin;

              final body = {
                'member_id': recipientId,
                'title': 'Réserve correspondante ! 🎯',
                'body': 'Le véhicule $model (VIN: ...$shortVin) mis en réserve a été associé au navire.',
                'data': {
                  'click_action': 'FLUTTER_NOTIFICATION_CLICK',
                  'reserve_id': rId,
                  'type': 'reserve_match',
                },
              };
              if (kDebugMode) {
                debugPrint('[EDGE FUNCTION] [IMPORT] Invoking send-push body: $body');
              }
              try {
                final response = await supabase.functions.invoke('send-push', body: body);
                if (kDebugMode) {
                  debugPrint('[EDGE FUNCTION] [IMPORT] Response status: ${response.status}');
                  debugPrint('[EDGE FUNCTION] [IMPORT] Response body: ${response.data}');
                }
              } catch (e, stack) {
                if (kDebugMode) {
                  debugPrint('[EDGE FUNCTION] [IMPORT] Exception invoking send-push: $e');
                  debugPrint('Stack trace:\n$stack');
                }
                rethrow;
              }
            }
          }
        }
      } catch (e) {
        if (kDebugMode) debugPrint('[IMPORT] Reserve match RPC failed: $e');
      }
    }

    if (successCount > 0) {
      try {
        final session = _ref.read(sessionProvider);
        final currentMemberId = session?.memberId;
        
        // Fetch vessel name if importedVesselId is available to add context
        String? vesselName;
        if (importedVesselId != null) {
          final vesselRow = await supabase
              .from('vessels')
              .select('name')
              .eq('id', importedVesselId)
              .maybeSingle();
          if (vesselRow != null) {
            vesselName = vesselRow['name'] as String;
          }
        }
        
        final vesselSuffix = vesselName != null ? ' sur le navire $vesselName' : '';

        if (successCount == 1) {
          // If only one vehicle was imported, find its VIN and model
          final importedVeh = selected.firstWhere((v) => v.vin != null && !failedVins.contains(v.vin));
          final vin = importedVeh.vin!;
          final shortVin = vin.length > 6 ? vin.substring(vin.length - 6) : vin;
          final modelStr = importedVeh.model?.isNotEmpty == true ? importedVeh.model! : 'Véhicule';

          await PushNotificationService.sendNotificationToAllMembers(
            supabase: supabase,
            companyId: companyId,
            title: 'Nouveau véhicule disponible',
            body: 'Le véhicule $modelStr (VIN: ...$shortVin) a été ajouté$vesselSuffix.',
            data: {
              'type': 'new_vehicle',
              'vin': vin,
              if (importedVesselId != null) 'vessel_id': importedVesselId,
            },
            excludeMemberId: currentMemberId,
          );
        } else {
          await PushNotificationService.sendNotificationToAllMembers(
            supabase: supabase,
            companyId: companyId,
            title: 'Nouveaux véhicules importés',
            body: '$successCount nouveaux véhicules ont été ajoutés$vesselSuffix.',
            data: {
              'type': 'new_vehicles_batch',
              'count': successCount.toString(),
              if (importedVesselId != null) 'vessel_id': importedVesselId,
            },
            excludeMemberId: currentMemberId,
          );
        }
      } catch (e) {
        if (kDebugMode) debugPrint('[IMPORT] Failed to send import push notifications: $e');
      }
    }

    _ref.invalidate(vehiclesStreamProvider);
    _ref.invalidate(vesselsStreamProvider);

    state = state.copyWith(
      phase: ImportPhase.done,
      importedCount: successCount,
      failedVins: failedVins,
      errorMessage: lastError,
    );
  }
}

/// Pure top-level worker executed in a background isolate via [compute].
String _parseDocxBytesSync(Uint8List bytes) {
  try {
    final archive = ZipDecoder().decodeBytes(bytes);
    final docFile = archive.findFile('word/document.xml');
    if (docFile == null) return '';
    final xml = XmlDocument.parse(utf8.decode(docFile.content as List<int>));
    return xml.findAllElements('w:t').map((e) => e.innerText).join(' ');
  } catch (_) {
    return '';
  }
}
