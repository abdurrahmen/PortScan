import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

class MistralService {
  final String? apiKey;

  MistralService({this.apiKey});

  String get _apiKey => apiKey ?? dotenv.env['MISTRAL_API_KEY'] ?? '';

  /// Performs OCR on a base64-encoded image using Mistral's vision model.
  /// Uses /v1/chat/completions with the pixtral model since /v1/ocr
  /// requires a public URL, not a base64 data URI.
  Future<String> performOcr(String base64Image, String mimeType) async {
    if (_apiKey.isEmpty) throw Exception('Clé Mistral manquante.');

    if (kDebugMode) {
      debugPrint('[MISTRAL] Sending OCR request ($mimeType, ${base64Image.length} chars)');
    }

    final response = await http.post(
      Uri.parse('https://api.mistral.ai/v1/chat/completions'),
      headers: {
        'Authorization': 'Bearer $_apiKey',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'model': 'pixtral-12b-2409',
        'temperature': 0.0,
        'max_tokens': 4096,
        'messages': [
          {
            'role': 'user',
            'content': [
              {
                'type': 'image_url',
                'image_url': 'data:$mimeType;base64,$base64Image',
              },
              {
                'type': 'text',
                'text':
                    'Extract ALL text from this document image verbatim. '
                    'Include every VIN, vehicle number, model name, vessel name, '
                    'and quantity. Preserve the layout as markdown. Do not summarize.',
              },
            ],
          }
        ],
      }),
    ).timeout(const Duration(seconds: 90));

    if (kDebugMode) {
      debugPrint('[MISTRAL] Status: ${response.statusCode}');
    }

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final content = data['choices']?[0]?['message']?['content'];
      if (content is String) return content;
      if (content is List) {
        // Multi-content response: join all text parts
        return content
            .where((c) => c['type'] == 'text')
            .map((c) => c['text']?.toString() ?? '')
            .join('\n');
      }
      return '';
    } else if (response.statusCode == 401) {
      throw Exception('Clé Mistral invalide.');
    } else if (response.statusCode == 429) {
      throw Exception('Limite Mistral atteinte. Réessayez dans quelques secondes.');
    } else {
      throw Exception('Erreur OCR Mistral (${response.statusCode}): ${response.body}');
    }
  }
}
