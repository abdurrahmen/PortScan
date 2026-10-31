import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../../core/services/session_service.dart';

class PvGenerateResult {
  final Uint8List bytes;
  final String? pvId;
  final int pageCount;
  final String filename;

  const PvGenerateResult({
    required this.bytes,
    this.pvId,
    this.pageCount = 2,
    required this.filename,
  });
}

class PvServiceClient {
  final String? baseUrlOverride;
  final String? apiKeyOverride;
  final http.Client _client;

  PvServiceClient({
    this.baseUrlOverride,
    this.apiKeyOverride,
    http.Client? client,
  }) : _client = client ?? http.Client();

  String get _baseUrl {
    if (baseUrlOverride != null && baseUrlOverride!.isNotEmpty) {
      return baseUrlOverride!;
    }
    return dotenv.env['REPORT_SERVICE_URL'] ?? 'http://127.0.0.1:8000';
  }

  String get _apiKey {
    if (apiKeyOverride != null && apiKeyOverride!.isNotEmpty) {
      return apiKeyOverride!;
    }
    return dotenv.env['REPORT_SERVICE_API_KEY'] ?? '';
  }

  Future<PvGenerateResult> generatePv({
    required String memberId,
    required String sourceType, // 'inspection' or 'reserve'
    required String sourceId,
    String? modelSpecId,
    required Map<String, dynamic> fields,
    required Map<String, Map<String, dynamic>> photos,
    String format = 'pdf',
  }) async {
    final uri = Uri.parse('$_baseUrl/generate-pv');

    // Build photos map for Python PhotoSlotItem
    final photosPayload = <String, dynamic>{};
    photos.forEach((slot, item) {
      photosPayload[slot] = {
        'path': item['url'] ?? item['path'],
        'rotation': item['rotation'] ?? 0,
      };
    });

    final body = jsonEncode({
      'member_id': memberId,
      'source_type': sourceType,
      'source_id': sourceId,
      if (modelSpecId != null && modelSpecId.isNotEmpty) 'model_spec_id': modelSpecId,
      'format': format,
      'fields': fields,
      'photos': photosPayload,
    });

    if (kDebugMode) {
      debugPrint('[PV_CLIENT] Calling POST $uri with body length: ${body.length}');
    }

    try {
      final response = await _client.post(
        uri,
        headers: {
          'Content-Type': 'application/json',
          'x-api-key': _apiKey,
        },
        body: body,
      ).timeout(const Duration(seconds: 90));

      if (response.statusCode == 200) {
        final pvId = response.headers['x-pv-id'];
        final pageCount = int.tryParse(response.headers['x-pv-pages'] ?? '2') ?? 2;
        final disposition = response.headers['content-disposition'] ?? '';
        String filename = 'PV_${fields['pv_number'] ?? 'document'}_${fields['vin'] ?? 'vin'}.pdf';
        
        final match = RegExp(r'filename="([^"]+)"').firstMatch(disposition);
        if (match != null && match.group(1) != null) {
          filename = match.group(1)!;
        }

        return PvGenerateResult(
          bytes: response.bodyBytes,
          pvId: pvId,
          pageCount: pageCount,
          filename: filename,
        );
      }

      // Handle errors
      String errorDetail = '';
      try {
        final parsed = jsonDecode(utf8.decode(response.bodyBytes));
        if (parsed is Map && parsed.containsKey('detail')) {
          errorDetail = parsed['detail'].toString();
        }
      } catch (_) {
        errorDetail = response.body;
      }

      switch (response.statusCode) {
        case 401:
        case 403:
          throw AppException(errorDetail.isNotEmpty
              ? errorDetail
              : 'Accès réservé au patron ou clé API invalide.');
        case 404:
          throw AppException('Enregistrement source introuvable ($errorDetail).');
        case 409:
          throw AppException('Ce numéro de PV existe déjà.');
        case 422:
          throw AppException('Données incomplètes : $errorDetail');
        case 503:
          throw AppException('Modèle de PV introuvable sur le serveur ($errorDetail).');
        default:
          throw AppException('Erreur serveur (${response.statusCode}) : $errorDetail');
      }
    } on SocketException {
      throw AppException(
          'Impossible de joindre le service de rapport ($_baseUrl). Vérifiez votre réseau ou que le microservice est démarré.');
    } on TimeoutException {
      throw AppException(
          'Délai d\'attente dépassé (90s). Le microservice de génération de rapport n\'a pas répondu à temps.');
    } on http.ClientException catch (e) {
      throw AppException(
          'Impossible de joindre le service de rapport sur $_baseUrl ($e). Assurez-vous que le microservice Python est bien démarré sur le port 8000.');
    } on AppException {
      rethrow;
    } catch (e) {
      throw AppException('Erreur inattendue : $e');
    }
  }
}

final pvServiceClientProvider = Provider<PvServiceClient>((ref) {
  return PvServiceClient();
});
