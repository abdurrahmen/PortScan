import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/services/session_service.dart';
import '../models/vehicle_model_spec.dart';

abstract class VehicleModelSpecRepository {
  Future<List<VehicleModelSpec>> list();
  Stream<List<VehicleModelSpec>> watchAll();
  Future<VehicleModelSpec?> getById(String id);
  Future<VehicleModelSpec> create({
    required String name,
    required Map<String, String> specs,
    List<String> aliases = const [],
  });
  Future<VehicleModelSpec> update({
    required String id,
    required String name,
    required Map<String, String> specs,
    List<String>? aliases,
  });
  Future<VehicleModelSpec> duplicate(String id);
  Future<void> delete(String id);
  Future<void> addAlias(String id, String alias);
  Future<void> removeAlias(String id, String alias);
}

class SupabaseVehicleModelSpecRepository implements VehicleModelSpecRepository {
  final SupabaseClient supabase;
  final String companyId;

  SupabaseVehicleModelSpecRepository({
    required this.supabase,
    required this.companyId,
  });

  @override
  Future<List<VehicleModelSpec>> list() async {
    final response = await supabase
        .from('vehicle_model_specs')
        .select()
        .eq('company_id', companyId)
        .order('name');
    final List<dynamic> rows = response as List<dynamic>;
    return rows.map((r) => VehicleModelSpec.fromRow(r as Map<String, dynamic>)).toList();
  }

  @override
  Stream<List<VehicleModelSpec>> watchAll() {
    return supabase
        .from('vehicle_model_specs')
        .stream(primaryKey: ['id'])
        .eq('company_id', companyId)
        .order('name')
        .map((rows) => rows.map((r) => VehicleModelSpec.fromRow(r)).toList());
  }

  @override
  Future<VehicleModelSpec?> getById(String id) async {
    final response = await supabase
        .from('vehicle_model_specs')
        .select()
        .eq('company_id', companyId)
        .eq('id', id)
        .maybeSingle();
    if (response == null) return null;
    return VehicleModelSpec.fromRow(response);
  }

  @override
  Future<VehicleModelSpec> create({
    required String name,
    required Map<String, String> specs,
    List<String> aliases = const [],
  }) async {
    final now = DateTime.now().toUtc().toIso8601String();
    final response = await supabase
        .from('vehicle_model_specs')
        .insert({
          'company_id': companyId,
          'name': name.trim(),
          'aliases': aliases,
          'specs': specs,
          'created_at': now,
          'updated_at': now,
        })
        .select()
        .single();
    return VehicleModelSpec.fromRow(response);
  }

  @override
  Future<VehicleModelSpec> update({
    required String id,
    required String name,
    required Map<String, String> specs,
    List<String>? aliases,
  }) async {
    final now = DateTime.now().toUtc().toIso8601String();
    final updateMap = <String, dynamic>{
      'name': name.trim(),
      'specs': specs,
      'updated_at': now,
    };
    if (aliases != null) {
      updateMap['aliases'] = aliases;
    }

    final response = await supabase
        .from('vehicle_model_specs')
        .update(updateMap)
        .eq('company_id', companyId)
        .eq('id', id)
        .select()
        .single();
    return VehicleModelSpec.fromRow(response);
  }

  @override
  Future<VehicleModelSpec> duplicate(String id) async {
    final orig = await getById(id);
    if (orig == null) throw AppException('Fiche introuvable');
    final newName = '${orig.name} (copie)';
    return create(
      name: newName,
      specs: Map<String, String>.from(orig.specs),
      aliases: [],
    );
  }

  @override
  Future<void> delete(String id) async {
    await supabase
        .from('vehicle_model_specs')
        .delete()
        .eq('company_id', companyId)
        .eq('id', id);
  }

  @override
  Future<void> addAlias(String id, String alias) async {
    final trimmed = alias.trim();
    if (trimmed.isEmpty) return;

    // Check if alias already exists on another fiche in this company
    final all = await list();
    for (final f in all) {
      if (f.id != id && f.aliases.any((a) => a.toLowerCase() == trimmed.toLowerCase())) {
        return; // Don't add if already exists on another fiche
      }
    }

    final current = all.firstWhere((f) => f.id == id, orElse: () => throw AppException('Fiche introuvable'));
    if (current.aliases.any((a) => a.toLowerCase() == trimmed.toLowerCase())) {
      return; // Already present
    }

    final updatedAliases = [...current.aliases, trimmed];
    await update(
      id: id,
      name: current.name,
      specs: current.specs,
      aliases: updatedAliases,
    );
  }

  @override
  Future<void> removeAlias(String id, String alias) async {
    final current = await getById(id);
    if (current == null) return;
    final updatedAliases = current.aliases.where((a) => a != alias).toList();
    await update(
      id: id,
      name: current.name,
      specs: current.specs,
      aliases: updatedAliases,
    );
  }
}

final vehicleModelSpecRepositoryProvider = Provider<VehicleModelSpecRepository?>((ref) {
  final session = ref.watch(sessionProvider);
  if (session == null || session.companyId.isEmpty) return null;
  return SupabaseVehicleModelSpecRepository(
    supabase: Supabase.instance.client,
    companyId: session.companyId,
  );
});

final vehicleModelSpecsStreamProvider = StreamProvider<List<VehicleModelSpec>>((ref) {
  final repo = ref.watch(vehicleModelSpecRepositoryProvider);
  if (repo == null) return const Stream.empty();
  return repo.watchAll();
});
