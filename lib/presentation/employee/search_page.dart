import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/providers/navigation_providers.dart';
import '../../core/responsive/responsive_layout.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/ps_app_bar.dart';
import '../../core/widgets/ps_empty_state.dart';
import '../../core/widgets/ps_input.dart';
import '../../core/widgets/ps_progress.dart';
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
    if (_filters.vesselIds.isNotEmpty) {
      displayed = displayed.where((v) => _filters.vesselIds.contains(v.vesselId)).toList();
    }

    // Category filter
    if (_filters.categoryIds.isNotEmpty) {
      displayed = displayed.where((v) => _filters.categoryIds.contains(v.categoryId)).toList();
    }

    // Transitaire filter
    if (_filters.transitaires.isNotEmpty) {
      displayed = displayed.where((v) {
        return _filters.transitaires.any((t) {
          if (t == 'NON_ASSIGNE') {
            return v.transiteur == null || v.transiteur!.trim().isEmpty;
          } else {
            return v.transiteur != null && v.transiteur!.toLowerCase().contains(t.toLowerCase());
          }
        });
      }).toList();
    }

    // Status filter
    if (_filters.statuses.isNotEmpty) {
      displayed = displayed.where((v) {
        int idx = 0;
        if (v.status == VehicleStatus.enAttente) {
          idx = 1;
        } else if (v.status == VehicleStatus.trouve) {
          idx = 2;
        } else if (v.status == VehicleStatus.fait) {
          idx = 3;
        }
        return _filters.statuses.contains(idx);
      }).toList();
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
      if (key.startsWith('status_')) {
        final val = int.tryParse(key.substring(7));
        if (val != null) {
          _filters = _filters.copyWith(statuses: _filters.statuses.difference({val}));
        }
      } else if (key.startsWith('vessel_')) {
        final val = key.substring(7);
        _filters = _filters.copyWith(vesselIds: _filters.vesselIds.difference({val}));
      } else if (key.startsWith('category_')) {
        final val = key.substring(9);
        _filters = _filters.copyWith(categoryIds: _filters.categoryIds.difference({val}));
      } else if (key.startsWith('transitaire_')) {
        final val = key.substring(12);
        _filters = _filters.copyWith(transitaires: _filters.transitaires.difference({val}));
      }
    });
  }

  void _toggleStatusInline(int statusIndex) {
    setState(() {
      final newStatuses = Set<int>.from(_filters.statuses);
      if (newStatuses.contains(statusIndex)) {
        newStatuses.remove(statusIndex);
      } else {
        newStatuses.add(statusIndex);
      }
      _filters = _filters.copyWith(statuses: newStatuses);
    });
  }

  Widget _buildInlineFilterChip({
    required String label,
    required bool isActive,
    required VoidCallback onTap,
  }) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: isActive ? AppColors.primaryLight : Colors.white,
            border: Border.all(color: isActive ? AppColors.primary : AppColors.border),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Center(
            child: Text(
              label,
              style: AppTypography.body13.copyWith(
                color: isActive ? AppColors.primary : AppColors.textPrimary,
                fontWeight: isActive ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Handle navigation prefilter from home page
    final navState = ref.watch(employeeNavProvider);
    if (navState.searchFilterIndex != null || navState.vesselFilterId != null || navState.searchQuery != null) {
      Set<int> newStatuses = Set.from(_filters.statuses);
      if (navState.searchFilterIndex != null && navState.searchFilterIndex != 0) {
        newStatuses.add(navState.searchFilterIndex!);
      }
      Set<String> newVessels = Set.from(_filters.vesselIds);
      if (navState.vesselFilterId != null) {
        newVessels.add(navState.vesselFilterId!);
      }
      _filters = _filters.copyWith(
        statuses: newStatuses,
        vesselIds: newVessels,
      );
      if (navState.searchQuery != null) {
        _searchCtrl.text = navState.searchQuery!;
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
        loading: () => const Center(
          child: PSLoadingState(message: 'Chargement des véhicules...'),
        ),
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

          return ResponsiveContent(
            maxWidth: 1000,
            child: Column(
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

                    const SizedBox(height: 12),
                    // Inline status filter chips
                    SizedBox(
                      height: 36,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          _buildInlineFilterChip(
                            label: 'Tous',
                            isActive: _filters.statuses.isEmpty,
                            onTap: () => setState(() {
                              _filters = _filters.copyWith(statuses: const {});
                            }),
                          ),
                          const SizedBox(width: 8),
                          _buildInlineFilterChip(
                            label: 'En attente',
                            isActive: _filters.statuses.contains(1),
                            onTap: () => _toggleStatusInline(1),
                          ),
                          const SizedBox(width: 8),
                          _buildInlineFilterChip(
                            label: 'Trouvés',
                            isActive: _filters.statuses.contains(2),
                            onTap: () => _toggleStatusInline(2),
                          ),
                          const SizedBox(width: 8),
                          _buildInlineFilterChip(
                            label: 'Faits',
                            isActive: _filters.statuses.contains(3),
                            onTap: () => _toggleStatusInline(3),
                          ),
                        ],
                      ),
                    ),

                    // Active filter chips (vessels/categories/transitaires)
                    if (activeFilters.where((f) => !f.key.startsWith('status_')).isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: activeFilters
                              .where((f) => !f.key.startsWith('status_'))
                              .map((f) => Chip(
                                label: Text(f.label, style: AppTypography.body12),
                                backgroundColor: AppColors.primaryLight,
                                deleteIcon: const Icon(LucideIcons.x, size: 14),
                                onDeleted: () => _removeFilter(f.key),
                                side: BorderSide.none,
                                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                visualDensity: VisualDensity.compact,
                              ))
                              .toList(),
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
                child: RefreshIndicator(
                  onRefresh: () async {
                    ref.invalidate(vehiclesStreamProvider);
                    ref.invalidate(vesselsStreamProvider);
                    ref.invalidate(categoriesProvider);
                  },
                  child: displayed.isEmpty
                      ? ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          children: [
                            SizedBox(
                              height: MediaQuery.of(context).size.height * 0.5,
                              child: const PSEmptyState(
                                icon: LucideIcons.search,
                                title: 'Aucun véhicule',
                                subtitle: 'Modifiez vos filtres ou importez des VINs depuis le tableau de bord patron.',
                              ),
                            ),
                          ],
                        )
                      : ListView.builder(
                          physics: const AlwaysScrollableScrollPhysics(),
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
              ),
            ],
          ),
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
