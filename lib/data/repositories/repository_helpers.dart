import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/services/session_service.dart';

/// Shared Supabase client accessor.
SupabaseClient get supabaseClient => Supabase.instance.client;

/// Returns [companyId] when the user has joined or created a company.
/// Returns null during welcome / pre-auth flows.
String? companyIdFromSession(AppSession? session) {
  if (session == null || session.companyId.isEmpty) return null;
  return session.companyId;
}
