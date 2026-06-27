import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

class GroqService {
  final String? apiKey;

  GroqService({this.apiKey});

  String get _apiKey => apiKey ?? dotenv.env['GROQ_API_KEY'] ?? '';

  Future<Map<String, dynamic>> extractVehicles(
    String markdown,
    String categoriesJson,
  ) async {
    if (_apiKey.isEmpty) throw Exception('Clé Groq manquante.');

    debugPrint('[GROQ] Key prefix: ${_apiKey.substring(0, 8)}...');
    debugPrint('[GROQ] Markdown length: ${markdown.length} chars');
    debugPrint('[GROQ] Markdown preview: ${markdown.substring(0, markdown.length.clamp(0, 300))}');

    final systemPrompt = '''
Tu es un expert en documents de transit maritime (Bill of Lading / connaissement).

RÈGLES CRITIQUES :
1. "X UNITS" ou "QTY: X UNIT" = nombre de véhicules. 2 UNITS avec 2 VINs différents = 2 véhicules séparés.
2. "X PACKAGES" ou "X COLIS" = accessoires, PAS des véhicules. IGNORER.
3. Chaque VIN = exactement 17 caractères. Les lettres I, O, Q n'existent PAS dans un VIN valide.
4. Format courant : "VIN NO.:XXXXX" ou "VIN NO/ENGINE NO:XXXXX/YYYYY" — prendre UNIQUEMENT avant le /.
5. Si tu vois O dans un VIN, remplace par 0. Si tu vois I, remplace par 1. Si tu vois Q, remplace par 0.
6. Le champ "Ocean Vessel" contient le nom du navire.
7. Cherche TOUS les VINs dans le document — il peut y en avoir plusieurs.

CATÉGORIES DISPONIBLES : $categoriesJson

Pour chaque véhicule retourne :
- "vin": 17 caractères (null si ancien sans VIN)
- "vessel": nom du navire tel qu'écrit dans le document, ou null
- "model": marque + modèle complet ex "JMC T822 4X2 DUMP TRUCK", ou null
- "suggested_category": nom exact d'une catégorie ci-dessus, ou null
- "type": "recente" si VIN présent, "ancienne" sinon

Réponds UNIQUEMENT avec du JSON brut. Zero texte avant ou après. Zero backticks. Zero balises markdown.
Format exact : {"vehicles":[{"vin":"LEFYFCC37THN16789","vessel":"GLORY LILY V.2603","model":"JMC T822 4X2 DUMP TRUCK","suggested_category":null,"type":"recente"}],"total":1,"source":"nom du document"}''';

    final response = await http.post(
      Uri.parse('https://api.groq.com/openai/v1/chat/completions'),
      headers: {
        'Authorization': 'Bearer $_apiKey',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'model': 'llama-3.3-70b-versatile',
        'temperature': 0.1,
        'max_tokens': 2048,
        'messages': [
          {'role': 'system', 'content': systemPrompt},
          {'role': 'user', 'content': 'Voici le document :\n\n$markdown'},
        ],
      }),
    ).timeout(const Duration(seconds: 90));

    debugPrint('[GROQ] Status: ${response.statusCode}');

    if (response.statusCode == 401) throw Exception('Clé Groq invalide.');
    if (response.statusCode == 429) throw Exception('Limite Groq atteinte.');
    if (response.statusCode != 200) {
      throw Exception('Erreur Groq (${response.statusCode}): ${response.body}');
    }

    final data = jsonDecode(response.body);
    final rawContent = data['choices']?[0]?['message']?['content'] ?? '';

    debugPrint('[GROQ] Raw response: $rawContent');

    // Strip any accidental markdown fences
    final cleaned = rawContent
        .trim()
        .replaceAll(RegExp(r'^```json\s*', multiLine: true), '')
        .replaceAll(RegExp(r'^```\s*', multiLine: true), '')
        .replaceAll(RegExp(r'\s*```$', multiLine: true), '')
        .trim();

    try {
      final parsed = jsonDecode(cleaned) as Map<String, dynamic>;
      debugPrint('[GROQ] Parsed ${(parsed["vehicles"] as List?)?.length ?? 0} vehicles');
      return parsed;
    } catch (e) {
      debugPrint('[GROQ] JSON parse failed: $e\nContent was: $cleaned');
      // Try to extract partial JSON
      final jsonMatch = RegExp(r'\{.*\}', dotAll: true).firstMatch(cleaned);
      if (jsonMatch != null) {
        return jsonDecode(jsonMatch.group(0)!) as Map<String, dynamic>;
      }
      return {'vehicles': [], 'total': 0, 'source': 'parse error'};
    }
  }
}
