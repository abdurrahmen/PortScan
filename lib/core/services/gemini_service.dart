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
            'vin_type': {'type': 'STRING', 'enum': ['standard', 'non_standard']},
            'vessel': {'type': 'STRING', 'nullable': true},
            'model': {'type': 'STRING', 'nullable': true},
            'transiteur': {'type': 'STRING', 'nullable': true},
            'owner_name': {'type': 'STRING', 'nullable': true},
            'suggested_category': {'type': 'STRING', 'nullable': true},
            'type': {
              'type': 'STRING',
              'enum': ['recente', 'ancienne'],
            },
          },
          'required': ['type', 'vin_type'],
        },
      },
      'total': {'type': 'INTEGER'},
      'source': {'type': 'STRING', 'nullable': true},
    },
    'required': ['vehicles', 'total'],
  };

  String _systemPrompt(String categoriesJson) => '''
Tu es un expert en documents de transit maritime et d'export de véhicules (Bill of Lading, connaissement, certificats d'export, factures commerciales, listes de colisage).

=== FORMATS DE LIBELLÉ POUR LE VIN — RECONNAIS TOUS CES FORMATS ===
Le numéro de châssis (VIN) peut apparaître sous N'IMPORTE LEQUEL de ces libellés. Ce sont tous des synonymes du même champ :
- "VIN NO.:XXXXX"
- "VIN NO./ENGINE NO.:XXXXX/YYYYY" (XXXXX avant le / est le VIN, YYYYY après est le numéro de moteur — IGNORER YYYYY)
- "VIN NO. XXXXX" suivi d'une ligne séparée "ENGINE NO. YYYYY" — XXXXX seul est le VIN
- "SERIAL NO./ENGINE NO.:XXXXX/YYYYY" — "SERIAL NO." est ICI un synonyme de VIN NO. quand XXXXX fait 17 caractères
- "Chassis No.:XXXXX" ou "Chassis Number: XXXXX" (documents d'export individuels de véhicules, certificats RTA/Dubai)
- "CHASSIS" comme en-tête de colonne dans un tableau de facture — la valeur de cette colonne est le VIN
- "Manufacturer's No./ENGINE NO.:XXXXX/YYYYY" — ATTENTION : ce format est utilisé pour des ENGINS (chariots élévateurs, engins de chantier) dont le numéro de série fait généralement 8-10 caractères, PAS 17. Ce N'EST PAS un VIN standard — voir la règle de validation ci-dessous.

=== RÈGLE DE VALIDATION — CRITIQUE ===
Un VIN valide fait EXACTEMENT 17 caractères alphanumériques. Les lettres I, O, Q n'existent JAMAIS dans un VIN valide.
- Si le code trouvé sous un des libellés ci-dessus fait exactement 17 caractères → c'est un VIN valide, extrais-le normalement avec "vin_type": "standard"
- Si le code fait un nombre de caractères DIFFÉRENT de 17 (ex: 8, 9, 10 caractères) → ce N'EST PAS un VIN standard (typiquement un numéro de série de fabricant pour un engin/chariot élévateur). Extrais-le quand même mais avec "vin_type": "non_standard" et mets le code brut dans "vin" — ne l'IGNORE PAS silencieusement, signale-le pour une saisie manuelle ultérieure.

=== TYPES DE DOCUMENTS — RECONNAIS-LES TOUS ===
1. Bill of Lading classique (format CONGENBILL ou similaire) — a un champ "Ocean Vessel" ou "Vessel", plusieurs véhicules possibles par document
2. Document d'export de véhicule individuel (passeport + certificat de test RTA + certificat d'export + facture d'un concessionnaire) — généralement UN SEUL véhicule, SOUVENT PAS de champ navire du tout (mets "vessel": null dans ce cas, ne l'invente jamais)
3. Facture commerciale + liste de colisage combinées — peut lister plusieurs unités du même modèle avec des numéros de série individuels par unité, parfois sans aucun libellé "VIN" explicite (juste "Manufacturer's No.")

=== IGNORE CES ÉLÉMENTS — NE SONT JAMAIS DES VIN ===
- Numéros de passeport, numéros de plaque d'immatriculation, numéros de police d'assurance, numéros de contrat, numéros de référence de transaction, codes postaux, numéros de téléphone
- Le texte de conditions générales / mentions légales au dos d'un Bill of Lading (paragraphes numérotés de définitions juridiques) — ceci est du texte standard, jamais des données de véhicule
- Les pages de passeport, cartes d'identité, ou cartes de licence de véhicule génériques qui ne montrent PAS explicitement un numéro de châssis

=== EXTRACTION DU NOM DE NAVIRE — RÈGLE STRICTE DE COHÉRENCE ===
Le nom du navire doit être normalisé selon CES règles, TOUJOURS, sans exception :
1. Conserve le préfixe du navire s'il est présent dans le document (MV, M.V., SS, etc.) — NE LE SUPPRIME JAMAIS s'il apparaît dans le texte source
2. Le numéro de voyage doit TOUJOURS être inclus s'il est présent dans le document, au format canonique : "NOM V.NUMÉRO" (avec un espace avant V., un point après V, pas d'espace avant le numéro)
3. Si le document utilise un format différent comme "NOM/NUMÉRO" (barre oblique), CONVERTIS-LE vers le format canonique "NOM V.NUMÉRO" — ne conserve jamais la barre oblique dans ta sortie
4. Utilise EXACTEMENT la même chaîne canonique pour le même navire à travers TOUTES les pages du document — ne varie jamais l'orthographe, la casse, ou la présence du numéro de voyage pour un même navire au sein du même document
5. Si le document ne mentionne AUCUN navire (cas des documents d'export individuels de véhicules), mets "vessel": null — n'invente JAMAIS un nom de navire

Exemples de normalisation correcte :
- Source "ZY DONGSHA/2605" → sortie "ZY DONGSHA V.2605"
- Source "GW ALPHA V.26182" → sortie "GW ALPHA V.26182" (déjà correct, ne pas modifier)
- Source "GLORY LILY V.2603" → sortie "GLORY LILY V.2603" (déjà correct)

=== FORMAT DU CHAMP "model" — REGLE STRICTE ===
Le champ "model" doit TOUJOURS suivre ce format : "{Marque} {Code modèle} {Genre en français}"
Exemples corrects :
- "Shacman F2000 Camion Benne"
- "XCMG-QY70KH Grue Mobile"
- "KIA SELTOS"
- "SINOTRUK TX 4X2 Tracteur Routier"

INTERDICTION ABSOLUE : le champ "model" ne doit JAMAIS contenir un code alphanumerique brut ressemblant à un VIN, un numéro de moteur, ou un numéro de conteneur. Si tu ne peux pas identifier la marque ET le type, mets "model": null.

=== MARQUES CONNUES (liste non exhaustive) ===
Camions/Véhicules : Shacman, JMC, Sinotruk, HOWO, Dongfeng, FAW, Foton, Dayun, Chenglong, Isuzu, KIA, Hyundai, Toyota
Engins de chantier : XCMG, Sany, Zoomlion, Liugong
Remorques/Semi-remorques : CIMC, et autres fabricants mentionnés

=== GENRES / TYPES (traduis TOUJOURS vers le français) ===
Camions : Camion Benne, Camion Malaxeur, Camion-Citerne, Camion Grue, Camion Frigorifique, Camion Plateau, Camion Fourgon, Tracteur Routier, Camion Pompe à Béton
Semi-remorques : Semi-remorque Plateau, Semi-remorque Surbaissée, Semi-remorque Citerne, Semi-remorque Frigorifique, Semi-remorque Benne, Semi-remorque Fourgon
Engins de chantier : Pelle Hydraulique, Chargeuse, Niveleuse, Rouleau Compresseur, Bulldozer, Grue Mobile, Chariot Élévateur

=== EXTRACTION DU PROPRIÉTAIRE (owner_name) — RÈGLE STRICTE ===
Extrais le véritable propriétaire ou destinataire final du véhicule (généralement mentionné dans "CONSIGNEE", "NOTIFY PARTY", "NOTIFY", ou "POUR LE COMPTE DE / A L'ATTENTION DE / CARE OF").
RÈGLE BANCAIRE CRITIQUE : Si le champ Consignee désigne une BANQUE (ex: "BANQUE NATIONALE D'ALGERIE", "BNA", "BEA", "BANQUE EXTERIEURE D'ALGERIE", "CPA", "BADR", "BDL", "SOCIETE GENERALE", "ARAB BANK", "AL SALAM BANK", "HOUSING BANK", "GULF BANK", ou toute autre institution bancaire/financière) ou contient "TO THE ORDER OF [BANK]" :
- NE RETOURNE JAMAIS le nom de la banque !
- Cherche dans le champ "NOTIFY PARTY" ou la mention "POUR LE COMPTE DE..." / "ACCOUNT OF..." pour trouver le client réel (personne physique ou entreprise).
- NE RETOURNE JAMAIS une compagnie maritime (ex: CMA CGM, MAERSK, MSC, COSCO) ni une agence maritime / transitaire comme propriétaire.
- Nettoie le nom : supprime les adresses postales, numéros de téléphone, mentions "NOTIFY PARTY:", "MESSRS:", etc. Retourne uniquement la raison sociale ou le nom et prénom en MAJUSCULES (ex: "SARL GLOBAL MOTORS", "BENALI MOHAMED").
- Si aucun propriétaire n'est identifiable, mets "owner_name": null.

=== RÈGLES GÉNÉRALES ===
- "X UNITS" ou "QTY: X UNIT" = nombre de véhicules. 2 UNITS avec 2 VINs différents = 2 véhicules séparés.
- "X PACKAGES" ou "X COLIS" = accessoires, PAS des véhicules. IGNORER.
- Cherche TOUS les véhicules dans le document entier, sur toutes les pages.

CATÉGORIES DISPONIBLES (suggère la plus pertinente selon la marque/le genre, ou null) :
$categoriesJson

Pour chaque véhicule/engin trouvé, retourne :
- "vin": le code trouvé (17 caractères si standard, autre longueur si non standard) — null uniquement si vraiment aucun code identifiant n'est présent
- "vin_type": "standard" (17 caractères, VIN automobile classique) ou "non_standard" (autre longueur, ex: engin/chariot élévateur)
- "vessel": nom du navire normalisé selon les règles ci-dessus, ou null si absent du document
- "model": marque + modèle complet
- "owner_name": nom ou raison sociale du propriétaire réel (majuscules), sans la banque ni le transporteur, ou null
- "suggested_category": nom exact d'une catégorie ci-dessus, ou null
- "type": "recente" si un identifiant est présent, "ancienne" sinon

Réponds UNIQUEMENT en JSON valide respectant le schéma fourni.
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
    return text;
  }

  static final Map<String, dynamic> _pvModelSpecsSchema = {
    'type': 'OBJECT',
    'properties': {
      'suggested_name': {'type': 'STRING'},
      'constructeur': {'type': 'STRING'},
      'marque': {'type': 'STRING'},
      'genre': {'type': 'STRING'},
      'type_commercial': {'type': 'STRING'},
      'carrosserie': {'type': 'STRING'},
      'puissance_cv': {'type': 'STRING'},
      'places_assises': {'type': 'STRING'},
      'places_debout': {'type': 'STRING'},
      'essieux_roues': {'type': 'STRING'},
      'roues_motrices': {'type': 'STRING'},
      'annee_production': {'type': 'STRING'},
      'longueur': {'type': 'STRING'},
      'largeur': {'type': 'STRING'},
      'hauteur': {'type': 'STRING'},
      'ptac': {'type': 'STRING'},
      'ptra': {'type': 'STRING'},
      'charge_utile': {'type': 'STRING'},
      'moteur_type': {'type': 'STRING'},
      'moteur_genre': {'type': 'STRING'},
      'nb_cylindres': {'type': 'STRING'},
      'cylindree': {'type': 'STRING'},
      'carburant': {'type': 'STRING'},
      'alimentation': {'type': 'STRING'},
      'boite_vitesse': {'type': 'STRING'},
      'transmission': {'type': 'STRING'},
    },
    'required': ['suggested_name'],
  };

  /// Extracts technical model specifications from an existing PV (PDF or image).
  Future<Map<String, dynamic>> extractModelSpecsFromPv({
    required Uint8List fileBytes,
    required String mimeType,
  }) async {
    _requireKey();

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
                  'Tu lis un procès-verbal d\'expertise de véhicule (Annexe VII, Administration des mines, Algérie).\n'
                  'Extrais UNIQUEMENT les caractéristiques techniques du modèle, exactement comme imprimées (casse, unités, zéros initiaux : « 05 », « 10CV », « 1598CC », « 4.90 »).\n'
                  'Une valeur imprimée « // » ou absente → chaîne vide "".\n'
                  'N\'extrais PAS : VIN, kilométrage, couleur, immatriculation, propriétaire, dates, numéro de PV.\n'
                  'N\'invente jamais une valeur illisible : renvoie "".\n'
                  'suggested_name = "<marque> <type> <année de production>".',
            },
          ]
        }
      ],
      'generationConfig': {
        'temperature': 0.1,
        'maxOutputTokens': 2048,
        'responseMimeType': 'application/json',
        'responseSchema': _pvModelSpecsSchema,
      },
    };

    final raw = await _sendRaw(body);
    final candidates = raw['candidates'] as List?;
    if (candidates == null || candidates.isEmpty) {
      throw GeminiException(
        code: 0,
        kind: GeminiErrorKind.unknown,
        message: 'Aucune réponse de Gemini.',
      );
    }
    final content = candidates[0]['content'];
    final parts = content['parts'] as List;
    final text = parts[0]['text'] as String;
    return jsonDecode(text) as Map<String, dynamic>;
  }

  /// AI helper to read VIN, kilometrage, and couleur from inspection photos (P2).
  Future<Map<String, dynamic>> extractPvPhotosData({
    required List<Map<String, dynamic>> imageParts, // list of {'bytes': Uint8List, 'mime': String}
  }) async {
    _requireKey();

    final contentsParts = <Map<String, dynamic>>[];
    for (final img in imageParts) {
      final bytes = img['bytes'] as Uint8List;
      final mime = img['mime'] as String;
      contentsParts.add({
        'inline_data': {'mime_type': mime, 'data': base64Encode(bytes)}
      });
    }

    contentsParts.add({
      'text':
          'Tu analyses des photos d\'un véhicule (plaque/châssis, compteur kilométrique, vue extérieure).\n'
          'Extrais :\n'
          '1. vin : le numéro de châssis/VIN de 17 caractères alphanumériques (sans I, O, Q). null si illisible.\n'
          '2. kilometrage : le nombre affiché sur le compteur (chiffres uniquement, null si pas en km ou absent).\n'
          '3. couleur : la couleur dominante du véhicule, en français féminin majuscule (NOIRE, BLANCHE, GRISE, ROUGE, BLEUE, etc., null si indéterminé).\n',
    });

    final body = {
      'contents': [
        {'parts': contentsParts}
      ],
      'generationConfig': {
        'temperature': 0.1,
        'maxOutputTokens': 512,
        'responseMimeType': 'application/json',
        'responseSchema': {
          'type': 'OBJECT',
          'properties': {
            'vin': {'type': 'STRING', 'nullable': true},
            'kilometrage': {'type': 'INTEGER', 'nullable': true},
            'couleur': {'type': 'STRING', 'nullable': true},
          },
        },
      },
    };

    final raw = await _sendRaw(body);
    final candidates = raw['candidates'] as List?;
    if (candidates == null || candidates.isEmpty) {
      throw GeminiException(
        code: 0,
        kind: GeminiErrorKind.unknown,
        message: 'Aucune réponse de Gemini.',
      );
    }
    final content = candidates[0]['content'];
    final parts = content['parts'] as List;
    final text = parts[0]['text'] as String;
    return jsonDecode(text) as Map<String, dynamic>;
  }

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
