import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/providers/navigation_providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/ps_app_bar.dart';
import '../../core/widgets/ps_empty_state.dart';
import '../../core/widgets/ps_input.dart';
import '../../core/widgets/vehicle_list_row.dart';
import '../../core/widgets/vehicle_filter_sheet.dart';
import '../../core/services/session_service.dart';
import '../../data/models.dart';
import '../../data/repositories/vehicle_repository.dart';
import '../../data/repositories/vessel_repository.dart';
import '../../data/repositories/member_repository.dart';
import '../../data/repositories/category_repository.dart';
import 'pending_vehicle_action_sheet.dart';

class SearchPage extends ConsumerStatefulWidget {
  const SearchPage({super.key});

  @override
  ConsumerState<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends ConsumerState<SearchPage> {
  final _searchCtrl = TextEditingController();
  VehicleFilters _filters = const VehicleFilters();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<Vehicle> _applyFilters({
    required List<Vehicle> allVehicles,
    required List<String> categoryIds,
  }) {
    var displayed = allVehicles;

    // Vessel filter
    if (_filters.vesselId != null) {
      displayed = displayed.where((v) => v.vesselId == _filters.vesselId).toList();
    }

    // Category filter
    if (_filters.categoryId != null) {
      displayed = displayed.where((v) => v.categoryId == _filters.categoryId).toList();
    }

    // Transitaire filter
    if (_filters.transitaire != null) {
      if (_filters.transitaire == 'NON_ASSIGNE') {
        displayed = displayed.where((v) => v.transiteur == null || v.transiteur!.trim().isEmpty).toList();
      } else {
        displayed = displayed.where((v) =>
            v.transiteur != null &&
            v.transiteur!.toLowerCase().contains(_filters.transitaire!.toLowerCase())).toList();
      }
    }

    // Status filter
    if (_filters.statusIndex == 1) {
      displayed = displayed.where((v) => v.status == VehicleStatus.enAttente).toList();
    } else if (_filters.statusIndex == 2) {
      displayed = displayed.where((v) => v.status == VehicleStatus.trouve).toList();
    } else if (_filters.statusIndex == 3) {
      displayed = displayed.where((v) => v.status == VehicleStatus.fait).toList();
    }

    // Text search
    final query = _searchCtrl.text.toLowerCase();
    if (query.isNotEmpty) {
      displayed = displayed.where((v) =>
        v.vin.toLowerCase().contains(query) ||
        v.model.toLowerCase().contains(query) ||
        (v.transiteur?.toLowerCase().contains(query) ?? false)
      ).toList();
    }

    return displayed;
  }

  void _openFilterSheet(List<Vessel> vessels, List<VehicleCategory> categories, List<Vehicle> allVehicles) async {
    // Build transitaire options (filter out null/empty)
    final transitaires = allVehicles
        .map((v) => v.transiteur)
        .where((t) => t != null && t.trim().isNotEmpty)
        .cast<String>()
        .toSet()
        .toList()
      ..sort();

    final hasUnassigned = allVehicles.any((v) => v.transiteur == null || v.transiteur!.trim().isEmpty);

    final vesselOptions = vessels.map((v) => VesselOption(v.id, v.name)).toList();
    final categoryOptions = categories.map((c) => CategoryOption(c.id, c.name)).toList();

    final result = await VehicleFilterSheet.show(
      context,
      current: _filters,
      vessels: vesselOptions,
      categories: categoryOptions,
      transitaires: transitaires,
      hasUnassignedTransitaire: hasUnassigned,
    );

    if (result != null) {
      setState(() => _filters = result);
    }
  }

  void _removeFilter(String key) {
    setState(() {
      switch (key) {
        case 'status':
          _filters = _filters.copyWith(statusIndex: 0);
          break;
        case 'vessel':
          _filters = _filters.copyWith(vesselId: () => null);
          break;
        case 'category':
          _filters = _filters.copyWith(categoryId: () => null);
          break;
        case 'transitaire':
          _filters = _filters.copyWith(transitaire: () => null);
          break;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    // Handle navigation prefilter from home page
    final navState = ref.watch(employeeNavProvider);
    if (navState.searchFilterIndex != null || navState.vesselFilterId != null) {
      if (navState.searchFilterIndex != null) {
        _filters = _filters.copyWith(statusIndex: navState.searchFilterIndex);
      }
      if (navState.vesselFilterId != null) {
        _filters = _filters.copyWith(vesselId: () => navState.vesselFilterId);
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        ref.read(employeeNavProvider.notifier).clearSearchFilter();
      });
    }

    final session = ref.watch(sessionProvider);
    final vehiclesAsync = ref.watch(vehiclesStreamProvider);
    final vesselsAsync = ref.watch(vesselsStreamProvider);
    final membersAsync = ref.watch(membersStreamProvider);
    final categoriesAsync = ref.watch(categoriesProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: const PSAppBar(title: 'Rechercher'),
      body: vehiclesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => PSEmptyState(
          icon: LucideIcons.wifiOff,
          title: 'Erreur de chargement',
          subtitle: err.toString(),
          actionLabel: 'Réessayer',
          onAction: () => ref.invalidate(vehiclesStreamProvider),
        ),
        data: (allVehicles) {
          final members = membersAsync.valueOrNull ?? [];
          final categories = categoriesAsync.valueOrNull ?? [];
          final vessels = vesselsAsync.valueOrNull ?? [];

          final currentMember = _findMember(members, session?.memberId);
          final categoryIds = currentMember?.categoryIds ?? [];

          final displayed = _applyFilters(allVehicles: allVehicles, categoryIds: categoryIds);

          // Build vessel/category name maps for active filter labels
          final vesselNames = {for (final v in vessels) v.id: v.name};
          final categoryNames = {for (final c in categories) c.id: c.name};
          final activeFilters = _filters.activeFilterLabels(
            vesselNames: vesselNames,
            categoryNames: categoryNames,
          );

          // Group by vessel
          final groupedByVessel = <String, List<Vehicle>>{};
          for (var v in displayed) {
            groupedByVessel.putIfAbsent(v.vesselId, () => []).add(v);
          }

          final found = displayed.where((v) => v.status == VehicleStatus.trouve).length;
          final pending = displayed.length - found;

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(AppSpacing.base),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Search bar + Filter button
                    Row(
                      children: [
                        Expanded(
                          child: PSSearchBar(
                            controller: _searchCtrl,
                            hint: 'Rechercher un VIN ou Modèle',
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                        const SizedBox(width: 8),
                        _FilterButton(
                          activeCount: _filters.activeCount,
                          onTap: () => _openFilterSheet(vessels, categories, allVehicles),
                        ),
                      ],
                    ),

                    // Active filter chips
                    if (activeFilters.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: activeFilters.map((f) => Chip(
                            label: Text(f.label, style: AppTypography.body12),
                            backgroundColor: AppColors.primaryLight,
                            deleteIcon: const Icon(LucideIcons.x, size: 14),
                            onDeleted: () => _removeFilter(f.key),
                            side: BorderSide.none,
                            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            visualDensity: VisualDensity.compact,
                          )).toList(),
                        ),
                      ),

                    const SizedBox(height: AppSpacing.base),
                    Text(
                      '${displayed.length} véhicules · $found trouvés · $pending en attente',
                      style: AppTypography.body13.copyWith(color: AppColors.textSecondary),
                    ),
                  ],
                ),
              ),
              const Divider(),
              Expanded(
                child: displayed.isEmpty
                    ? PSEmptyState(
                        icon: LucideIcons.search,
                        title: 'Aucun véhicule',
                        subtitle: 'Modifiez vos filtres ou importez des VINs depuis le tableau de bord patron.',
                      )
                    : ListView.builder(
                        itemCount: groupedByVessel.length,
                        itemBuilder: (context, index) {
                          final vesselId = groupedByVessel.keys.elementAt(index);
                          final vehicles = groupedByVessel[vesselId]!;
                          final vessel = _findVessel(vessels, vesselId);
                          final vesselName = vessel?.name ?? 'Navire';
                          final vFound = vehicles.where((v) => v.status == VehicleStatus.trouve).length;

                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Padding(
                                padding: const EdgeInsets.fromLTRB(AppSpacing.base, AppSpacing.lg, AppSpacing.base, AppSpacing.sm),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(vesselName.toUpperCase(), style: AppTypography.sectionHeader.copyWith(color: AppColors.textSecondary)),
                                    Text('$vFound/${vehicles.length}', style: AppTypography.sectionHeader.copyWith(color: AppColors.textSecondary)),
                                  ],
                                ),
                              ),
                                ...vehicles.map((v) {
                                final statusStr = v.status == VehicleStatus.fait
                                    ? 'done'
                                    : v.status == VehicleStatus.trouve
                                        ? 'found'
                                        : 'pending';
                                return VehicleListRow(
                                  vin: v.vin,
                                  model: v.model,
                                  status: statusStr,
                                  urgent: v.urgent,
                                  memberName: v.foundByName,
                                  transitaireName: v.transiteur,
                                  query: _searchCtrl.text,
                                  onTap: () {
                                    PendingVehicleActionSheet.show(context, vehicle: v);
                                  },
                                );
                              }),
                            ],
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  Member? _findMember(List<Member> members, String? id) {
    if (id == null) return null;
    for (final m in members) {
      if (m.id == id) return m;
    }
    return null;
  }

  Vessel? _findVessel(List<Vessel> vessels, String? id) {
    if (id == null) return null;
    for (final v in vessels) {
      if (v.id == id) return v;
    }
    return null;
  }
}

/// Compact filter button with active-count badge
class _FilterButton extends StatelessWidget {
  final int activeCount;
  final VoidCallback onTap;
  const _FilterButton({required this.activeCount, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: activeCount > 0 ? AppColors.primaryLight : Colors.white,
          border: Border.all(color: activeCount > 0 ? AppColors.primary : AppColors.border),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            Icon(LucideIcons.slidersHorizontal, size: 18,
                color: activeCount > 0 ? AppColors.primary : AppColors.textSecondary),
            if (activeCount > 0) ...[
              const SizedBox(width: 6),
              Text('$activeCount', style: AppTypography.body12.copyWith(
                  color: AppColors.primary, fontWeight: FontWeight.w700)),
            ],
          ],
        ),
      ),
    );
  }
}
