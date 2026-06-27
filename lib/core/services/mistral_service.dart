import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

class MistralService {
  final String? apiKey;

  MistralService({this.apiKey});

  String get _apiKey => apiKey ?? dotenv.env['MISTRAL_API_KEY'] ?? '';

  Future<String> performOcr(String base64Image, String mimeType) async {
    final url = Uri.parse('https://api.mistral.ai/v1/ocr');

    if (kDebugMode) {
      debugPrint('Mistral OCR: Sending request ($mimeType)');
    }

    final response = await http.post(
      url,
      headers: {
        'Authorization': 'Bearer $_apiKey',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        "model": "mistral-ocr-latest",
        "document": {
          "type": "image_url",
          "image_url": "data:$mimeType;base64,$base64Image"
        }
      }),
    ).timeout(const Duration(seconds: 90));

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      if (data['pages'] != null) {
        final pages = data['pages'] as List<dynamic>;
        return pages.map((p) => p['markdown'] ?? p['text'] ?? p['content'] ?? '').join('\n---\n');
      }
      return data['text']?.toString() ?? '';
    } else if (response.statusCode == 401) {
      throw Exception('Clé Mistral invalide.');
    } else if (response.statusCode == 429) {
      throw Exception('Limite Mistral atteinte.');
    } else {
      throw Exception('Erreur OCR (${response.statusCode})');
    }
  }
}
