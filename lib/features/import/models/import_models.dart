import 'package:file_picker/file_picker.dart';

enum ImportPhase { idle, selecting, processing, reviewing, importing, done }

enum FileStatus { pending, processing, done, error, empty }

class ImportFile {
  final String name;
  final int sizeBytes;
  final String path;
  final PlatformFile platformFile;
  final FileStatus status;
  final String? errorMessage;
  final int vehiclesFound;
  final double progress;
  /// Required: the transitaire name for all vehicles in this file.
  final String transiteur;

  ImportFile({
    required this.name,
    required this.sizeBytes,
    required this.path,
    required this.platformFile,
    this.status = FileStatus.pending,
    this.errorMessage,
    this.vehiclesFound = 0,
    this.progress = 0.0,
    this.transiteur = '',
  });

  ImportFile copyWith({
    FileStatus? status,
    String? errorMessage,
    int? vehiclesFound,
    double? progress,
    String? transiteur,
  }) {
    return ImportFile(
      name: name,
      sizeBytes: sizeBytes,
      path: path,
      platformFile: platformFile,
      status: status ?? this.status,
      errorMessage: errorMessage ?? this.errorMessage,
      vehiclesFound: vehiclesFound ?? this.vehiclesFound,
      progress: progress ?? this.progress,
      transiteur: transiteur ?? this.transiteur,
    );
  }
}

/// Returns true if [text] looks like a raw alphanumeric code (VIN fragment,
/// engine number, container number) rather than a real "Brand Model Type"
/// description. Used to reject garbage before it reaches the review screen.
bool looksLikeGarbageModelCode(String? text) {
  if (text == null || text.trim().isEmpty) return false;
  final compact = text.toUpperCase().replaceAll(' ', '').replaceAll('-', '');

  // Must be all-alphanumeric, 8+ chars, mixing letters and digits, to be
  // suspicious in the first place — real model names have spaces and words.
  if (compact.length < 8) return false;
  if (!RegExp(r'^[A-Z0-9]+$').hasMatch(compact)) return false;

  final hasDigit = RegExp(r'[0-9]').hasMatch(compact);
  final hasLetter = RegExp(r'[A-Z]').hasMatch(compact);
  if (!hasDigit || !hasLetter) return false;

  // If a known brand name appears in the raw text (with spaces preserved),
  // it's a legitimate model description, not garbage — allow it through.
  const knownBrands = [
    'SHACMAN', 'JMC', 'XCMG', 'SINOTRUK', 'HOWO', 'DONGFENG', 'FAW',
    'FOTON', 'DAYUN', 'CHENGLONG', 'ISUZU', 'SANY', 'ZOOMLION',
    'LIUGONG', 'CIMC',
  ];
  final upperOriginal = text.toUpperCase();
  if (knownBrands.any((b) => upperOriginal.contains(b))) return false;

  // Also allow through if it contains a recognisable French vehicle-type word
  const typeWords = [
    'CAMION', 'SEMI-REMORQUE', 'SEMI REMORQUE', 'PELLE', 'CHARGEUSE',
    'NIVELEUSE', 'ROULEAU', 'COMPACTEUR', 'BULLDOZER', 'GRUE', 'TRACTEUR',
  ];
  if (typeWords.any((w) => upperOriginal.contains(w))) return false;

  // Otherwise: 8+ chars, alphanumeric mix, no recognisable brand or type word
  // -> treat as garbage.
  return true;
}

class ExtractedVehicle {
  String? vin;
  String vinType; // 'standard' (17-char VIN) or 'non_standard' (equipment serial)
  String? vessel;
  String? model;
  String? ownerName;
  String? transiteur;
  String? suggestedCategory;
  final String type; // recente | ancienne
  bool selected;
  bool reserveMatched;
  bool alreadyExists;
  bool vinValid;
  final String sourceFileName;

  ExtractedVehicle({
    this.vin,
    this.vinType = 'standard',
    this.vessel,
    this.model,
    this.ownerName,
    this.transiteur,
    this.suggestedCategory,
    required this.type,
    this.selected = true,
    this.reserveMatched = false,
    this.alreadyExists = false,
    this.vinValid = true,
    required this.sourceFileName,
  });

  factory ExtractedVehicle.fromJson(Map<String, dynamic> json, String sourceFileName) {
    final rawModel = json['model'] as String?;
    final cleanModel = looksLikeGarbageModelCode(rawModel) ? null : rawModel;
    final vinType = json['vin_type'] as String? ?? 'standard';
    final rawOwner = (json['owner_name'] as String? ?? json['ownerName'] as String?)?.trim();
    final cleanOwner = (rawOwner != null && rawOwner.isNotEmpty) ? rawOwner.toUpperCase() : null;

    return ExtractedVehicle(
      vin: json['vin'],
      vinType: vinType,
      vessel: json['vessel'],
      model: cleanModel,
      ownerName: cleanOwner,
      transiteur: json['transiteur'],
      suggestedCategory: json['suggested_category'],
      type: json['type'] ?? 'recente',
      sourceFileName: sourceFileName,
      // Non-standard identifiers are auto-deselected
      selected: vinType != 'non_standard',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'vin': vin,
      'vin_type': vinType,
      'vessel': vessel,
      'model': model,
      'owner_name': ownerName,
      'transiteur': transiteur,
      'suggested_category': suggestedCategory,
      'type': type,
    };
  }
}

class ImportState {
  final List<ImportFile> fileQueue;
  final List<ExtractedVehicle> reviewItems;
  final ImportPhase phase;
  final String? errorMessage;
  final String? processingStep;
  final double totalProgress;

  final int importedCount;
  final List<String> failedVins;

  ImportState({
    this.fileQueue = const [],
    this.reviewItems = const [],
    this.phase = ImportPhase.idle,
    this.errorMessage,
    this.processingStep,
    this.totalProgress = 0.0,
    this.importedCount = 0,
    this.failedVins = const [],
  });

  ImportState copyWith({
    List<ImportFile>? fileQueue,
    List<ExtractedVehicle>? reviewItems,
    ImportPhase? phase,
    String? errorMessage,
    String? processingStep,
    double? totalProgress,
    int? importedCount,
    List<String>? failedVins,
  }) {
    return ImportState(
      fileQueue: fileQueue ?? this.fileQueue,
      reviewItems: reviewItems ?? this.reviewItems,
      phase: phase ?? this.phase,
      errorMessage: errorMessage,
      processingStep: processingStep ?? this.processingStep,
      totalProgress: totalProgress ?? this.totalProgress,
      importedCount: importedCount ?? this.importedCount,
      failedVins: failedVins ?? this.failedVins,
    );
  }
}
