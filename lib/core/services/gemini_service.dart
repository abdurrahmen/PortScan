import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

/// Single-call AI extraction service.
/// Replaces the old Mistral OCR + Groq two-stage pipeline.
/// Gemini reads PDFs and images natively — no separate OCR step needed.
class GeminiService {
  final String? apiKey;

  GeminiService({this.apiKey});

  String get _apiKey => apiKey ?? dotenv.env['GEMINI_API_KEY'] ?? '';

  static const _model = 'gemini-2.5-flash';
  static const _endpoint =
      'https://generativelanguage.googleapis.com/v1beta/models/$_model:generateContent';

  /// Strict JSON schema — Gemini guarantees output matching this shape when
  /// responseMimeType + responseSchema are set, eliminating the "JSON parse
  /// failed" errors that plagued the old Groq text-based parsing.
  static final Map<String, dynamic> _vehicleExtractionSchema = {
    'type': 'OBJECT',
    'properties': {
      'vehicles': {
        'type': 'ARRAY',
        'items': {
          'type': 'OBJECT',
          'properties': {
            'vin': {'type': 'STRING', 'nullable': true},
            'vessel': {'type': 'STRING', 'nullable': true},
            'model': {'type': 'STRING', 'nullable': true},
            'transiteur': {'type': 'STRING', 'nullable': true},
            'suggested_category': {'type': 'STRING', 'nullable': true},
            'type': {
              'type': 'STRING',
              'enum': ['recente', 'ancienne'],
            },
          },
          'required': ['type'],
        },
      },
      'total': {'type': 'INTEGER'},
      'source': {'type': 'STRING', 'nullable': true},
    },
    'required': ['vehicles', 'total'],
  };

  String _systemPrompt(String categoriesJson) => '''
Tu es un expert en documents de transit maritime (Bill of Lading / connaissement).

REGLES CRITIQUES :
1. "X UNITS" ou "QTY: X UNIT" = nombre de vehicules. 2 UNITS avec 2 VINs differents = 2 vehicules separes.
2. "X PACKAGES" ou "X COLIS" = accessoires livres AVEC un vehicule, PAS des vehicules. IGNORER.
3. Chaque VIN = exactement 17 caracteres alphanumeriques. Les lettres I, O, Q n'existent JAMAIS dans un VIN valide.
4. Format courant : "VIN NO.:XXXXX" ou "VIN NO/ENGINE NO:XXXXX/YYYYY" — prendre UNIQUEMENT la partie avant le /.
5. Si un caractere ambigu apparait dans un VIN (ressemble a O, I ou Q), resous-le vers 0, 1, ou 0 respectivement.
6. Le champ "Ocean Vessel" contient le nom du navire.
7. Cherche TOUS les vehicules dans le document entier, y compris sur toutes les pages s il y en a plusieurs.
8. Pour un vehicule "ancien" sans VIN identifiable, mets "vin": null et "type": "ancienne".
9. "transiteur" = nom de l agent transitaire mentionne dans le document, ou null si absent.

CATEGORIES DISPONIBLES (suggere la plus pertinente selon le modele/marque, ou null) :
$categoriesJson

Retourne un objet JSON respectant strictement le schema fourni.
"total" = nombre total de vehicules trouves.
"source" = breve description du document (ex: nom du navire ou type de document).
''';

  // ── Public API ──────────────────────────────────────────────────────

  /// Extracts vehicles from a PDF or image in a single Gemini call.
  /// [fileBytes] — raw file bytes
  /// [mimeType]  — 'application/pdf', 'image/jpeg', 'image/png', or 'image/webp'
  Future<Map<String, dynamic>> extractVehiclesFromDocument({
    required Uint8List fileBytes,
    required String mimeType,
    required String categoriesJson,
  }) async {
    _requireKey();

    if (kDebugMode) {
      debugPrint('[GEMINI] Sending $mimeType (${fileBytes.length} bytes)');
    }

    final base64Data = base64Encode(fileBytes);

    final body = {
      'contents': [
        {
          'parts': [
            {
              'inline_data': {'mime_type': mimeType, 'data': base64Data}
            },
            {
              'text':
                  'Analyse ce document et extrais tous les vehicules selon les instructions.'
            },
          ]
        }
      ],
      'systemInstruction': {
        'parts': [
          {'text': _systemPrompt(categoriesJson)}
        ]
      },
      'generationConfig': {
        'temperature': 0.1,
        'maxOutputTokens': 4096,
        'responseMimeType': 'application/json',
        'responseSchema': _vehicleExtractionSchema,
      },
    };

    return _sendRequest(body);
  }

  /// Extracts vehicles from plain text (used for .docx / .txt / .csv where
  /// text is already extracted locally — no vision needed).
  Future<Map<String, dynamic>> extractVehiclesFromText({
    required String text,
    required String categoriesJson,
  }) async {
    _requireKey();

    if (kDebugMode) {
      debugPrint('[GEMINI] Sending text (${text.length} chars)');
    }

    final body = {
      'contents': [
        {
          'parts': [
            {'text': 'Document :\n\n$text'}
          ]
        }
      ],
      'systemInstruction': {
        'parts': [
          {'text': _systemPrompt(categoriesJson)}
        ]
      },
      'generationConfig': {
        'temperature': 0.1,
        'maxOutputTokens': 4096,
        'responseMimeType': 'application/json',
        'responseSchema': _vehicleExtractionSchema,
      },
    };

    return _sendRequest(body);
  }

  /// VIN-only scan for a single image (used in new_inspection_page.dart
  /// when the employee scans a VIN plate with the camera).
  Future<String> extractVinFromImage({
    required Uint8List imageBytes,
    required String mimeType,
  }) async {
    _requireKey();

    if (kDebugMode) debugPrint('[GEMINI] VIN scan request ($mimeType)');

    final base64Data = base64Encode(imageBytes);

    final body = {
      'contents': [
        {
          'parts': [
            {
              'inline_data': {'mime_type': mimeType, 'data': base64Data}
            },
            {
              'text':
                  'Trouve le numero de chassis (VIN) dans cette image. '
                  'Un VIN est compose exactement de 17 caracteres alphanumeriques. '
                  'Les lettres I, O, Q ne font jamais partie d un VIN. '
                  'Reponds UNIQUEMENT avec les 17 caracteres du VIN, rien d autre. '
                  'Si aucun VIN n est visible, reponds : NOT_FOUND',
            },
          ]
        }
      ],
      'generationConfig': {
        'temperature': 0.0,
        'maxOutputTokens': 32,
      },
    };

    final response = await _sendRaw(body);
    final candidates = response['candidates'] as List?;
    if (candidates == null || candidates.isEmpty) return 'NOT_FOUND';
    final content = candidates[0]['content'];
    final parts = content['parts'] as List;
    final text = (parts[0]['text'] as String?)?.trim() ?? 'NOT_FOUND';
    if (kDebugMode) debugPrint('[GEMINI] VIN response: $text');
    return text;
  }

  // ── Internal helpers ────────────────────────────────────────────────

  void _requireKey() {
    if (_apiKey.isEmpty) {
      throw Exception(
          'Clé Gemini manquante. Ajoutez GEMINI_API_KEY dans .env.local '
          'ou configurez-la dans les Paramètres.');
    }
  }

  Future<Map<String, dynamic>> _sendRequest(Map<String, dynamic> body) async {
    final raw = await _sendRaw(body);

    final candidates = raw['candidates'] as List?;
    if (candidates == null || candidates.isEmpty) {
      final feedback = raw['promptFeedback'];
      if (feedback != null) {
        throw Exception(
            'Document rejeté par Gemini : ${feedback['blockReason'] ?? 'raison inconnue'}');
      }
      throw Exception('Aucune réponse de Gemini.');
    }

    final content = candidates[0]['content'];
    final parts = content['parts'] as List;
    final rawText = parts[0]['text'] as String;

    if (kDebugMode) {
      debugPrint(
          '[GEMINI] Raw JSON preview: ${rawText.substring(0, rawText.length.clamp(0, 400))}');
    }

    final parsed = jsonDecode(rawText) as Map<String, dynamic>;
    final count = (parsed['vehicles'] as List?)?.length ?? 0;
    if (kDebugMode) debugPrint('[GEMINI] Parsed $count vehicle(s)');

    return parsed;
  }

  Future<Map<String, dynamic>> _sendRaw(Map<String, dynamic> body) async {
    try {
      final response = await http
          .post(
            Uri.parse(_endpoint),
            headers: {
              'Content-Type': 'application/json',
              'x-goog-api-key': _apiKey,
            },
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 120));

      if (kDebugMode) {
        debugPrint('[GEMINI] HTTP ${response.statusCode}');
      }

      if (response.statusCode == 401 || response.statusCode == 403) {
        throw Exception('Clé Gemini invalide ou expirée (${response.statusCode}).');
      }
      if (response.statusCode == 429) {
        throw Exception(
            'Quota Gemini atteint. Réessayez dans quelques instants '
            '(voir quota sur aistudio.google.com).');
      }
      if (response.statusCode != 200) {
        throw Exception(
            'Erreur Gemini (${response.statusCode}): ${response.body}');
      }

      return jsonDecode(response.body) as Map<String, dynamic>;
    } on http.ClientException catch (e) {
      throw Exception('Erreur réseau: $e');
    } catch (e) {
      if (e is Exception) rethrow;
      throw Exception('Erreur inattendue Gemini: $e');
    }
  }
}
