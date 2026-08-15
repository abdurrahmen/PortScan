import 'dart:io';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/company_model.dart';

abstract class CompanyRepository {
  Future<Company?> getCompanyByJoinCode(String joinCode);
}

class SupabaseCompanyRepository implements CompanyRepository {
  final SupabaseClient _client;

  SupabaseCompanyRepository(this._client);

  @override
  Future<Company?> getCompanyByJoinCode(String joinCode) async {
    final cleanCode = joinCode.trim();
    if (cleanCode.isEmpty) return null;

    // Ensure anonymous auth session is active before querying Supabase
    if (_client.auth.currentUser == null) {
      try {
        await _client.auth.signInAnonymously();
      } catch (_) {
        // Continue attempting query if session already exists
      }
    }

    try {
      // Perform case-insensitive search for company join code
      final response = await _client
          .from('companies')
          .select()
          .ilike('join_code', cleanCode)
          .maybeSingle();

      if (response == null) {
        return null;
      }

      return Company.fromJson(response);
    } on PostgrestException catch (e) {
      // Fallback OR search for uppercase/lowercase variation if ilike is restricted
      try {
        final fallback = await _client
            .from('companies')
            .select()
            .or('join_code.eq.${cleanCode.toUpperCase()},join_code.eq.${cleanCode.toLowerCase()},join_code.eq.$cleanCode')
            .maybeSingle();

        if (fallback != null) {
          return Company.fromJson(fallback);
        }
      } catch (_) {}

      throw Exception('Erreur base de données: ${e.message}');
    } on SocketException {
      throw Exception('Erreur réseau. Veuillez vérifier votre connexion Internet.');
    } catch (e) {
      if (e is Exception) rethrow;
      throw Exception('Une erreur est survenue lors de la vérification du code: $e');
    }
  }
}
