import 'dart:convert';
import 'dart:typed_data';
import 'dart:math';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models.dart';
import '../mock_data.dart';
import '../../core/services/session_service.dart';
import '../../core/services/push_notification_service.dart';
import 'repository_helpers.dart';

final inspectionRepositoryProvider = Provider<InspectionRepository?>((ref) {
  final companyId = companyIdFromSession(ref.watch(sessionProvider));
  if (companyId == null) return null;
  return SupabaseInspectionRepository(
    supabase: supabaseClient,
    companyId: companyId,
  );
});

final inspectionsStreamProvider = StreamProvider<List<Inspection>>((ref) {
  final repo = ref.watch(inspectionRepositoryProvider);
  if (repo == null) return Stream.value([]);
  return repo.watchInspections();
});

abstract class InspectionRepository {
  Future<List<Inspection>> getInspections({int limit = 100, int? offset, String? memberId});
  Stream<List<Inspection>> watchInspections({int limit = 100});
  Future<void> deleteInspection(String id);
  Future<void> addInspection({
    required String? vin,
    required String? vesselId,
    required VehicleType type,
    required String? model,
    required int? km,
    required String? notes,
    required Map<String, List<int>> photoData,
    required String memberId,
  });
}

class MockInspectionRepository implements InspectionRepository {
  @override
  Future<List<Inspection>> getInspections({int limit = 100, int? offset, String? memberId}) async {
    Iterable<Inspection> list = MockData.inspections;
    if (memberId != null && memberId.isNotEmpty) {
      list = list.where((i) => i.memberId == memberId);
    }
    if (offset != null) {
      list = list.skip(offset);
    }
    return list.take(limit).toList();
  }

  @override
  Stream<List<Inspection>> watchInspections({int limit = 100}) {
    return Stream.value(MockData.inspections.take(limit).toList());
  }

  @override
  Future<void> deleteInspection(String id) async {
    MockData.inspections.removeWhere((i) => i.id == id);
  }

  @override
  Future<void> addInspection({
    required String? vin,
    required String? vesselId,
    required VehicleType type,
    required String? model,
    required int? km,
    required String? notes,
    required Map<String, List<int>> photoData,
    required String memberId,
  }) async {
    final urls = photoData.keys.map((k) => 'https://via.placeholder.com/150').toList();
    MockData.inspections.add(Inspection(
      id: 'i${MockData.inspections.length + 1}',
      vin: vin,
      model: model,
      type: type,
      vesselName: 'MSC Fantasia',
      memberName: 'Yacine Adli',
      memberId: memberId,
      timestamp: 'Aujourd\'hui, 15:45',
      notes: notes,
      photoUrls: urls,
      km: km,
      createdAt: DateTime.now(),
    ));
  }
}

class SupabaseInspectionRepository implements InspectionRepository {
  final SupabaseClient supabase;
  final String companyId;

  SupabaseInspectionRepository({required this.supabase, required this.companyId});

  String _generateUuid() {
    final random = Random();
    final buffer = StringBuffer();
    for (var i = 0; i < 16; i++) {
      buffer.write(random.nextInt(256).toRadixString(16).padLeft(2, '0'));
    }
    final s = buffer.toString();
    // format as 8-4-4-4-12
    return '${s.substring(0, 8)}-${s.substring(8, 12)}-${s.substring(12, 16)}-${s.substring(16, 20)}-${s.substring(20, 32)}';
  }

  Inspection _mapRow(Map<String, dynamic> row) {
    final typeStr = row['type'] as String? ?? 'recente';
    final type = typeStr == 'ancienne' ? VehicleType.ancienne : VehicleType.recente;

    final membersMap = row['members'] as Map<String, dynamic>?;
    final vesselsMap = row['vessels'] as Map<String, dynamic>?;
    
    // Parse photo URLs from jsonb
    final Map<String, dynamic> photosMap = row['photos'] as Map<String, dynamic>? ?? {};
    final photoUrls = photosMap.values.map((v) => v.toString()).toList();

    String formattedTime = 'Inconnu';
    final createdAtStr = row['created_at'] as String?;
    DateTime? createdAt;
    if (createdAtStr != null) {
      try {
        final date = DateTime.parse(createdAtStr).toLocal();
        createdAt = date;
        formattedTime = '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')} ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
      } catch (_) {}
    }

    return Inspection(
      id: row['id'] as String,
      vin: row['vin'] as String?,
      model: row['model'] as String?,
      type: type,
      vesselName: vesselsMap?['name'] as String? ?? 'Inconnu',
      memberName: membersMap?['name'] as String? ?? 'Inconnu',
      memberId: row['member_id'] as String? ?? '',
      timestamp: formattedTime,
      notes: row['notes'] as String?,
      photoUrls: photoUrls,
      km: row['km'] as int?,
      createdAt: createdAt,
    );
  }

  @override
  Future<List<Inspection>> getInspections({int limit = 100, int? offset, String? memberId}) async {
    try {
      var query = supabase
          .from('inspections')
          .select('*, members(name), vessels(name)')
          .eq('company_id', companyId);

      if (memberId != null && memberId.isNotEmpty) {
        query = query.eq('member_id', memberId);
      }

      final ordered = query.order('created_at', ascending: false);
      final paged = offset != null
          ? ordered.range(offset, offset + limit - 1)
          : ordered.limit(limit);

      final data = await paged;
      final List<dynamic> list = data as List<dynamic>;
      return list.map((row) => _mapRow(row as Map<String, dynamic>)).toList();
    } on PostgrestException catch (e) {
      throw AppException('Erreur base de données: ${e.message}');
    } catch (e) {
      throw AppException('Erreur de connexion. Vérifiez votre réseau.');
    }
  }

  @override
  Stream<List<Inspection>> watchInspections({int limit = 100}) {
    // Stream audits inspections with limit and builds joining data
    return supabase
        .from('inspections')
        .stream(primaryKey: ['id'])
        .eq('company_id', companyId)
        .order('created_at', ascending: false)
        .limit(limit)
        .asyncMap((rows) async {
          return await getInspections(limit: limit);
        });
  }

  @override
  Future<void> deleteInspection(String id) async {
    try {
      await supabase.from('inspections').delete().eq('id', id).eq('company_id', companyId);
    } on PostgrestException catch (e) {
      throw AppException('Erreur base de données: ${e.message}');
    } catch (e) {
      throw AppException('Erreur de connexion. Vérifiez votre réseau.');
    }
  }

  @override
  Future<void> addInspection({
    required String? vin,
    required String? vesselId,
    required VehicleType type,
    required String? model,
    required int? km,
    required String? notes,
    required Map<String, List<int>> photoData,
    required String memberId,
  }) async {
    try {
      final inspectionId = _generateUuid();

      // Store photos in Supabase Storage instead of base64 in JSONB.
      final Map<String, String> photoMap = {};
      for (var entry in photoData.entries) {
        try {
          final bytes = Uint8List.fromList(entry.value);
          final storagePath = '$companyId/inspections/${inspectionId}_${entry.key}.jpg';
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

      await supabase.from('inspections').insert({
        'id': inspectionId,
        'company_id': companyId,
        'vin': vin,
        'vessel_id': vesselId,
        'type': type == VehicleType.ancienne ? 'ancienne' : 'recente',
        'model': model,
        'km': km,
        'notes': notes,
        'photos': photoMap,
        'member_id': memberId,
      });

      if (vesselId != null) {
        await PushNotificationService.checkAndNotifyVesselCompletion(
          supabase,
          companyId,
          vesselId,
        );
      }

      // Fetch actor member name
      String memberName = 'Un employé';
      try {
        final memberRow = await supabase
            .from('members')
            .select('name')
            .eq('id', memberId)
            .maybeSingle();
        if (memberRow != null) {
          memberName = memberRow['name'] as String;
        }
      } catch (_) {}

      // Fetch vessel name if vesselId is not null
      String? vesselName;
      if (vesselId != null) {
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
      }

      final vesselSuffix = vesselName != null ? ' sur le navire $vesselName' : '';

      if (type == VehicleType.recente && vin != null) {
        final shortVin = vin.length > 6 ? vin.substring(vin.length - 6) : vin;
        final modelStr = model?.isNotEmpty == true ? model : 'Véhicule';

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
      } else if (type == VehicleType.ancienne) {
        await PushNotificationService.sendNotificationToAllMembers(
          supabase: supabase,
          companyId: companyId,
          title: 'Véhicule ancien inspecté',
          body: '$memberName a inspecté un véhicule ancien$vesselSuffix.',
          data: {
            'type': 'ancienne_inspection',
            'inspection_id': inspectionId,
            if (vesselId != null) 'vessel_id': vesselId,
          },
          excludeMemberId: memberId,
        );
      }
    } on PostgrestException catch (e) {
      throw AppException('Erreur base de données: ${e.message}');
    } catch (e) {
      throw AppException('Erreur de connexion. Vérifiez votre réseau: $e');
    }
  }
}
