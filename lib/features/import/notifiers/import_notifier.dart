import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:file_picker/file_picker.dart';

import '../models/import_models.dart';

final importProvider = StateNotifierProvider<ImportNotifier, ImportState>((ref) {
  return ImportNotifier();
});

class ImportNotifier extends StateNotifier<ImportState> {
  ImportNotifier() : super(ImportState());

  // Standard VIN pattern: 17 alphanumeric chars, excluding I, O, Q
  static final _vinRegex = RegExp(r'\b[A-HJ-NPR-Z0-9]{17}\b');

  // Relaxed VIN pattern that also catches OCR errors (I, O, Q present)
  static final _vinRelaxedRegex = RegExp(r'\b[A-Z0-9]{17}\b');

  // Common vessel name patterns from BL documents
  static final _vesselRegex = RegExp(
    r'(?:vessel|navire|ocean\s*vessel|mother\s*vessel|v/v)\s*[:\-]?\s*([A-Z][A-Z0-9\s\.\-]{3,40})',
    caseSensitive: false,
  );

  // -------------------------------------------------------------------
  // File Picking
  // -------------------------------------------------------------------

  Future<void> pickFiles() async {
    state = state.copyWith(phase: ImportPhase.selecting);

    try {
      final result = await FilePicker.platform.pickFiles(
        allowMultiple: true,
        type: FileType.custom,
        allowedExtensions: ['pdf', 'txt', 'csv', 'jpg', 'jpeg', 'png', 'webp'],
        withData: true, // ← critical: ensures bytes are loaded on web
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
  // Processing Queue
  // -------------------------------------------------------------------

  Future<void> processQueue() async {
    if (state.fileQueue.isEmpty) return;

    state = state.copyWith(
      phase: ImportPhase.processing,
      totalProgress: 0.0,
      errorMessage: null,
    );

    final List<String> errors = [];

    for (int i = 0; i < state.fileQueue.length; i++) {
      final file = state.fileQueue[i];
      if (file.status == FileStatus.done || file.status == FileStatus.processing) continue;

      try {
        await _processFile(i);
      } catch (e) {
        final msg = 'Erreur pour ${file.name}: $e';
        errors.add(msg);
        _updateFile(i, status: FileStatus.error, errorMessage: e.toString());
        debugPrint('[ImportNotifier] $msg');
      }

      state = state.copyWith(totalProgress: (i + 1) / state.fileQueue.length);
    }

    // Transition to review even if some files failed — show what we found
    state = state.copyWith(
      phase: ImportPhase.reviewing,
      errorMessage: errors.isNotEmpty ? errors.join('\n') : null,
    );
  }

  // -------------------------------------------------------------------
  // Process a Single File
  // -------------------------------------------------------------------

  Future<void> _processFile(int index) async {
    _updateFile(index, status: FileStatus.processing, progress: 0.1);
    final file = state.fileQueue[index];

    // Step 1: Read bytes from the file
    state = state.copyWith(processingStep: '${file.name}: Lecture...');
    final bytes = _getFileBytes(file);
    if (bytes == null || bytes.isEmpty) {
      _updateFile(index, status: FileStatus.error, errorMessage: 'Impossible de lire le fichier');
      return;
    }
    _updateFile(index, progress: 0.3);

    // Step 2: Extract text content from the bytes
    state = state.copyWith(processingStep: '${file.name}: Extraction du texte...');
    final textContent = _extractText(bytes, file.name);
    _updateFile(index, progress: 0.5);

    if (textContent.isEmpty) {
      // File is purely binary (image without embedded text, or non-text PDF)
      // Mark as empty — no VINs can be extracted without OCR
      _updateFile(
        index,
        status: FileStatus.empty,
        vehiclesFound: 0,
        errorMessage: 'Aucun texte détecté — fichier image pur ou PDF scanné (OCR requis)',
      );
      return;
    }

    // Step 3: Find VINs via RegExp
    state = state.copyWith(processingStep: '${file.name}: Recherche des VINs...');
    final vehicles = _extractVehiclesFromText(textContent, file.name);
    _updateFile(index, progress: 0.8);

    // Step 4: Mock reserve match
    state = state.copyWith(processingStep: '${file.name}: Vérification réserve...');
    _matchReserve(vehicles);

    // Finalize
    final status = vehicles.isEmpty ? FileStatus.empty : FileStatus.done;
    _updateFile(index, status: status, vehiclesFound: vehicles.length, progress: 1.0);

    state = state.copyWith(
      reviewItems: [...state.reviewItems, ...vehicles],
    );
  }

  // -------------------------------------------------------------------
  // File Bytes — cross-platform
  // -------------------------------------------------------------------

  Uint8List? _getFileBytes(ImportFile file) {
    // file_picker with `withData: true` provides bytes on all platforms
    return file.platformFile.bytes;
  }

  // -------------------------------------------------------------------
  // Text Extraction
  // -------------------------------------------------------------------

  String _extractText(Uint8List bytes, String fileName) {
    final lower = fileName.toLowerCase();

    // For text-based files, just decode UTF-8
    if (lower.endsWith('.txt') || lower.endsWith('.csv')) {
      try {
        return utf8.decode(bytes, allowMalformed: true);
      } catch (_) {
        return String.fromCharCodes(bytes);
      }
    }

    // For PDFs, try to extract embedded text from the raw bytes.
    // This works for "digitally created" PDFs that contain text streams.
    // Scanned PDFs (images in PDF container) will return empty.
    if (lower.endsWith('.pdf')) {
      return _extractTextFromPdfBytes(bytes);
    }

    // For images, there's no embedded text — would need OCR
    if (lower.endsWith('.jpg') || lower.endsWith('.jpeg') ||
        lower.endsWith('.png') || lower.endsWith('.webp')) {
      // Try to decode as text anyway — some files might be misnamed
      try {
        final text = utf8.decode(bytes, allowMalformed: true);
        // If it's really an image, the decoded text will be mostly garbage
        // Check if it contains any VIN-like patterns
        if (_vinRelaxedRegex.hasMatch(text)) {
          return text;
        }
      } catch (_) {}
      return '';
    }

    // Unknown file type — try UTF-8 decode
    try {
      return utf8.decode(bytes, allowMalformed: true);
    } catch (_) {
      return '';
    }
  }

  /// Extract text from PDF bytes by looking for text streams.
  /// Works with digitally-created PDFs (not scanned).
  String _extractTextFromPdfBytes(Uint8List bytes) {
    try {
      final raw = String.fromCharCodes(bytes);
      final buffer = StringBuffer();

      // Strategy 1: Extract text between BT/ET (Begin Text / End Text) operators
      final btEtRegex = RegExp(r'BT\s(.*?)\sET', dotAll: true);
      for (final match in btEtRegex.allMatches(raw)) {
        final block = match.group(1) ?? '';
        // Extract text from Tj and TJ operators
        final tjRegex = RegExp(r'\(([^)]*)\)\s*Tj');
        for (final tj in tjRegex.allMatches(block)) {
          buffer.write(tj.group(1));
          buffer.write(' ');
        }
        // TJ operator (array of strings)
        final tjArrayRegex = RegExp(r'\(([^)]*)\)');
        for (final tj in tjArrayRegex.allMatches(block)) {
          final text = tj.group(1) ?? '';
          if (text.length > 1) {
            buffer.write(text);
            buffer.write(' ');
          }
        }
      }

      // Strategy 2: Also look for plain text lines that might contain VINs
      // Some PDFs have uncompressed streams with readable text
      final lines = raw.split('\n');
      for (final line in lines) {
        if (_vinRelaxedRegex.hasMatch(line)) {
          buffer.write(line);
          buffer.write(' ');
        }
      }

      return buffer.toString();
    } catch (e) {
      debugPrint('[ImportNotifier] PDF text extraction failed: $e');
      return '';
    }
  }

  // -------------------------------------------------------------------
  // VIN Extraction
  // -------------------------------------------------------------------

  List<ExtractedVehicle> _extractVehiclesFromText(String text, String sourceFileName) {
    final Set<String> seenVins = {};
    final List<ExtractedVehicle> vehicles = [];

    // Look for strict VINs first (no I, O, Q)
    for (final match in _vinRegex.allMatches(text)) {
      final rawVin = match.group(0)!;
      final normalised = _normaliseVin(rawVin);
      if (normalised.length == 17 && !seenVins.contains(normalised)) {
        seenVins.add(normalised);
        vehicles.add(ExtractedVehicle(
          vin: normalised,
          vessel: _extractVessel(text),
          model: _extractModelNearVin(text, match.start),
          suggestedCategory: null,
          type: 'recente',
          sourceFileName: sourceFileName,
          vinValid: true,
        ));
      }
    }

    // Also check relaxed VINs (may contain I, O, Q from OCR errors)
    for (final match in _vinRelaxedRegex.allMatches(text)) {
      final rawVin = match.group(0)!;
      final normalised = _normaliseVin(rawVin);
      if (normalised.length == 17 && !seenVins.contains(normalised)) {
        seenVins.add(normalised);
        vehicles.add(ExtractedVehicle(
          vin: normalised,
          vessel: _extractVessel(text),
          model: _extractModelNearVin(text, match.start),
          suggestedCategory: null,
          type: 'recente',
          sourceFileName: sourceFileName,
          vinValid: true,
        ));
      }
    }

    return vehicles;
  }

  /// Try to find a vessel name in the text
  String? _extractVessel(String text) {
    final match = _vesselRegex.firstMatch(text);
    if (match != null) {
      return match.group(1)?.trim();
    }
    return null;
  }

  /// Try to find model info near a VIN match
  String? _extractModelNearVin(String text, int vinStart) {
    // Look at 200 chars before the VIN for model-related keywords
    final contextStart = (vinStart - 200).clamp(0, text.length);
    final contextEnd = (vinStart + 200).clamp(0, text.length);
    final context = text.substring(contextStart, contextEnd);

    final modelRegex = RegExp(
      r'(?:model|modèle|description|marque)\s*[:\-]?\s*([A-Za-z0-9][A-Za-z0-9\s\-\.]{2,40})',
      caseSensitive: false,
    );
    final match = modelRegex.firstMatch(context);
    return match?.group(1)?.trim();
  }

  // -------------------------------------------------------------------
  // VIN Normalisation
  // -------------------------------------------------------------------

  String _normaliseVin(String raw) {
    String v = raw.trim().toUpperCase();
    if (v.contains('/')) {
      v = v.split('/')[0].trim();
    }
    // Fix common OCR errors
    v = v.replaceAll('O', '0').replaceAll('I', '1').replaceAll('Q', '0');
    v = v.replaceAll(RegExp(r'[^A-HJ-NPR-Z0-9]'), '');
    return v.length == 17 ? v : raw.trim().toUpperCase();
  }

  // -------------------------------------------------------------------
  // Reserve Matching (mock)
  // -------------------------------------------------------------------

  void _matchReserve(List<ExtractedVehicle> vehicles) {
    // Mock: every 3rd vehicle matches a reserve entry
    for (int i = 0; i < vehicles.length; i++) {
      if (i % 3 == 0) {
        vehicles[i].reserveMatched = true;
      }
    }
  }

  // -------------------------------------------------------------------
  // State Helpers
  // -------------------------------------------------------------------

  void _updateFile(int index, {FileStatus? status, String? errorMessage, int? vehiclesFound, double? progress}) {
    final newList = [...state.fileQueue];
    newList[index] = newList[index].copyWith(
      status: status,
      errorMessage: errorMessage,
      vehiclesFound: vehiclesFound,
      progress: progress,
    );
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
    state = state.copyWith(phase: ImportPhase.importing);
    // Simulated success for now
    await Future.delayed(const Duration(seconds: 2));
    state = state.copyWith(phase: ImportPhase.done);
  }
}
