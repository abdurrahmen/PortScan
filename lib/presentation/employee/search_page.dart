import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/providers/navigation_providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/ps_app_bar.dart';
import '../../core/widgets/ps_chip.dart';
import '../../core/widgets/ps_empty_state.dart';
import '../../core/widgets/ps_input.dart';
import '../../core/widgets/ps_vin_chip.dart';
import '../../core/widgets/vehicle_detail_sheet.dart';
import '../../core/widgets/highlighted_text.dart';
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
  int _activeFilter = 1; // default: Tous — shows all vehicles immediately
  final _searchCtrl = TextEditingController();
  String? _vesselFilterId;
  String? _transiteurFilter; // null = no filter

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

    if (_vesselFilterId != null) {
      displayed = displayed.where((v) => v.vesselId == _vesselFilterId).toList();
    }

    // Transiteur filter
    if (_transiteurFilter != null && _transiteurFilter!.isNotEmpty) {
      displayed = displayed
          .where((v) =>
              v.transiteur != null &&
              v.transiteur!.toLowerCase().contains(
                  _transiteurFilter!.toLowerCase()))
          .toList();
    }

    if (_activeFilter == 0) {
      if (categoryIds.isNotEmpty) {
        displayed = displayed.where((v) => v.categoryId != null && categoryIds.contains(v.categoryId)).toList();
      }
    } else if (_activeFilter == 2) {
      displayed = displayed.where((v) => v.status == VehicleStatus.enAttente).toList();
    } else if (_activeFilter == 3) {
      displayed = displayed.where((v) => v.status == VehicleStatus.trouve).toList();
    }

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

  int _categoryColorIndex(String? categoryId, List<VehicleCategory> categories) {
    if (categoryId == null) return 0;
    final cat = categories.where((c) => c.id == categoryId).isEmpty
        ? null
        : categories.firstWhere((c) => c.id == categoryId);
    return cat?.colorIndex ?? 0;
  }

  @override
  Widget build(BuildContext context) {
    final navState = ref.watch(employeeNavProvider);
    if (navState.searchFilterIndex != null || navState.vesselFilterId != null) {
      if (navState.searchFilterIndex != null) {
        _activeFilter = navState.searchFilterIndex!;
      }
      if (navState.vesselFilterId != null) {
        _vesselFilterId = navState.vesselFilterId;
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

          // Collect distinct transiteurs from all vehicles for the dropdown
          final transiteurs = allVehicles
              .map((v) => v.transiteur)
              .where((t) => t != null && t.isNotEmpty)
              .cast<String>()
              .toSet()
              .toList()
            ..sort();

          final displayed = _applyFilters(allVehicles: allVehicles, categoryIds: categoryIds);

          String? vesselFilterName;
          if (_vesselFilterId != null) {
            vesselFilterName = _findVessel(vessels, _vesselFilterId)?.name ?? _vesselFilterId;
          }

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
                    PSSearchBar(
                      controller: _searchCtrl,
                      hint: 'Rechercher un VIN ou Modèle',
                      onChanged: (_) => setState(() {}),
                    ),
                    const SizedBox(height: AppSpacing.base),
                    if (vesselFilterName != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.base),
                        child: Row(
                          children: [
                            Icon(LucideIcons.ship, size: 14, color: AppColors.primary),
                            const SizedBox(width: 6),
                            Text('Navire : ', style: AppTypography.body13.copyWith(color: AppColors.textSecondary)),
                            Text(vesselFilterName, style: AppTypography.label.copyWith(color: AppColors.primary)),
                            const SizedBox(width: 8),
                            GestureDetector(
                              onTap: () => setState(() => _vesselFilterId = null),
                              child: Container(
                                padding: const EdgeInsets.all(2),
                                decoration: BoxDecoration(
                                  color: AppColors.border,
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(LucideIcons.x, size: 12, color: AppColors.textSecondary),
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (_transiteurFilter != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.base),
                        child: Row(
                          children: [
                            Icon(LucideIcons.building2, size: 14, color: AppColors.primary),
                            const SizedBox(width: 6),
                            Text('Transitaire : ', style: AppTypography.body13.copyWith(color: AppColors.textSecondary)),
                            Expanded(
                              child: Text(
                                _transiteurFilter!,
                                style: AppTypography.label.copyWith(color: AppColors.primary),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 8),
                            GestureDetector(
                              onTap: () => setState(() => _transiteurFilter = null),
                              child: Container(
                                padding: const EdgeInsets.all(2),
                                decoration: BoxDecoration(
                                  color: AppColors.border,
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(LucideIcons.x, size: 12, color: AppColors.textSecondary),
                              ),
                            ),
                          ],
                        ),
                      ),
                    SizedBox(
                      height: 32,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          _buildFilter(0, 'Mes catégories'),
                          const SizedBox(width: 8),
                          _buildFilter(1, 'Tous'),
                          const SizedBox(width: 8),
                          _buildFilter(2, 'En attente'),
                          const SizedBox(width: 8),
                          _buildFilter(3, 'Trouvés'),
                        ],
                      ),
                    ),
                    // Transiteur filter row
                    if (transiteurs.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.sm),
                      Row(
                        children: [
                          Icon(LucideIcons.building2, size: 14, color: AppColors.textSecondary),
                          const SizedBox(width: 6),
                          Text('Transitaire :',
                              style: AppTypography.body13
                                  .copyWith(color: AppColors.textSecondary)),
                          const SizedBox(width: 8),
                          Expanded(
                            child: SizedBox(
                              height: 32,
                              child: ListView(
                                scrollDirection: Axis.horizontal,
                                children: [
                                  // "Tous" chip clears the filter
                                  PSChip(
                                    label: 'Tous',
                                    variant: PSChipVariant.filter,
                                    isActive: _transiteurFilter == null,
                                    onTap: () => setState(() => _transiteurFilter = null),
                                  ),
                                  ...transiteurs.map((t) {
                                    final short = t.length > 18 ? '${t.substring(0, 16)}…' : t;
                                    return Padding(
                                      padding: const EdgeInsets.only(left: 6),
                                      child: PSChip(
                                        label: short,
                                        variant: PSChipVariant.filter,
                                        isActive: _transiteurFilter == t,
                                        onTap: () => setState(() =>
                                            _transiteurFilter = _transiteurFilter == t ? null : t),
                                      ),
                                    );
                                  }),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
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
                                final catIndex = _categoryColorIndex(v.categoryId, categories);
                                return Container(
                                  color: AppColors.surface,
                                  child: Column(
                                    children: [
                                      ListTile(
                                        onTap: () {
                                          // Always show the action sheet — quick status buttons work for any state
                                          PendingVehicleActionSheet.show(context, vehicle: v);
                                        },
                                        contentPadding: const EdgeInsets.symmetric(
                                            horizontal: AppSpacing.base, vertical: 4),
                                        title: Row(
                                          crossAxisAlignment: CrossAxisAlignment.center,
                                          children: [
                                            Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                PsVinChip(
                                                  vin: v.vin,
                                                  query: _searchCtrl.text,
                                                  onInfoTap: () => VehicleDetailSheet.show(context, vehicle: v),
                                                ),
                                                const SizedBox(height: 4),
                                                Text(
                                                  (v.transiteur != null && v.transiteur!.isNotEmpty)
                                                      ? v.transiteur!
                                                      : 'Sans transitaire',
                                                  style: AppTypography.body12.copyWith(color: AppColors.textSecondary),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(width: AppSpacing.base),
                                            Expanded(
                                              child: HighlightedText(
                                                text: v.model,
                                                query: _searchCtrl.text,
                                                style: AppTypography.body14.copyWith(color: AppColors.textPrimary),
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                            const SizedBox(width: AppSpacing.base),
                                            Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                if (v.urgent && v.status == VehicleStatus.enAttente)
                                                  Padding(
                                                    padding: const EdgeInsets.only(right: 8.0),
                                                    child: Icon(LucideIcons.alertTriangle, color: AppColors.error, size: 18),
                                                  ),
                                                if (v.categoryId != null) ...[
                                                  PSChip(label: 'Cat', variant: PSChipVariant.category, categoryIndex: catIndex),
                                                  const SizedBox(width: 8),
                                                ],
                                                if (v.status == VehicleStatus.fait)
                                                  Icon(LucideIcons.checkCheck, color: AppColors.primary, size: 20)
                                                else if (v.status == VehicleStatus.trouve)
                                                  Icon(LucideIcons.checkCircle2, color: AppColors.success, size: 20)
                                                else
                                                  Icon(LucideIcons.clock, color: AppColors.warning, size: 20),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                      const Divider(height: 1),
                                    ],
                                  ),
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

  Widget _buildFilter(int index, String label) {
    return PSChip(
      label: label,
      variant: PSChipVariant.filter,
      isActive: _activeFilter == index,
      onTap: () => setState(() => _activeFilter = index),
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
