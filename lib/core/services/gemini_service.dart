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
Tu es un expert en documents de transit maritime (Bill of Lading / connaissement) pour des vehicules et engins lourds chinois importes en Algerie.

=== EXTRACTION DES VIN ===
1. "X UNITS" ou "QTY: X UNIT" = nombre de vehicules. 2 UNITS avec 2 VINs differents = 2 vehicules separes.
2. "X PACKAGES" ou "X COLIS" = accessoires livres AVEC un vehicule, PAS des vehicules. IGNORER.
3. Chaque VIN fait EXACTEMENT 17 caracteres alphanumeriques. Les lettres I, O, Q n'existent JAMAIS dans un VIN valide.
4. Format courant : "VIN NO.:XXXXX" ou "VIN NO/ENGINE NO:XXXXX/YYYYY" — prendre UNIQUEMENT la partie avant le /.
5. Si un caractere ambigu apparait (ressemble a O, I ou Q), resous-le vers 0, 1, ou 0 respectivement.
6. IMPORTANT — SCANNE LE DOCUMENT ENTIER, LIGNE PAR LIGNE, PAGE PAR PAGE. Un VIN peut apparaitre n'importe ou dans le document, pas seulement pres d'un champ etiquete "VIN". Ne t'arrete pas au premier VIN trouve par page — verifie qu'il n'y en a pas d'autres, y compris dans des tableaux, notes en bas de page, ou texte manuscrit/tamponne. Un document avec plusieurs UNITS a generalement plusieurs VINs distincts, un par ligne de description produit.
7. Le champ "Ocean Vessel" contient le nom du navire.

=== FORMAT DU CHAMP "model" — REGLE STRICTE ===
Le champ "model" doit TOUJOURS suivre ce format : "{Marque} {Code modele} {Genre en francais}"
Exemples corrects :
- "Shacman F2000 Camion Benne"
- "XCMG GR215 Niveleuse"
- "JMC T822 Camion Benne"
- "CIMC Semi-remorque Plateau"

INTERDICTION ABSOLUE : le champ "model" ne doit JAMAIS contenir :
- Un code alphanumerique brut ressemblant a un VIN, un numero de moteur, ou un numero de conteneur (ex: "zvdn73838zv", "T2007289")
- Une chaine de caracteres que tu ne peux pas relier avec certitude a une marque et un type reels

Si tu ne peux pas identifier avec confiance a la fois la marque ET le type du vehicule a partir du contexte du document, mets "model": null plutot que d'inventer ou de recopier un code ambigu.

=== MARQUES CONNUES (liste non exhaustive — reconnais aussi toute autre marque presente dans le document) ===
Camions/Vehicules : Shacman, JMC, Sinotruk, HOWO, Dongfeng, FAW, Foton, Dayun, Chenglong, Isuzu
Engins de chantier : XCMG, Sany, Zoomlion, Liugong
Remorques/Semi-remorques : CIMC, et autres fabricants de remorques mentionnes

=== GENRES / TYPES (traduis TOUJOURS vers le francais exact ci-dessous) ===
Camions :
- Camion Benne (dump truck / tipper)
- Camion Malaxeur (concrete mixer / toupie a beton)
- Camion-Citerne (water tank / fuel tanker truck)
- Camion Grue (crane truck)
- Camion Frigorifique (refrigerated truck)
- Camion Plateau (flatbed truck)
- Camion Fourgon (box truck / van)
- Tracteur Routier (truck tractor / tractor head, pour tirer une semi-remorque)
- Camion Pompe a Beton (concrete pump truck)

Semi-remorques :
- Semi-remorque Plateau (flatbed semi-trailer)
- Semi-remorque Surbaissee / Porte-Char (lowbed/lowboy semi-trailer)
- Semi-remorque Citerne (tanker semi-trailer)
- Semi-remorque Frigorifique (refrigerated semi-trailer)
- Semi-remorque Benne (dump semi-trailer)
- Semi-remorque Fourgon (box semi-trailer)

Engins de chantier :
- Pelle Hydraulique / Pelleteuse (excavator)
- Chargeuse (wheel loader)
- Niveleuse (grader)
- Rouleau Compresseur / Compacteur (roller/compactor)
- Bulldozer
- Grue Mobile (mobile crane)
- Chariot Elevateur (forklift)

Deduis le genre a partir du contexte du document (description du produit, code HS, mots-cles comme "DUMP TRUCK", "MIXER", "GRADER", "ROLLER", "LOWBED", etc.) et traduis-le TOUJOURS vers l'entree francaise correspondante ci-dessus, meme si le document utilise l'anglais.

=== CATEGORIES DE L'ENTREPRISE (suggere la plus pertinente selon la marque/le genre, ou null) ===
$categoriesJson

Retourne un objet JSON respectant strictement le schema fourni. "total" = nombre total de vehicules trouves. "source" = breve description du document.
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
        'maxOutputTokens': 8192,
        'responseMimeType': 'application/json',
        'responseSchema': _vehicleExtractionSchema,
        'thinkingConfig': {
          'thinkingBudget': 2048,
        },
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
        'maxOutputTokens': 8192,
        'responseMimeType': 'application/json',
        'responseSchema': _vehicleExtractionSchema,
        'thinkingConfig': {
          'thinkingBudget': 2048,
        },
      },
    };

    return _sendRequest(body);
  }

  /// VIN-only scan for a single image (used in new_inspection_page.dart
  /// when the employee scans a VIN plate with the camera).
  ///
  /// The prompt is optimized for physical chassis plates:
  /// embossed, stamped, or painted characters on metal surfaces.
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
                  'Tu regardes une plaque de numero de chassis (VIN) sur un vehicule physique. '
                  'Les caracteres peuvent etre emboites, estampes, peints ou graves dans le metal. '
                  'Un VIN valide contient EXACTEMENT 17 caracteres alphanumeriques. '
                  'REGLES CRITIQUES : '
                  '1. Les lettres I, O, Q N\'EXISTENT JAMAIS dans un VIN — si tu vois un caractere ambigu, resous-le : O->0, I->1, Q->0. '
                  '2. Le VIN peut etre preceded de "N/Serie", "VIN", "Chassis", "N/Moteur" ou similaire — ignore ce prefixe. '
                  '3. Reponds UNIQUEMENT avec les 17 caracteres du VIN sans espace, sans prefixe, sans explication. '
                  '4. Si aucun VIN de 17 caracteres n\'est visible, reponds exactement : NOT_FOUND',
            },
          ]
        }
      ],
      'generationConfig': {
        'temperature': 0.0,
        'maxOutputTokens': 64,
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
        final reason = feedback['blockReason'] as String? ?? 'raison inconnue';
        throw GeminiException(
          code: 0,
          kind: GeminiErrorKind.badRequest,
          message: '🚫 Document bloqué par Gemini : $reason. '
              'Le contenu du fichier a déclenché un filtre de sécurité.',
        );
      }
      throw GeminiException(
        code: 0,
        kind: GeminiErrorKind.unknown,
        message: 'Aucune réponse de Gemini. Réessayez.',
      );
    }

    final candidate = candidates[0] as Map<String, dynamic>;

    // Check finish reason — SAFETY or RECITATION means content was blocked
    final finishReason = candidate['finishReason'] as String?;
    if (finishReason == 'SAFETY' || finishReason == 'RECITATION') {
      throw GeminiException(
        code: 0,
        kind: GeminiErrorKind.badRequest,
        message: '🚫 Document rejeté par Gemini (filtre : $finishReason). '
            'Le contenu du fichier a déclenché un filtre de sécurité.',
      );
    }

    final content = candidate['content'] as Map<String, dynamic>?;
    if (content == null) {
      throw GeminiException(
        code: 0,
        kind: GeminiErrorKind.unknown,
        message: 'Réponse Gemini vide (finishReason: $finishReason). Réessayez.',
      );
    }

    final parts = content['parts'] as List;
    final rawText = parts[0]['text'] as String;

    if (kDebugMode) {
      debugPrint(
          '[GEMINI] Raw JSON preview: ${rawText.substring(0, rawText.length.clamp(0, 400))}');
    }

    try {
      final parsed = jsonDecode(rawText) as Map<String, dynamic>;
      final count = (parsed['vehicles'] as List?)?.length ?? 0;
      if (kDebugMode) debugPrint('[GEMINI] Parsed $count vehicle(s)');
      return parsed;
    } on FormatException catch (e) {
      if (kDebugMode) debugPrint('[GEMINI] JSON parse failed: $e\nRaw: $rawText');
      throw GeminiException(
        code: 0,
        kind: GeminiErrorKind.unknown,
        message: 'La réponse Gemini n\'est pas un JSON valide. '
            'Réessayez — cela arrive rarement avec gemini-2.5-flash.',
      );
    }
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

      // For error responses, try to extract the human-readable message
      // from the Google API error JSON before throwing.
      if (response.statusCode != 200) {
        String detail = '';
        try {
          final errBody = jsonDecode(response.body) as Map<String, dynamic>;
          // Google error format: { "error": { "code": 429, "message": "...", "status": "..." } }
          final errObj = errBody['error'] as Map<String, dynamic>?;
          detail = errObj?['message'] as String? ?? '';
        } catch (_) {
          // Body wasn't JSON — fall back to raw (truncated)
          detail = response.body.length > 300
              ? '${response.body.substring(0, 300)}...'
              : response.body;
        }

        switch (response.statusCode) {
          case 400:
            throw GeminiException(
              code: 400,
              kind: GeminiErrorKind.badRequest,
              message: detail.isNotEmpty
                  ? 'Requête invalide : $detail'
                  : 'Le fichier n\'a pas pu être traité (requête invalide). '
                      'Vérifiez que le PDF n\'est pas protégé par un mot de passe.',
            );
          case 401:
          case 403:
            throw GeminiException(
              code: response.statusCode,
              kind: GeminiErrorKind.authError,
              message: 'Clé Gemini invalide ou expirée (${response.statusCode}). '
                  'Mettez à jour votre clé dans Paramètres → Clé API Gemini.',
            );
          case 429:
            throw GeminiException(
              code: 429,
              kind: GeminiErrorKind.rateLimited,
              message: 'Quota Gemini atteint (429). '
                  'Patientez quelques secondes puis réessayez. '
                  'Consultez votre quota sur aistudio.google.com.',
            );
          case 413:
            throw GeminiException(
              code: 413,
              kind: GeminiErrorKind.fileTooLarge,
              message: 'Fichier trop volumineux pour l\'API Gemini (413). '
                  'Réduisez la taille du fichier (max ~20 MB).',
            );
          case 500:
          case 503:
            throw GeminiException(
              code: response.statusCode,
              kind: GeminiErrorKind.serverError,
              message: 'Erreur serveur Google (${response.statusCode}). '
                  'Réessayez dans quelques instants.',
            );
          default:
            throw GeminiException(
              code: response.statusCode,
              kind: GeminiErrorKind.unknown,
              message: detail.isNotEmpty
                  ? 'Erreur Gemini (${response.statusCode}) : $detail'
                  : 'Erreur Gemini inattendue (${response.statusCode}).',
            );
        }
      }

      return jsonDecode(response.body) as Map<String, dynamic>;
    } on GeminiException {
      rethrow;
    } on http.ClientException catch (e) {
      throw GeminiException(
        code: 0,
        kind: GeminiErrorKind.networkError,
        message: 'Erreur réseau : impossible de joindre l\'API Gemini. '
            'Vérifiez votre connexion WiFi/données mobiles. ($e)',
      );
    } on Exception catch (e) {
      final msg = e.toString();
      if (msg.contains('TimeoutException') || msg.contains('timeout')) {
        throw GeminiException(
          code: 0,
          kind: GeminiErrorKind.timeout,
          message: 'Délai d\'attente dépassé (120 s). '
              'Le fichier est peut-être trop volumineux ou votre connexion est lente.',
        );
      }
      rethrow;
    }
  }
}

// ── Typed error ──────────────────────────────────────────────────────────────

enum GeminiErrorKind {
  /// Missing or empty API key
  missingKey,
  /// 401 / 403 — key invalid or revoked
  authError,
  /// 429 — daily / per-minute quota exceeded
  rateLimited,
  /// 413 — payload too large
  fileTooLarge,
  /// 400 — bad request (e.g. protected PDF, unsupported format)
  badRequest,
  /// 500 / 503 — Google server error
  serverError,
  /// Network-level failure (no internet, DNS, etc.)
  networkError,
  /// HTTP timeout (file too large or connection too slow)
  timeout,
  /// Anything else
  unknown,
}

/// Structured exception thrown by [GeminiService].
/// [kind] lets [ImportNotifier._describeError] produce a precise message
/// without relying on fragile string matching.
class GeminiException implements Exception {
  final int code;
  final GeminiErrorKind kind;
  final String message;

  const GeminiException({
    required this.code,
    required this.kind,
    required this.message,
  });

  @override
  String toString() => message;
}
