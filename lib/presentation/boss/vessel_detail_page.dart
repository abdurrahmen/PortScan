import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../core/responsive/responsive_layout.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/ps_app_bar.dart';
import '../../core/widgets/ps_empty_state.dart';
import '../../core/widgets/ps_input.dart';
import '../../core/widgets/ps_progress.dart';
import '../../core/widgets/ps_chip.dart';
import '../../core/widgets/vehicle_detail_sheet.dart';
import '../../core/widgets/vehicle_list_row.dart';
import '../../data/models.dart';
import '../../data/repositories/vehicle_repository.dart';
import '../../data/repositories/vessel_repository.dart';
import '../../features/import/screens/import_screen.dart';
import '../../core/widgets/vehicle_form_sheet.dart';
import '../employee/pending_vehicle_action_sheet.dart';

class VesselDetailPage extends ConsumerStatefulWidget {
  const VesselDetailPage({
    super.key,
    required this.vessel,
    this.isReadOnly = false,
  });

  final Vessel vessel;
  final bool isReadOnly;

  @override
  ConsumerState<VesselDetailPage> createState() => _VesselDetailPageState();
}

class _VesselDetailPageState extends ConsumerState<VesselDetailPage> {
  int _statusFilter = 0;
  final _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Vessel _liveVessel(List<Vessel> vessels) {
    for (final v in vessels) {
      if (v.id == widget.vessel.id) return v;
    }
    return widget.vessel;
  }

  List<Vehicle> _filterVehicles(List<Vehicle> vehicles) {
    var displayed = vehicles;
    if (_statusFilter == 1) {
      displayed = displayed.where((v) => v.status == VehicleStatus.enAttente).toList();
    } else if (_statusFilter == 2) {
      displayed = displayed.where((v) => v.status == VehicleStatus.trouve || v.status == VehicleStatus.fait).toList();
    }

    final query = _searchCtrl.text.toLowerCase();
    if (query.isNotEmpty) {
      displayed = displayed.where((v) =>
        v.vin.toLowerCase().contains(query) ||
        v.model.toLowerCase().contains(query)
      ).toList();
    }
    return displayed;
  }

  @override
  Widget build(BuildContext context) {
    final vehiclesAsync = ref.watch(vehiclesForVesselStreamProvider(widget.vessel.id));
    final vesselsAsync = ref.watch(vesselsStreamProvider);
    final liveVessel = _liveVessel(vesselsAsync.valueOrNull ?? [widget.vessel]);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: PSAppBar(
        title: liveVessel.name,
        showBack: true,
        actions: widget.isReadOnly
            ? null
            : [
                IconButton(
                  icon: const Icon(LucideIcons.moreVertical),
                  tooltip: 'Options',
                  onPressed: () {
                    Navigator.of(context).push(MaterialPageRoute(builder: (ctx) => const ImportScreen()));
                  },
                ),
              ],
      ),
      // FAB: add vehicle manually (boss only)
      floatingActionButton: widget.isReadOnly
          ? null
          : FloatingActionButton(
              onPressed: () async {
                await VehicleFormSheet.show(
                  context,
                  defaultVesselId: widget.vessel.id,
                );
              },
              backgroundColor: AppColors.primary,
              tooltip: 'Ajouter un véhicule',
              child: const Icon(LucideIcons.plus, color: Colors.white),
            ),
      body: vehiclesAsync.when(
        loading: () => const Center(child: PSLoadingState(message: 'Chargement des véhicules...')),
        error: (err, _) => Center(child: PSErrorState(message: 'Erreur: $err', onRetry: () => ref.refresh(vehiclesForVesselStreamProvider(widget.vessel.id)))),
        data: (vehicles) {
          final displayedVehicles = _filterVehicles(vehicles);

          return ResponsiveContent(
            maxWidth: 1000,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.base),
            child: Column(
              children: [
                Container(
                  color: AppColors.surface,
                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.base, vertical: AppSpacing.md),
                  child: Row(
                    children: [
                      Expanded(child: PSProgressBar(value: liveVessel.recenteProgress)),
                      const SizedBox(width: AppSpacing.base),
                      Text(
                        '${liveVessel.foundRecente}/${liveVessel.totalRecente} trouvés',
                        style: AppTypography.body13.copyWith(color: AppColors.textPrimary),
                      ),
                      Text(
                        ' (${(liveVessel.recenteProgress * 100).round()}%)',
                        style: AppTypography.body13.copyWith(color: AppColors.textSecondary),
                      ),
                    ],
                  ),
                ),
                const Divider(),
                Padding(
                  padding: const EdgeInsets.all(AppSpacing.base),
                  child: Row(
                    children: [
                      Text('Véhicules anciens attendus', style: AppTypography.body14.copyWith(color: AppColors.textPrimary)),
                      const Spacer(),
                      Text('${liveVessel.foundAncienne} trouvés sur ', style: AppTypography.body13.copyWith(color: AppColors.textSecondary)),
                      widget.isReadOnly
                          ? Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 12),
                              child: Text('${liveVessel.expectedAncienne}', style: AppTypography.heading18.copyWith(color: AppColors.textPrimary)),
                            )
                          : Container(
                              decoration: BoxDecoration(
                                border: Border.all(color: AppColors.border),
                                borderRadius: BorderRadius.circular(AppSpacing.radiusInput),
                                color: AppColors.surface,
                              ),
                              child: Row(
                                children: [
                                  IconButton(
                                    icon: const Icon(LucideIcons.minus, size: 16),
                                    onPressed: () async {
                                      final next = liveVessel.expectedAncienne - 1;
                                      if (next < 0) return;
                                      await ref.read(vesselRepositoryProvider)?.updateExpectedOldVehicles(liveVessel.id, next);
                                    },
                                  ),
                                  Text('${liveVessel.expectedAncienne}', style: AppTypography.heading18.copyWith(color: AppColors.textPrimary)),
                                  IconButton(
                                    icon: const Icon(LucideIcons.plus, size: 16),
                                    onPressed: () async {
                                      await ref.read(vesselRepositoryProvider)?.updateExpectedOldVehicles(
                                        liveVessel.id,
                                        liveVessel.expectedAncienne + 1,
                                      );
                                    },
                                  ),
                                ],
                              ),
                            ),
                    ],
                  ),
                ),
                const Divider(),
                Padding(
                  padding: const EdgeInsets.all(AppSpacing.base),
                  child: Column(
                    children: [
                      PSSearchBar(
                        controller: _searchCtrl,
                        hint: 'Rechercher par VIN ou Modèle',
                        onChanged: (_) => setState(() {}),
                      ),
                      const SizedBox(height: AppSpacing.base),
                      SizedBox(
                        height: 32,
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          children: [
                            _buildFilterChip(0, 'Tous'),
                            const SizedBox(width: 8),
                            _buildFilterChip(1, 'En attente'),
                            const SizedBox(width: 8),
                            _buildFilterChip(2, 'Trouvés'),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: displayedVehicles.isEmpty
                      ? const Center(
                          child: PSEmptyState(
                            icon: LucideIcons.car,
                            title: 'Aucun véhicule',
                            subtitle: 'Aucun véhicule ne correspond à vos filtres',
                          ),
                        )
                      : ListView.separated(
                          itemCount: displayedVehicles.length,
                          separatorBuilder: (context, index) => const Divider(),
                          itemBuilder: (context, index) {
                            final v = displayedVehicles[index];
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
                                if (widget.isReadOnly && v.status == VehicleStatus.enAttente) {
                                  PendingVehicleActionSheet.show(context, vehicle: v);
                                } else if (!widget.isReadOnly && v.status == VehicleStatus.trouve) {
                                  ref.read(vehicleRepositoryProvider)?.updateVehicleStatus(v.vin, VehicleStatus.fait);
                                } else {
                                  VehicleDetailSheet.show(context, vehicle: v);
                                }
                              },
                              onLongPress: widget.isReadOnly
                                  ? null
                                  : () async {
                                      await VehicleFormSheet.show(
                                        context,
                                        existingVehicle: v,
                                      );
                                    },
                            ).animate().fadeIn(duration: 200.ms, delay: (20 * index).ms);
                          },
                        ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildFilterChip(int index, String label) {
    return PSChip(
      label: label,
      variant: PSChipVariant.filter,
      isActive: _statusFilter == index,
      onTap: () => setState(() => _statusFilter = index),
    );
  }
}
