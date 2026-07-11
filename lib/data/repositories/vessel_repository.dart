import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models.dart';
import '../mock_data.dart';
import '../../core/services/session_service.dart';
import 'repository_helpers.dart';

final vesselRepositoryProvider = Provider<VesselRepository?>((ref) {
  final companyId = companyIdFromSession(ref.watch(sessionProvider));
  if (companyId == null) return null;
  return SupabaseVesselRepository(
    supabase: supabaseClient,
    companyId: companyId,
  );
});

final vesselsStreamProvider = StreamProvider<List<Vessel>>((ref) {
  final repo = ref.watch(vesselRepositoryProvider);
  if (repo == null) return Stream.value([]);
  return repo.watchVessels();
});

abstract class VesselRepository {
  Future<List<Vessel>> getVessels();
  Stream<List<Vessel>> watchVessels();
  Future<void> addVessel(String name);
  Future<void> updateVesselStatus(String id, String status);
  Future<void> updateExpectedOldVehicles(String id, int count);
  Future<void> deleteVessel(String id);
}

class MockVesselRepository implements VesselRepository {
  @override
  Future<List<Vessel>> getVessels() async {
    return MockData.vessels;
  }

  @override
  Stream<List<Vessel>> watchVessels() {
    return Stream.value(MockData.vessels);
  }

  @override
  Future<void> addVessel(String name) async {
    MockData.vessels.add(Vessel(
      id: 'v${MockData.vessels.length + 1}',
      name: name,
      status: 'actif',
      vehicles: [],
    ));
  }

  @override
  Future<void> updateVesselStatus(String id, String status) async {
    final idx = MockData.vessels.indexWhere((v) => v.id == id);
    if (idx != -1) {
      final old = MockData.vessels[idx];
      MockData.vessels[idx] = Vessel(
        id: old.id,
        name: old.name,
        totalRecente: old.totalRecente,
        foundRecente: old.foundRecente,
        expectedAncienne: old.expectedAncienne,
        foundAncienne: old.foundAncienne,
        status: status,
        vehicles: old.vehicles,
      );
    }
  }

  @override
  Future<void> updateExpectedOldVehicles(String id, int count) async {}

  @override
  Future<void> deleteVessel(String id) async {
    MockData.vessels.removeWhere((v) => v.id == id);
  }
}

class SupabaseVesselRepository implements VesselRepository {
  final SupabaseClient supabase;
  final String companyId;

  SupabaseVesselRepository({required this.supabase, required this.companyId});

  Vessel _mapRow(Map<String, dynamic> row) {
    // status mapping table: ('active' -> 'actif', 'completed' -> 'terminé', 'archived' -> 'archivé')
    String localStatus = 'actif';
    final dbStatus = row['status'] as String?;
    if (dbStatus == 'completed') localStatus = 'terminé';
    if (dbStatus == 'archived') localStatus = 'archivé';

    return Vessel(
      id: row['id'] as String,
      name: row['name'] as String,
      totalRecente: row['total_recente'] as int? ?? 0,
      foundRecente: row['found_recente'] as int? ?? 0,
      expectedAncienne: row['expected_old_vehicles'] as int? ?? 0,
      foundAncienne: row['found_old_vehicles'] as int? ?? 0,
      status: localStatus,
      vehicles: const [],
    );
  }

  @override
  Future<List<Vessel>> getVessels() async {
    try {
      final data = await supabase
          .from('vessel_progress')
          .select()
          .eq('company_id', companyId)
          .order('name');
      final List<dynamic> list = data as List<dynamic>;
      return list.map((row) => _mapRow(row as Map<String, dynamic>)).toList();
    } on PostgrestException catch (e) {
      throw AppException('Erreur base de données: ${e.message}');
    } catch (e) {
      throw AppException('Erreur de connexion. Vérifiez votre réseau.');
    }
  }

  @override
  Stream<List<Vessel>> watchVessels() {
    // Since view doesn't support direct supabase stream, we will stream the vessels table
    // and fetch the views dynamically, or we can stream the vessels table and compute the counts.
    // Let's stream the vessels table and fetch the progress or map them.
    // Wait, let's stream the vessels table and map them, using the stream to notify, then running a fetch on progress.
    return supabase
        .from('vessels')
        .stream(primaryKey: ['id'])
        .eq('company_id', companyId)
        .order('name')
        .asyncMap((rows) async {
          // Fetch current progress view for the company to return detailed count metrics
          final progressData = await supabase
              .from('vessel_progress')
              .select()
              .eq('company_id', companyId)
              .order('name');
          final List<dynamic> pList = progressData as List<dynamic>;
          return pList.map((row) => _mapRow(row as Map<String, dynamic>)).toList();
        });
  }

  @override
  Future<void> addVessel(String name) async {
    try {
      await supabase.from('vessels').insert({
        'company_id': companyId,
        'name': name,
        'status': 'active',
      });
    } on PostgrestException catch (e) {
      throw AppException('Erreur base de données: ${e.message}');
    } catch (e) {
      throw AppException('Erreur de connexion. Vérifiez votre réseau.');
    }
  }

  @override
  Future<void> updateVesselStatus(String id, String status) async {
    try {
      // Map local status to DB status
      String dbStatus = 'active';
      if (status == 'terminé') dbStatus = 'completed';
      if (status == 'archivé') dbStatus = 'archived';

      await supabase.from('vessels').update({
        'status': dbStatus,
      }).eq('id', id);
    } on PostgrestException catch (e) {
      throw AppException('Erreur base de données: ${e.message}');
    } catch (e) {
      throw AppException('Erreur de connexion. Vérifiez votre réseau.');
    }
  }

  @override
  Future<void> updateExpectedOldVehicles(String id, int count) async {
    try {
      await supabase.from('vessels').update({
        'expected_old_vehicles': count,
      }).eq('id', id).eq('company_id', companyId);
    } on PostgrestException catch (e) {
      throw AppException('Erreur base de données: ${e.message}');
    } catch (e) {
      throw AppException('Erreur de connexion. Vérifiez votre réseau.');
    }
  }

  @override
  Future<void> deleteVessel(String id) async {
    try {
      // ON DELETE CASCADE on vessels will also remove all vehicles for this vessel.
      await supabase
          .from('vessels')
          .delete()
          .eq('id', id)
          .eq('company_id', companyId);
    } on PostgrestException catch (e) {
      throw AppException('Erreur base de données: ${e.message}');
    } catch (e) {
      throw AppException('Erreur de connexion. Vérifiez votre réseau.');
    }
  }
}
