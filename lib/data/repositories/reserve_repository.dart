import 'dart:convert';
import 'dart:typed_data';
import 'dart:math';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:drift/drift.dart' show Value;
import '../models.dart';
import '../mock_data.dart';
import '../../core/services/session_service.dart';
import '../../core/database/local_database.dart';
import 'repository_helpers.dart';

final reserveRepositoryProvider = Provider<ReserveRepository?>((ref) {
  final companyId = companyIdFromSession(ref.watch(sessionProvider));
  if (companyId == null) return null;
  final localDb = ref.watch(localDatabaseProvider);
  return SupabaseReserveRepository(
    supabase: supabaseClient,
    companyId: companyId,
    localDb: localDb,
  );
});

final reserveItemsStreamProvider = StreamProvider<List<ReserveItem>>((ref) {
  final repo = ref.watch(reserveRepositoryProvider);
  if (repo == null) return Stream.value([]);
  return repo.watchReserveItems();
});

abstract class ReserveRepository {
  Future<List<ReserveItem>> getReserveItems({
    int? offset,
    int? limit,
    String? employeeId,
    bool? vinConfirmed,
  });
  Stream<List<ReserveItem>> watchReserveItems({int limit = 100});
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
  Future<void> addRapidCaptureItem({
    required String? vin,
    required bool vinConfirmed,
    required List<String> localPhotoPaths,
    required String employeeId,
    required String employeeName,
    String? vesselId,
  });
  Future<void> deleteReserveItem(String id);
  Future<void> batchUpdateStatus(List<String> ids, String status);
  Future<void> batchDelete(List<String> ids);
}

// ──────────────────────────────────────────────────────────────────────────────
// Mock implementation — widget tests only
// ──────────────────────────────────────────────────────────────────────────────

class MockReserveRepository implements ReserveRepository {
  @override
  Future<List<ReserveItem>> getReserveItems({
    int? offset,
    int? limit,
    String? employeeId,
    bool? vinConfirmed,
  }) async {
    Iterable<ReserveItem> items = MockData.reserveItems;
    if (employeeId != null && employeeId.isNotEmpty) {
      items = items.where((i) => i.employeeId == employeeId);
    }
    if (vinConfirmed != null) {
      items = items.where((i) => i.vinConfirmed == vinConfirmed);
    }
    if (offset != null && limit != null) {
      items = items.skip(offset).take(limit);
    }
    return items.toList();
  }

  @override
  Stream<List<ReserveItem>> watchReserveItems({int limit = 100}) {
    return Stream.value(MockData.reserveItems.take(limit).toList());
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
  Future<void> addRapidCaptureItem({
    required String? vin,
    required bool vinConfirmed,
    required List<String> localPhotoPaths,
    required String employeeId,
    required String employeeName,
    String? vesselId,
  }) async {
    MockData.reserveItems.add(ReserveItem(
      id: 'r_rapid_${MockData.reserveItems.length + 1}',
      vin: vin ?? '',
      model: null,
      categoryId: '',
      employeeId: employeeId,
      employeeName: employeeName,
      timestamp: DateTime.now(),
      status: 'captured',
      vinConfirmed: vinConfirmed,
      captureMode: 'rapid',
    ));
  }

  @override
  Future<void> deleteReserveItem(String id) async {
    MockData.reserveItems.removeWhere((r) => r.id == id);
  }

  @override
  Future<void> batchUpdateStatus(List<String> ids, String status) async {
    for (int i = 0; i < MockData.reserveItems.length; i++) {
      final item = MockData.reserveItems[i];
      if (ids.contains(item.id)) {
        MockData.reserveItems[i] = ReserveItem(
          id: item.id,
          vin: item.vin,
          model: item.model,
          categoryId: item.categoryId,
          employeeId: item.employeeId,
          employeeName: item.employeeName,
          timestamp: item.timestamp,
          status: status,
          linkedVesselName: item.linkedVesselName,
          notes: item.notes,
          categoryName: item.categoryName,
          categoryColorIndex: item.categoryColorIndex,
          photoUrls: item.photoUrls,
          km: item.km,
          vinConfirmed: item.vinConfirmed,
          captureMode: item.captureMode,
        );
      }
    }
  }

  @override
  Future<void> batchDelete(List<String> ids) async {
    MockData.reserveItems.removeWhere((r) => ids.contains(r.id));
  }
}

// ──────────────────────────────────────────────────────────────────────────────
// Supabase implementation
// ──────────────────────────────────────────────────────────────────────────────

class SupabaseReserveRepository implements ReserveRepository {
  final SupabaseClient supabase;
  final String companyId;
  final AppLocalDatabase localDb;

  SupabaseReserveRepository({
    required this.supabase,
    required this.companyId,
    required this.localDb,
  });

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

    final vehiclesMap = row['vehicles'] as Map<String, dynamic>?;
    final vesselsMap = vehiclesMap?['vessels'] as Map<String, dynamic>?;
    final linkedVesselName = vesselsMap?['name'] as String?;

    final createdAtStr = row['created_at'] as String?;
    DateTime timestamp = DateTime.now();
    if (createdAtStr != null) {
      try {
        timestamp = DateTime.parse(createdAtStr).toLocal();
      } catch (_) {}
    }

    final categoriesMap = row['vehicle_categories'] as Map<String, dynamic>?;

    // Defensively parse photos — rapid items store a JSON array; structured items a JSON object.
    final photosField = row['photos'];
    List<String> photoUrls = [];
    if (photosField is List) {
      photoUrls = photosField
          .where((e) => e != null && e.toString().isNotEmpty)
          .map((e) => e.toString())
          .toList();
    } else if (photosField is Map) {
      photoUrls = photosField.values
          .where((e) => e != null && e.toString().isNotEmpty)
          .map((e) => e.toString())
          .toList();
    }

    return ReserveItem(
      id: row['id'] as String,
      vin: row['vin'] as String? ?? '',
      model: row['model'] as String?,
      categoryId: row['category_id'] as String? ?? '',
      employeeId: row['member_id'] as String? ?? '',
      employeeName: membersMap?['name'] as String? ?? '',
      timestamp: timestamp,
      status: row['state'] as String? ?? 'captured',
      linkedVesselName: linkedVesselName,
      notes: row['notes'] as String?,
      categoryName: categoriesMap?['name'] as String?,
      categoryColorIndex: categoriesMap?['color_index'] as int?,
      photoUrls: photoUrls,
      km: row['km'] as int?,
      vinConfirmed: row['vin_confirmed'] as bool? ?? true,
      captureMode: row['capture_mode'] as String? ?? 'structured',
    );
  }

  @override
  Future<List<ReserveItem>> getReserveItems({
    int? offset,
    int? limit,
    String? employeeId,
    bool? vinConfirmed,
  }) async {
    try {
      var query = supabase
          .from('reserve_inspections')
          .select('*, members(name), vehicle_categories(name, color_index)')
          .eq('company_id', companyId);

      if (employeeId != null && employeeId.isNotEmpty) {
        query = query.eq('member_id', employeeId);
      }
      if (vinConfirmed != null) {
        query = query.eq('vin_confirmed', vinConfirmed);
      }

      final ordered = query.order('created_at', ascending: false);
      final paged = (offset != null && limit != null)
          ? ordered.range(offset, offset + limit - 1)
          : ordered;

      final data = await paged;
      final List<dynamic> list = data as List<dynamic>;
      final List<ReserveItem> result = [];

      for (final row in list) {
        Map<String, dynamic>? vehicleJoin;
        final matchedToVin = row['matched_to_vin'] as String?;
        if (matchedToVin != null) {
          try {
            vehicleJoin = await supabase
                .from('vehicles')
                .select('*, vessels(name)')
                .eq('company_id', companyId)
                .eq('vin', matchedToVin)
                .maybeSingle() as Map<String, dynamic>?;
          } catch (_) {}
        }

        final rowMap = Map<String, dynamic>.from(row as Map);
        if (vehicleJoin != null) rowMap['vehicles'] = vehicleJoin;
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
  Stream<List<ReserveItem>> watchReserveItems({int limit = 100}) {
    return supabase
        .from('reserve_inspections')
        .stream(primaryKey: ['id'])
        .eq('company_id', companyId)
        .order('created_at', ascending: false)
        .limit(limit)
        .asyncMap((_) => getReserveItems(limit: limit));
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
      final Map<String, String> photoMap = {};
      for (final entry in photoData.entries) {
        try {
          final bytes = Uint8List.fromList(entry.value);
          final storagePath = '$companyId/reserve/${reserveId}_${entry.key}.jpg';
          await supabase.storage
              .from('inspection-photos')
              .uploadBinary(
                storagePath,
                bytes,
                fileOptions: const FileOptions(contentType: 'image/jpeg', upsert: true),
              );
          final publicUrl = supabase.storage
              .from('inspection-photos')
              .getPublicUrl(storagePath);
          photoMap[entry.key] = publicUrl;
        } catch (_) {
          final b64 = base64Encode(Uint8List.fromList(entry.value));
          photoMap[entry.key] = 'data:image/jpeg;base64,$b64';
        }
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
        'photos': photoMap,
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
  Future<void> addRapidCaptureItem({
    required String? vin,
    required bool vinConfirmed,
    required List<String> localPhotoPaths,
    required String employeeId,
    required String employeeName,
    String? vesselId,
  }) async {
    try {
      final reserveId = _generateUuid();

      final insertMap = <String, dynamic>{
        'id': reserveId,
        'company_id': companyId,
        'vin': (vin == null || vin.isEmpty) ? null : vin,
        'type': 'recente',
        'photos': <String>[],
        'state': 'captured',
        'member_id': employeeId,
        'vin_confirmed': vinConfirmed,
        'capture_mode': 'rapid',
      };
      if (vesselId != null) insertMap['vessel_id'] = vesselId;

      await supabase.from('reserve_inspections').insert(insertMap);

      for (int i = 0; i < localPhotoPaths.length; i++) {
        await localDb.into(localDb.pendingPhotoUploads).insert(
          PendingPhotoUploadsCompanion.insert(
            id: _generateUuid(),
            reserveEntryId: reserveId,
            localFilePath: localPhotoPaths[i],
            photoIndex: i,
            status: const Value('pending'),
            createdAt: Value(DateTime.now()),
          ),
        );
      }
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

  @override
  Future<void> batchUpdateStatus(List<String> ids, String status) async {
    if (ids.isEmpty) return;
    try {
      await supabase
          .from('reserve_inspections')
          .update({'state': status})
          .inFilter('id', ids)
          .eq('company_id', companyId);
    } on PostgrestException catch (e) {
      throw AppException('Erreur base de données: ${e.message}');
    } catch (e) {
      throw AppException('Erreur de connexion. Vérifiez votre réseau.');
    }
  }

  @override
  Future<void> batchDelete(List<String> ids) async {
    if (ids.isEmpty) return;
    try {
      await supabase
          .from('reserve_inspections')
          .delete()
          .inFilter('id', ids)
          .eq('company_id', companyId);
    } on PostgrestException catch (e) {
      throw AppException('Erreur base de données: ${e.message}');
    } catch (e) {
      throw AppException('Erreur de connexion. Vérifiez votre réseau.');
    }
  }
}
