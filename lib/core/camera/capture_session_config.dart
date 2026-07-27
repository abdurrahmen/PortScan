import 'dart:async';

/// CaptureSessionConfig defines parameters for the shared camera capture experience.
class CaptureSessionConfig {
  /// Ordered list of labels required for the inspection photos (e.g. ['Plaque', 'Châssis']).
  /// If null, capture is open-ended (like Rapid Capture).
  final List<String>? slotLabels;

  /// Minimum number of photos required to enable the primary action button.
  final int minPhotos;

  /// Whether the user can capture more photos than defined by slotLabels or minPhotos.
  final bool allowExtraPhotos;

  /// Whether to run local or AI-based VIN OCR detection on the first captured photo.
  final bool runVinOcrOnFirstPhoto;

  /// Text label for the confirmation/submission button (e.g. 'Suivant', 'Terminer').
  final String primaryActionLabel;

  /// Callback fired when the user completes the capture session.
  /// Passes the list of file paths for the compressed images, the detected VIN (if any),
  /// and whether the VIN was explicitly confirmed by the user.
  final Future<void> Function(
    List<String> filePaths,
    String? detectedVin,
    bool vinConfirmed,
  ) onComplete;

  const CaptureSessionConfig({
    this.slotLabels,
    required this.minPhotos,
    required this.allowExtraPhotos,
    required this.runVinOcrOnFirstPhoto,
    required this.primaryActionLabel,
    required this.onComplete,
  });
}
