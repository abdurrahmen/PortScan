import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/services/session_service.dart';
import '../models/pv_report.dart';

abstract class PvReportRepository {
  Stream<List<PvReport>> watchAll();
  Future<List<PvReport>> getAll();
  Future<PvReport?> getByVin(String vin);
  Future<PvReport?> getLastReport();
  Future<String> getSignedPdfUrl(String pdfPath, {int expiresIn = 300});
}

class SupabasePvReportRepository implements PvReportRepository {
  final SupabaseClient supabase;
  final String companyId;

  SupabasePvReportRepository({
    required this.supabase,
    required this.companyId,
  });

  @override
  Stream<List<PvReport>> watchAll() {
    return supabase
        .from('pv_reports')
        .stream(primaryKey: ['id'])
        .eq('company_id', companyId)
        .order('created_at', ascending: false)
        .map((rows) => rows.map((r) => PvReport.fromMap(r)).toList());
  }

  @override
  Future<List<PvReport>> getAll() async {
    final rows = await supabase
        .from('pv_reports')
        .select()
        .eq('company_id', companyId)
        .order('created_at', ascending: false);
    return (rows as List).map((r) => PvReport.fromMap(r)).toList();
  }

  @override
  Future<PvReport?> getByVin(String vin) async {
    final cleanVin = vin.trim().toUpperCase();
    final row = await supabase
        .from('pv_reports')
        .select()
        .eq('company_id', companyId)
        .eq('vin', cleanVin)
        .order('created_at', ascending: false)
        .limit(1)
        .maybeSingle();
    if (row == null) return null;
    return PvReport.fromMap(row);
  }

  @override
  Future<PvReport?> getLastReport() async {
    final row = await supabase
        .from('pv_reports')
        .select()
        .eq('company_id', companyId)
        .order('created_at', ascending: false)
        .limit(1)
        .maybeSingle();
    if (row == null) return null;
    return PvReport.fromMap(row);
  }

  @override
  Future<String> getSignedPdfUrl(String pdfPath, {int expiresIn = 300}) async {
    final cleanPath = pdfPath.trim().replaceFirst('pv-reports/', '');
    return await supabase.storage.from('pv-reports').createSignedUrl(cleanPath, expiresIn);
  }
}

final pvReportRepositoryProvider = Provider<PvReportRepository?>((ref) {
  final session = ref.watch(sessionProvider);
  if (session == null) return null;
  return SupabasePvReportRepository(
    supabase: Supabase.instance.client,
    companyId: session.companyId,
  );
});

final pvReportsStreamProvider = StreamProvider<List<PvReport>>((ref) {
  final repo = ref.watch(pvReportRepositoryProvider);
  if (repo == null) return const Stream.empty();
  return repo.watchAll();
});
