import 'dart:typed_data';
import 'dart:math';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models.dart';
import '../mock_data.dart';
import '../../core/services/session_service.dart';
import 'repository_helpers.dart';

final reserveRepositoryProvider = Provider<ReserveRepository?>((ref) {
  final companyId = companyIdFromSession(ref.watch(sessionProvider));
  if (companyId == null) return null;
  return SupabaseReserveRepository(
    supabase: supabaseClient,
    companyId: companyId,
  );
});

final reserveItemsStreamProvider = StreamProvider<List<ReserveItem>>((ref) {
  final repo = ref.watch(reserveRepositoryProvider);
  if (repo == null) return Stream.value([]);
  return repo.watchReserveItems();
});

abstract class ReserveRepository {
  Future<List<ReserveItem>> getReserveItems();
  Stream<List<ReserveItem>> watchReserveItems();
  Future<void> addReserveItem({
    required String vin,
    required String? model,
    required String categoryId,
    required String employeeId,
    required String employeeName,
    required Map<String, List<int>> photoData,
    required VehicleType type,
    int? km,
    String? notes,
  });
  Future<void> deleteReserveItem(String id);
}

class MockReserveRepository implements ReserveRepository {
  @override
  Future<List<ReserveItem>> getReserveItems() async {
    return MockData.reserveItems;
  }

  @override
  Stream<List<ReserveItem>> watchReserveItems() {
    return Stream.value(MockData.reserveItems);
  }

  @override
  Future<void> addReserveItem({
    required String vin,
    required String? model,
    required String categoryId,
    required String employeeId,
    required String employeeName,
    required Map<String, List<int>> photoData,
    required VehicleType type,
    int? km,
    String? notes,
  }) async {
    MockData.reserveItems.add(ReserveItem(
      id: 'r${MockData.reserveItems.length + 1}',
      vin: vin,
      model: model,
      categoryId: categoryId,
      employeeId: employeeId,
      employeeName: employeeName,
      timestamp: DateTime.now(),
      status: 'captured',
      notes: notes,
    ));
  }

  @override
  Future<void> deleteReserveItem(String id) async {
    MockData.reserveItems.removeWhere((r) => r.id == id);
  }
}

class SupabaseReserveRepository implements ReserveRepository {
  final SupabaseClient supabase;
  final String companyId;

  SupabaseReserveRepository({required this.supabase, required this.companyId});

  String _generateUuid() {
    final random = Random();
    final buffer = StringBuffer();
    for (var i = 0; i < 16; i++) {
      buffer.write(random.nextInt(256).toRadixString(16).padLeft(2, '0'));
    }
    final s = buffer.toString();
    return '${s.substring(0, 8)}-${s.substring(8, 12)}-${s.substring(12, 16)}-${s.substring(16, 20)}-${s.substring(20, 32)}';
  }

  ReserveItem _mapRow(Map<String, dynamic> row) {
    final membersMap = row['members'] as Map<String, dynamic>?;
    
    // Check if match_to_vin has a linked vessel/vehicle
    // Wait, row might not select that, we can do join if available.
    // e.g. vehicles(vessels(name))
    final vehiclesMap = row['vehicles'] as Map<String, dynamic>?;
    final vesselsMap = vehiclesMap != null ? vehiclesMap['vessels'] as Map<String, dynamic>? : null;
    final linkedVesselName = vesselsMap != null ? vesselsMap['name'] as String? : null;

    final createdAtStr = row['created_at'] as String?;
    DateTime timestamp = DateTime.now();
    if (createdAtStr != null) {
      try {
        timestamp = DateTime.parse(createdAtStr).toLocal();
      } catch (_) {}
    }

    final categoriesMap = row['vehicle_categories'] as Map<String, dynamic>?;

    return ReserveItem(
      id: row['id'] as String,
      vin: row['vin'] as String? ?? '',
      model: row['model'] as String?,
      categoryId: row['category_id'] as String? ?? '',
      employeeId: row['member_id'] as String? ?? '',
      employeeName: membersMap?['name'] as String? ?? 'Samir Nasri',
      timestamp: timestamp,
      status: row['state'] as String? ?? 'captured',
      linkedVesselName: linkedVesselName,
      notes: row['notes'] as String?,
      categoryName: categoriesMap?['name'] as String?,
      categoryColorIndex: categoriesMap?['color_index'] as int?,
    );
  }

  @override
  Future<List<ReserveItem>> getReserveItems() async {
    try {
      // Join members (to get employeeName) and vehicles.vessels (to get linkedVesselName) if matched
      final data = await supabase
          .from('reserve_inspections')
          .select('*, members(name), vehicle_categories(name, color_index)')
          .eq('company_id', companyId)
          .order('created_at', ascending: false);

      final List<dynamic> list = data as List<dynamic>;
      final List<ReserveItem> result = [];

      for (var row in list) {
        // If matched_to_vin is present, we can look up the vessel name from vehicle
        Map<String, dynamic>? vehicleJoin;
        final matchedToVin = row['matched_to_vin'] as String?;
        if (matchedToVin != null) {
          try {
            final vehRes = await supabase
                .from('vehicles')
                .select('*, vessels(name)')
                .eq('company_id', companyId)
                .eq('vin', matchedToVin)
                .maybeSingle();
            vehicleJoin = vehRes as Map<String, dynamic>?;
          } catch (_) {}
        }
        
        final rowMap = Map<String, dynamic>.from(row as Map);
        if (vehicleJoin != null) {
          rowMap['vehicles'] = vehicleJoin;
        }

        result.add(_mapRow(rowMap));
      }
      return result;
    } on PostgrestException catch (e) {
      throw AppException('Erreur base de données: ${e.message}');
    } catch (e) {
      throw AppException('Erreur de connexion. Vérifiez votre réseau.');
    }
  }

  @override
  Stream<List<ReserveItem>> watchReserveItems() {
    return supabase
        .from('reserve_inspections')
        .stream(primaryKey: ['id'])
        .eq('company_id', companyId)
        .order('created_at', ascending: false)
        .asyncMap((rows) async {
          return await getReserveItems();
        });
  }

  @override
  Future<void> addReserveItem({
    required String vin,
    required String? model,
    required String categoryId,
    required String employeeId,
    required String employeeName,
    required Map<String, List<int>> photoData,
    required VehicleType type,
    int? km,
    String? notes,
  }) async {
    try {
      final reserveId = _generateUuid();
      final Map<String, String> photoUrls = {};

      for (var entry in photoData.entries) {
        final key = entry.key;
        final bytes = entry.value;
        final path = '$companyId/reserve_$reserveId/$key.jpg';

        await supabase.storage
            .from('inspection-photos')
            .uploadBinary(
              path,
              Uint8List.fromList(bytes),
              fileOptions: const FileOptions(contentType: 'image/jpeg', upsert: true),
            );

        final publicUrl = supabase.storage.from('inspection-photos').getPublicUrl(path);
        photoUrls[key] = publicUrl;
      }

      await supabase.from('reserve_inspections').insert({
        'id': reserveId,
        'company_id': companyId,
        'vin': vin.isEmpty ? null : vin,
        'type': type == VehicleType.ancienne ? 'ancienne' : 'recente',
        'category_id': categoryId.isEmpty ? null : categoryId,
        'model': model,
        'km': km,
        'notes': notes,
        'photos': photoUrls,
        'state': 'captured',
        'member_id': employeeId,
      });
    } on PostgrestException catch (e) {
      throw AppException('Erreur base de données: ${e.message}');
    } catch (e) {
      throw AppException('Erreur de connexion. Vérifiez votre réseau.');
    }
  }

  @override
  Future<void> deleteReserveItem(String id) async {
    try {
      await supabase.from('reserve_inspections').delete().eq('id', id);
    } on PostgrestException catch (e) {
      throw AppException('Erreur base de données: ${e.message}');
    } catch (e) {
      throw AppException('Erreur de connexion. Vérifiez votre réseau.');
    }
  }
}
