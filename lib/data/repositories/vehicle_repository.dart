import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models.dart';
import '../mock_data.dart';
import '../../core/services/session_service.dart';
import '../../core/services/push_notification_service.dart';
import 'repository_helpers.dart';

final vehicleRepositoryProvider = Provider<VehicleRepository?>((ref) {
  final session = ref.watch(sessionProvider);
  if (session == null) return null;
  return SupabaseVehicleRepository(
    supabase: supabaseClient,
    companyId: session.companyId,
    memberId: session.memberId,
    memberName: session.name,
  );
});

final vehiclesStreamProvider = StreamProvider<List<Vehicle>>((ref) {
  final repo = ref.watch(vehicleRepositoryProvider);
  if (repo == null) return Stream.value([]);
  return repo.watchAllVehicles();
});

final vehiclesForVesselStreamProvider = StreamProvider.family<List<Vehicle>, String>((ref, vesselId) {
  final repo = ref.watch(vehicleRepositoryProvider);
  if (repo == null) return Stream.value([]);
  return repo.watchVehiclesForVessel(vesselId);
});

abstract class VehicleRepository {
  Future<Vehicle?> getVehicleByVin(String vin);
  Future<List<Vehicle>> getVehiclesForVessel(String vesselId);
  Stream<List<Vehicle>> watchVehiclesForVessel(String vesselId);
  Stream<List<Vehicle>> watchAllVehicles();
  Future<void> updateVehicleStatus(String vin, VehicleStatus status);
  Future<void> addVehicle({
    required String vin,
    required String vesselId,
    String? model,
    String? transiteur,
    String? categoryId,
    String? ownerName,
    bool urgent,
  });
  Future<void> updateVehicle({
    required String vin,
    String? model,
    String? transiteur,
    String? categoryId,
    String? vesselId,
    String? ownerName,
    bool? urgent,
  });
  Future<void> deleteVehicle(String vin);
}

class MockVehicleRepository implements VehicleRepository {
  @override
  Future<Vehicle?> getVehicleByVin(String vin) async {
    for (var v in MockData.vessels) {
      for (var veh in v.vehicles) {
        if (veh.vin == vin) return veh;
      }
    }
    return null;
  }

  @override
  Future<List<Vehicle>> getVehiclesForVessel(String vesselId) async {
    final vessel = MockData.vessels.firstWhere(
      (v) => v.id == vesselId,
      orElse: () => Vessel(id: '', name: '', vehicles: []),
    );
    return vessel.vehicles;
  }

  @override
  Stream<List<Vehicle>> watchVehiclesForVessel(String vesselId) {
    return Stream.value(MockData.vessels.firstWhere((v) => v.id == vesselId).vehicles);
  }

  @override
  Stream<List<Vehicle>> watchAllVehicles() {
    final List<Vehicle> all = [];
    for (var v in MockData.vessels) {
      all.addAll(v.vehicles);
    }
    return Stream.value(all);
  }

  @override
  Future<void> updateVehicleStatus(String vin, VehicleStatus status) async {
    for (int i = 0; i < MockData.vessels.length; i++) {
      final v = MockData.vessels[i];
      final List<Vehicle> updatedVehicles = [];
      bool found = false;
      for (var veh in v.vehicles) {
        if (veh.vin == vin) {
          found = true;
          updatedVehicles.add(Vehicle(
            id: veh.id,
            vin: veh.vin,
            model: veh.model,
            type: veh.type,
            status: status,
            categoryId: veh.categoryId,
            foundByName: veh.foundByName,
            foundTime: veh.foundTime,
            vesselId: veh.vesselId,
            urgent: veh.urgent,
            transiteur: veh.transiteur,
            ownerName: veh.ownerName,
          ));
        } else {
          updatedVehicles.add(veh);
        }
      }
      if (found) {
        MockData.vessels[i] = Vessel(
          id: v.id,
          name: v.name,
          totalRecente: v.totalRecente,
          foundRecente: status == VehicleStatus.trouve || status == VehicleStatus.fait || status == VehicleStatus.capture
              ? v.foundRecente + 1
              : v.foundRecente,
          expectedAncienne: v.expectedAncienne,
          foundAncienne: v.foundAncienne,
          status: v.status,
          vehicles: updatedVehicles,
        );
      }
    }
  }

  @override
  Future<void> addVehicle({
    required String vin,
    required String vesselId,
    String? model,
    String? transiteur,
    String? categoryId,
    String? ownerName,
    bool urgent = false,
  }) async {}

  @override
  Future<void> updateVehicle({
    required String vin,
    String? model,
    String? transiteur,
    String? categoryId,
    String? vesselId,
    String? ownerName,
    bool? urgent,
  }) async {}

  @override
  Future<void> deleteVehicle(String vin) async {}
}

class SupabaseVehicleRepository implements VehicleRepository {
  final SupabaseClient supabase;
  final String companyId;
  final String memberId;
  final String memberName;

  // Simple in-memory cache for mapping member names to ids
  static final Map<String, String> _memberNamesCache = {};

  SupabaseVehicleRepository({
    required this.supabase,
    required this.companyId,
    required this.memberId,
    required this.memberName,
  });

  Future<void> _primeMemberCache() async {
    if (_memberNamesCache.isNotEmpty) return;
    try {
      final data = await supabase
          .from('members')
          .select('id, name')
          .eq('company_id', companyId);
      for (var row in (data as List)) {
        _memberNamesCache[row['id'] as String] = row['name'] as String;
      }
    } catch (_) {}
  }

  Future<Vehicle> _mapRow(Map<String, dynamic> row) async {
    await _primeMemberCache();

    VehicleStatus status = VehicleStatus.enAttente;
    final stateStr = row['state'] as String? ?? 'pending';
    if (stateStr == 'found') status = VehicleStatus.trouve;
    if (stateStr == 'done') status = VehicleStatus.fait;
    if (stateStr == 'captured') status = VehicleStatus.capture;

    final foundByMemberId = row['found_by_member_id'] as String?;
    final foundByName = foundByMemberId != null ? _memberNamesCache[foundByMemberId] : null;

    String? foundTime;
    final foundAtStr = row['found_at'] as String?;
    if (foundAtStr != null) {
      try {
        final parsed = DateTime.parse(foundAtStr).toLocal();
        foundTime = '${parsed.hour.toString().padLeft(2, '0')}h${parsed.minute.toString().padLeft(2, '0')}';
      } catch (_) {}
    }

    return Vehicle(
      id: '${row['vessel_id']}_${row['vin']}',
      vin: row['vin'] as String,
      model: row['model'] as String? ?? 'Inconnu',
      type: VehicleType.recente,
      status: status,
      categoryId: row['category_id'] as String?,
      foundByName: foundByName,
      foundTime: foundTime,
      vesselId: row['vessel_id'] as String,
      urgent: row['urgent'] as bool? ?? false,
      transiteur: row['transiteur'] as String?,
      ownerName: row['owner_name'] as String?,
    );
  }

  @override
  Future<Vehicle?> getVehicleByVin(String vin) async {
    try {
      final data = await supabase
          .from('vehicles')
          .select()
          .eq('company_id', companyId)
          .eq('vin', vin)
          .maybeSingle();
      if (data == null) return null;
      return await _mapRow(data);
    } on PostgrestException catch (e) {
      throw AppException('Erreur base de données: ${e.message}');
    } catch (e) {
      throw AppException('Erreur de connexion. Vérifiez votre réseau.');
    }
  }

  @override
  Future<List<Vehicle>> getVehiclesForVessel(String vesselId) async {
    try {
      final data = await supabase
          .from('vehicles')
          .select()
          .eq('company_id', companyId)
          .eq('vessel_id', vesselId);

      final List<dynamic> list = data as List<dynamic>;
      final List<Vehicle> result = [];
      for (var row in list) {
        result.add(await _mapRow(row as Map<String, dynamic>));
      }
      return result;
    } on PostgrestException catch (e) {
      throw AppException('Erreur base de données: ${e.message}');
    } catch (e) {
      throw AppException('Erreur de connexion. Vérifiez votre réseau.');
    }
  }

  List<Vehicle> _sortVehiclesList(List<Vehicle> list) {
    return list..sort((a, b) {
      final aUrgent = (a.urgent && a.status == VehicleStatus.enAttente) ? 0 : 1;
      final bUrgent = (b.urgent && b.status == VehicleStatus.enAttente) ? 0 : 1;
      if (aUrgent != bUrgent) return aUrgent.compareTo(bUrgent);
      final stateOrder = {VehicleStatus.enAttente: 0, VehicleStatus.trouve: 1, VehicleStatus.fait: 2, VehicleStatus.capture: 3, VehicleStatus.horsListe: 4};
      final sc = stateOrder[a.status]!.compareTo(stateOrder[b.status]!);
      if (sc != 0) return sc;
      return a.vin.compareTo(b.vin);
    });
  }

  @override
  Stream<List<Vehicle>> watchVehiclesForVessel(String vesselId) {
    return supabase
        .from('vehicles')
        .stream(primaryKey: ['vin', 'company_id'])
        .eq('company_id', companyId)
        .asyncMap((rows) async {
          final filtered = rows.where((r) => r['vessel_id'] == vesselId);
          final List<Vehicle> mappedList = [];
          for (var row in filtered) {
            mappedList.add(await _mapRow(row));
          }
          return _sortVehiclesList(mappedList);
        });
  }

  @override
  Stream<List<Vehicle>> watchAllVehicles() {
    return supabase
        .from('vehicles')
        .stream(primaryKey: ['vin', 'company_id'])
        .eq('company_id', companyId)
        .asyncMap((rows) async {
          final List<Vehicle> mappedList = [];
          for (var row in rows) {
            mappedList.add(await _mapRow(row));
          }
          return _sortVehiclesList(mappedList);
        });
  }

  @override
  Future<void> updateVehicleStatus(String vin, VehicleStatus status) async {
    try {
      String dbState = 'pending';
      if (status == VehicleStatus.trouve) dbState = 'found';
      if (status == VehicleStatus.fait) dbState = 'done';

      final Map<String, dynamic> updates = {'state': dbState};
      if (dbState == 'done') {
        updates['done_at'] = DateTime.now().toUtc().toIso8601String();
      }
      if (dbState == 'pending') {
        updates['found_by_member_id'] = null;
        updates['found_at'] = null;
        updates['done_at'] = null;
        updates['reserve_matched'] = false;
      }

      // Fetch vehicle details before update to formulate rich notification
      final vehicleRow = await supabase
          .from('vehicles')
          .select('vessel_id, model')
          .eq('company_id', companyId)
          .eq('vin', vin)
          .maybeSingle();

      String? vesselName;
      String? vesselId;
      if (vehicleRow != null) {
        vesselId = vehicleRow['vessel_id'] as String?;
        if (vesselId != null) {
          final vesselRowData = await supabase
              .from('vessels')
              .select('name')
              .eq('id', vesselId)
              .maybeSingle();
          if (vesselRowData != null) {
            vesselName = vesselRowData['name'] as String;
          }
        }
      }

      await supabase
          .from('vehicles')
          .update(updates)
          .eq('company_id', companyId)
          .eq('vin', vin);

      final shortVin = vin.length > 6 ? vin.substring(vin.length - 6) : vin;
      final modelStr = (vehicleRow?['model'] as String?) ?? 'Véhicule';
      final vesselSuffix = vesselName != null ? ' sur le navire $vesselName' : '';

      if (dbState == 'done') {
        if (vesselId != null) {
          await PushNotificationService.checkAndNotifyVesselCompletion(
            supabase,
            companyId,
            vesselId,
          );
        }
        await PushNotificationService.sendNotificationToAllMembers(
          supabase: supabase,
          companyId: companyId,
          title: 'Véhicule terminé',
          body: 'Le véhicule $modelStr (VIN: ...$shortVin)$vesselSuffix a été marqué comme fait (terminé).',
          data: {
            'type': 'vehicle_state_change',
            'state': 'done',
            'vin': vin,
            if (vesselId != null) 'vessel_id': vesselId,
          },
          excludeMemberId: memberId,
        );
      } else if (dbState == 'found') {
        await PushNotificationService.sendNotificationToAllMembers(
          supabase: supabase,
          companyId: companyId,
          title: 'Véhicule trouvé',
          body: '$memberName a trouvé le véhicule $modelStr (VIN: ...$shortVin)$vesselSuffix.',
          data: {
            'type': 'vehicle_state_change',
            'state': 'found',
            'vin': vin,
            if (vesselId != null) 'vessel_id': vesselId,
          },
          excludeMemberId: memberId,
        );
      } else if (dbState == 'pending') {
        await PushNotificationService.sendNotificationToAllMembers(
          supabase: supabase,
          companyId: companyId,
          title: 'Véhicule en attente',
          body: 'Le véhicule $modelStr (VIN: ...$shortVin)$vesselSuffix a été remis en attente.',
          data: {
            'type': 'vehicle_state_change',
            'state': 'pending',
            'vin': vin,
            if (vesselId != null) 'vessel_id': vesselId,
          },
          excludeMemberId: memberId,
        );
      }
    } on PostgrestException catch (e) {
      throw AppException('Erreur base de données: ${e.message}');
    } catch (e) {
      throw AppException('Erreur de connexion. Vérifiez votre réseau.');
    }
  }

  @override
  Future<void> addVehicle({
    required String vin,
    required String vesselId,
    String? model,
    String? transiteur,
    String? categoryId,
    String? ownerName,
    bool urgent = false,
  }) async {
    try {
      await supabase.from('vehicles').insert({
        'vin': vin.trim().toUpperCase(),
        'company_id': companyId,
        'vessel_id': vesselId,
        'model': model?.trim().isEmpty == true ? null : model?.trim(),
        'transiteur': transiteur?.trim().isEmpty == true ? null : transiteur?.trim(),
        'category_id': categoryId?.isEmpty == true ? null : categoryId,
        'owner_name': ownerName?.trim().isEmpty == true ? null : ownerName?.trim().toUpperCase(),
        'state': 'pending',
        'urgent': urgent,
        'reserve_matched': false,
      });

      // Fetch vessel name
      String? vesselName;
      try {
        final vesselRow = await supabase
            .from('vessels')
            .select('name')
            .eq('id', vesselId)
            .maybeSingle();
        if (vesselRow != null) {
          vesselName = vesselRow['name'] as String;
        }
      } catch (_) {}

      final shortVin = vin.length > 6 ? vin.substring(vin.length - 6) : vin;
      final modelStr = model?.isNotEmpty == true ? model : 'Véhicule';
      final vesselSuffix = vesselName != null ? ' sur le navire $vesselName' : '';

      await PushNotificationService.sendNotificationToAllMembers(
        supabase: supabase,
        companyId: companyId,
        title: 'Nouveau véhicule disponible',
        body: 'Le véhicule $modelStr (VIN: ...$shortVin) a été ajouté$vesselSuffix.',
        data: {
          'type': 'new_vehicle',
          'vin': vin,
          'vessel_id': vesselId,
        },
        excludeMemberId: memberId,
      );
    } on PostgrestException catch (e) {
      throw AppException('Erreur base de données: ${e.message}');
    } catch (e) {
      throw AppException('Erreur de connexion. Vérifiez votre réseau.');
    }
  }

  @override
  Future<void> updateVehicle({
    required String vin,
    String? model,
    String? transiteur,
    String? categoryId,
    String? vesselId,
    String? ownerName,
    bool? urgent,
  }) async {
    try {
      final Map<String, dynamic> updates = {};
      if (model != null) updates['model'] = model.trim().isEmpty ? null : model.trim();
      if (transiteur != null) updates['transiteur'] = transiteur.trim().isEmpty ? null : transiteur.trim();
      if (categoryId != null) updates['category_id'] = categoryId.isEmpty ? null : categoryId;
      if (vesselId != null) updates['vessel_id'] = vesselId;
      if (ownerName != null) updates['owner_name'] = ownerName.trim().isEmpty ? null : ownerName.trim().toUpperCase();
      if (urgent != null) updates['urgent'] = urgent;
      if (updates.isEmpty) return;

      await supabase
          .from('vehicles')
          .update(updates)
          .eq('company_id', companyId)
          .eq('vin', vin);

      if (urgent == true) {
        // Fetch vehicle model and vessel_id
        final vehicleRow = await supabase
            .from('vehicles')
            .select('model, vessel_id')
            .eq('company_id', companyId)
            .eq('vin', vin)
            .maybeSingle();

        String? vesselName;
        String? actualVesselId;
        if (vehicleRow != null) {
          actualVesselId = vehicleRow['vessel_id'] as String?;
          if (actualVesselId != null) {
            final vesselRowData = await supabase
                .from('vessels')
                .select('name')
                .eq('id', actualVesselId)
                .maybeSingle();
            if (vesselRowData != null) {
              vesselName = vesselRowData['name'] as String;
            }
          }
        }

        final modelStr = (vehicleRow?['model'] as String?) ?? 'Véhicule';
        final shortVin = vin.length > 6 ? vin.substring(vin.length - 6) : vin;
        final vesselSuffix = vesselName != null ? ' sur le navire $vesselName' : '';

        await PushNotificationService.sendNotificationToAllMembers(
          supabase: supabase,
          companyId: companyId,
          title: 'Véhicule urgent ⚠️',
          body: 'Le véhicule $modelStr (VIN: ...$shortVin) a été marqué comme urgent$vesselSuffix !',
          data: {
            'type': 'urgent_flag',
            'vin': vin,
            if (actualVesselId != null) 'vessel_id': actualVesselId,
          },
          excludeMemberId: memberId,
        );
      }
    } on PostgrestException catch (e) {
      throw AppException('Erreur base de données: ${e.message}');
    } catch (e) {
      throw AppException('Erreur de connexion. Vérifiez votre réseau.');
    }
  }

  @override
  Future<void> deleteVehicle(String vin) async {
    try {
      await supabase
          .from('vehicles')
          .delete()
          .eq('company_id', companyId)
          .eq('vin', vin);
    } on PostgrestException catch (e) {
      throw AppException('Erreur base de données: ${e.message}');
    } catch (e) {
      throw AppException('Erreur de connexion. Vérifiez votre réseau.');
    }
  }
}
