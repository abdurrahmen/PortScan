import 'dart:io';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import '../utils/vin_utils.dart';

/// Reads a VIN from a photo file using on-device OCR (no network, no API
/// cost, works fully offline). Used exclusively by the rapid-capture flow —
/// the AI document import feature continues to use Gemini for full document
/// understanding, which this does not replace.
class VinOcrService {
  final _recognizer = TextRecognizer(script: TextRecognitionScript.latin);

  /// Returns the normalised 17-char VIN if confidently found, otherwise null.
  Future<String?> extractVinFromImage(String imagePath) async {
    try {
      final inputImage = InputImage.fromFilePath(imagePath);
      final RecognizedText result = await _recognizer.processImage(inputImage);
      return VinUtils.extractFromText(result.text);
    } catch (e) {
      // OCR failure is expected sometimes (blur, glare, angle) — never throw,
      // the calling code treats null as "needs manual review later".
      return null;
    }
  }

  Future<void> dispose() async => _recognizer.close();
}
