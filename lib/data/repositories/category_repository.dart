import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models.dart';
import '../mock_data.dart';
import '../../core/services/session_service.dart';
import 'repository_helpers.dart';

final categoryRepositoryProvider = Provider<CategoryRepository?>((ref) {
  final companyId = companyIdFromSession(ref.watch(sessionProvider));
  if (companyId == null) return null;
  return SupabaseCategoryRepository(
    supabase: supabaseClient,
    companyId: companyId,
  );
});

final categoriesProvider = FutureProvider<List<VehicleCategory>>((ref) async {
  final repo = ref.watch(categoryRepositoryProvider);
  if (repo == null) return [];
  return repo.getCategories();
});

abstract class CategoryRepository {
  Future<List<VehicleCategory>> getCategories();
  Future<void> addCategory(String name, int colorIndex, List<String> keywords);
  Future<void> updateCategory(String id, String name, int colorIndex);
  Future<void> deleteCategory(String id);
}

class MockCategoryRepository implements CategoryRepository {
  @override
  Future<List<VehicleCategory>> getCategories() async {
    return MockData.categories;
  }

  @override
  Future<void> addCategory(String name, int colorIndex, List<String> keywords) async {
    MockData.categories.add(VehicleCategory(
      id: 'c${MockData.categories.length + 1}',
      name: name,
      colorIndex: colorIndex,
      keywords: keywords,
      vehicleCount: 0,
      memberCount: 0,
    ));
  }

  @override
  Future<void> updateCategory(String id, String name, int colorIndex) async {}

  @override
  Future<void> deleteCategory(String id) async {
    MockData.categories.removeWhere((c) => c.id == id);
  }
}

class SupabaseCategoryRepository implements CategoryRepository {
  final SupabaseClient supabase;
  final String companyId;

  SupabaseCategoryRepository({required this.supabase, required this.companyId});

  @override
  Future<List<VehicleCategory>> getCategories() async {
    try {
      final data = await supabase
          .from('vehicle_categories')
          .select('*, member_categories(count)')
          .eq('company_id', companyId)
          .order('name');
      
      // Let's also fetch counts of vehicles using this category
      final List<dynamic> list = data as List<dynamic>;
      final List<VehicleCategory> result = [];
      for (var row in list) {
        final catId = row['id'] as String;
        final countRes = await supabase
            .from('vehicles')
            .select('vin')
            .eq('category_id', catId)
            .count(CountOption.exact);
        final vehicleCount = countRes.count;
        
        final memberCountRes = await supabase
            .from('member_categories')
            .select('member_id')
            .eq('category_id', catId)
            .count(CountOption.exact);
        final memberCount = memberCountRes.count;

        result.add(VehicleCategory(
          id: catId,
          name: row['name'] as String,
          colorIndex: row['color_index'] as int,
          keywords: List<String>.from(row['keywords'] ?? []),
          vehicleCount: vehicleCount,
          memberCount: memberCount,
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
  Future<void> addCategory(String name, int colorIndex, List<String> keywords) async {
    try {
      await supabase.from('vehicle_categories').insert({
        'company_id': companyId,
        'name': name,
        'color_index': colorIndex,
        'keywords': keywords,
      });
    } on PostgrestException catch (e) {
      throw AppException('Erreur base de données: ${e.message}');
    } catch (e) {
      throw AppException('Erreur de connexion. Vérifiez votre réseau.');
    }
  }

  @override
  Future<void> updateCategory(String id, String name, int colorIndex) async {
    try {
      await supabase.from('vehicle_categories').update({
        'name': name,
        'color_index': colorIndex,
      }).eq('id', id).eq('company_id', companyId);
    } on PostgrestException catch (e) {
      throw AppException('Erreur base de données: ${e.message}');
    } catch (e) {
      throw AppException('Erreur de connexion. Vérifiez votre réseau.');
    }
  }

  @override
  Future<void> deleteCategory(String id) async {
    try {
      await supabase.from('vehicle_categories').delete().eq('id', id);
    } on PostgrestException catch (e) {
      throw AppException('Erreur base de données: ${e.message}');
    } catch (e) {
      throw AppException('Erreur de connexion. Vérifiez votre réseau.');
    }
  }
}
