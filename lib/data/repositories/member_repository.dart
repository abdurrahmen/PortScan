import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models.dart';
import '../mock_data.dart';
import '../../core/services/session_service.dart';
import 'inspection_repository.dart';

import 'repository_helpers.dart';

final memberRepositoryProvider = Provider<MemberRepository?>((ref) {
  final companyId = companyIdFromSession(ref.watch(sessionProvider));
  if (companyId == null) return null;
  return SupabaseMemberRepository(
    supabase: supabaseClient,
    companyId: companyId,
  );
});

// StreamProvider: auto-refreshes whenever the members table changes.
// Used by the team tab so new members appear without manual invalidation.
final membersStreamProvider = StreamProvider<List<Member>>((ref) {
  final companyId = companyIdFromSession(ref.watch(sessionProvider));
  if (companyId == null) return Stream.value([]);
  return supabaseClient
      .from('members')
      .stream(primaryKey: ['id'])
      .eq('company_id', companyId)
      .order('name')
      .asyncMap((rows) async {
        final List<Member> result = [];
        for (var row in rows) {
          if (row['active'] != true) continue;
          final memberId = row['id'] as String;
          final List<dynamic> catList = (row['member_categories'] as List<dynamic>?) ?? [];
          // member_categories is not returned by stream — fetch separately
          List<String> categoryIds = [];
          try {
            final catData = await supabaseClient
                .from('member_categories')
                .select('category_id')
                .eq('member_id', memberId);
            categoryIds = (catData as List).map((c) => c['category_id'] as String).toList();
          } catch (_) {}

          result.add(Member(
            id: memberId,
            name: row['name'] as String,
            role: row['role'] == 'boss' ? UserRole.boss : UserRole.employee,
            avatarColorIndex: row['avatar_color_index'] as int? ?? 0,
            categoryIds: categoryIds,
            todayCount: 0,
            weekCount: 0,
            monthCount: 0,
          ));
        }
        return result;
      });
});

// FutureProvider: used where inspection counts per member are needed (dashboard team widget).
final membersProvider = FutureProvider<List<Member>>((ref) async {
  try {
    ref.watch(inspectionsStreamProvider);
  } catch (_) {}
  final repo = ref.watch(memberRepositoryProvider);
  if (repo == null) return [];
  return repo.getMembers();
});

abstract class MemberRepository {
  Future<List<Member>> getMembers();
  Future<void> addMember({
    required String name,
    required UserRole role,
    required String pin,
    required int avatarColorIndex,
    required List<String> categoryIds,
  });
  Future<bool> verifyPin(String memberId, String pin);
  Future<void> setPin(String memberId, String pin);
  Future<void> updateMemberCategories(String memberId, List<String> categoryIds);
  Future<void> setMemberActive(String memberId, bool active);
}

class MockMemberRepository implements MemberRepository {
  @override
  Future<List<Member>> getMembers() async {
    return MockData.members;
  }

  @override
  Future<void> addMember({
    required String name,
    required UserRole role,
    required String pin,
    required int avatarColorIndex,
    required List<String> categoryIds,
  }) async {
    MockData.members.add(Member(
      id: 'm${MockData.members.length + 1}',
      name: name,
      role: role,
      avatarColorIndex: avatarColorIndex,
      categoryIds: categoryIds,
      todayCount: 0,
      weekCount: 0,
      monthCount: 0,
    ));
  }

  @override
  Future<bool> verifyPin(String memberId, String pin) async {
    return pin == '1234';
  }

  @override
  Future<void> setPin(String memberId, String pin) async {}

  @override
  Future<void> setMemberActive(String memberId, bool active) async {}

  @override
  Future<void> updateMemberCategories(String memberId, List<String> categoryIds) async {
    final idx = MockData.members.indexWhere((m) => m.id == memberId);
    if (idx != -1) {
      final old = MockData.members[idx];
      MockData.members[idx] = Member(
        id: old.id,
        name: old.name,
        role: old.role,
        avatarColorIndex: old.avatarColorIndex,
        categoryIds: categoryIds,
        todayCount: old.todayCount,
        weekCount: old.weekCount,
        monthCount: old.monthCount,
      );
    }
  }
}

class SupabaseMemberRepository implements MemberRepository {
  final SupabaseClient supabase;
  final String companyId;

  SupabaseMemberRepository({required this.supabase, required this.companyId});

  @override
  Future<List<Member>> getMembers() async {
    try {
      final data = await supabase
          .from('members')
          .select('*, member_categories(category_id)')
          .eq('company_id', companyId)
          .eq('active', true)
          .order('name');

      final List<dynamic> list = data as List<dynamic>;
      final List<Member> result = [];

      for (var row in list) {
        final memberId = row['id'] as String;
        
        // Fetch Today, Week, Month counts of inspections of this member
        // In Supabase SQL we can do count filters on inspections
        final todayStart = DateTime.now().subtract(const Duration(hours: 24)).toUtc().toIso8601String();
        final weekStart = DateTime.now().subtract(const Duration(days: 7)).toUtc().toIso8601String();
        final monthStart = DateTime.now().subtract(const Duration(days: 30)).toUtc().toIso8601String();

        final todayRes = await supabase
            .from('inspections')
            .select('id')
            .eq('member_id', memberId)
            .gte('created_at', todayStart)
            .count(CountOption.exact);
        final todayCount = todayRes.count;

        final weekRes = await supabase
            .from('inspections')
            .select('id')
            .eq('member_id', memberId)
            .gte('created_at', weekStart)
            .count(CountOption.exact);
        final weekCount = weekRes.count;

        final monthRes = await supabase
            .from('inspections')
            .select('id')
            .eq('member_id', memberId)
            .gte('created_at', monthStart)
            .count(CountOption.exact);
        final monthCount = monthRes.count;

        // Parse category IDs
        final List<dynamic> catList = row['member_categories'] ?? [];
        final categoryIds = catList.map((c) => c['category_id'] as String).toList();

        result.add(Member(
          id: memberId,
          name: row['name'] as String,
          role: row['role'] == 'boss' ? UserRole.boss : UserRole.employee,
          avatarColorIndex: row['avatar_color_index'] as int? ?? 0,
          categoryIds: categoryIds,
          todayCount: todayCount,
          weekCount: weekCount,
          monthCount: monthCount,
        ));
      }

      return result;
    } on PostgrestException catch (e) {
      throw AppException('Erreur base de données: ${e.message}');
    } catch (e) {
      throw AppException('Erreur de connexion. Vérifiez votre réseau.');
    }
  }

  @override
  Future<void> addMember({
    required String name,
    required UserRole role,
    required String pin,
    required int avatarColorIndex,
    required List<String> categoryIds,
  }) async {
    try {
      // Call create_member RPC
      final response = await supabase.rpc('create_member', params: {
        'p_company_id': companyId,
        'p_name': name,
        'p_role': role == UserRole.boss ? 'boss' : 'employee',
        'p_pin': pin,
        'p_avatar_idx': avatarColorIndex,
      });

      // Handle both single object and list response (depends on RPC return type)
      final Map<String, dynamic> memberRow;
      if (response is List && response.isNotEmpty) {
        memberRow = response.first as Map<String, dynamic>;
      } else if (response is Map<String, dynamic>) {
        memberRow = response;
      } else {
        throw AppException('Réponse inattendue lors de la création du membre.');
      }

      final newMemberId = memberRow['id'] as String;

      // Link categories in member_categories
      await updateMemberCategories(newMemberId, categoryIds);
    } on PostgrestException catch (e) {
      throw AppException('Erreur base de données: ${e.message}');
    } catch (e) {
      throw AppException('Erreur de connexion. Vérifiez votre réseau.');
    }
  }

  @override
  Future<bool> verifyPin(String memberId, String pin) async {
    try {
      final response = await supabase.rpc('verify_member_pin', params: {
        'p_member_id': memberId,
        'p_pin': pin,
      });
      return response as bool? ?? false;
    } on PostgrestException catch (e) {
      throw AppException('Erreur base de données: ${e.message}');
    } catch (e) {
      throw AppException('Erreur de connexion. Vérifiez votre réseau.');
    }
  }

  @override
  Future<void> setPin(String memberId, String pin) async {
    try {
      await supabase.rpc('set_member_pin', params: {
        'p_member_id': memberId,
        'p_pin': pin,
      });
    } on PostgrestException catch (e) {
      throw AppException('Erreur base de données: ${e.message}');
    } catch (e) {
      throw AppException('Erreur de connexion. Vérifiez votre réseau.');
    }
  }

  @override
  Future<void> setMemberActive(String memberId, bool active) async {
    try {
      await supabase.from('members').update({'active': active}).eq('id', memberId);
    } on PostgrestException catch (e) {
      throw AppException('Erreur base de données: ${e.message}');
    } catch (e) {
      throw AppException('Erreur de connexion. Vérifiez votre réseau.');
    }
  }

  @override
  Future<void> updateMemberCategories(String memberId, List<String> categoryIds) async {
    try {
      // Delete old associations
      await supabase.from('member_categories').delete().eq('member_id', memberId);

      if (categoryIds.isNotEmpty) {
        // Insert new ones
        final inserts = categoryIds.map((catId) => {
          'member_id': memberId,
          'category_id': catId,
        }).toList();
        await supabase.from('member_categories').insert(inserts);
      }
    } on PostgrestException catch (e) {
      throw AppException('Erreur base de données: ${e.message}');
    } catch (e) {
      throw AppException('Erreur de connexion. Vérifiez votre réseau.');
    }
  }
}
