import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/ps_app_bar.dart';
import '../../core/widgets/ps_button.dart';
import '../../core/widgets/ps_chip.dart';
import '../../core/widgets/ps_input.dart';
import '../../core/widgets/ps_progress.dart';
import '../../core/widgets/ps_vin_chip.dart';
import '../../core/widgets/vehicle_detail_sheet.dart';
import '../../core/widgets/highlighted_text.dart';
import '../../data/models.dart';
import '../../data/repositories/vehicle_repository.dart';
import '../../data/repositories/vessel_repository.dart';
import '../../data/repositories/category_repository.dart';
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

  int _categoryColorIndex(String? categoryId, List<VehicleCategory> categories) {
    if (categoryId == null) return 0;
    for (final c in categories) {
      if (c.id == categoryId) return c.colorIndex;
    }
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    final vehiclesAsync = ref.watch(vehiclesForVesselStreamProvider(widget.vessel.id));
    final vesselsAsync = ref.watch(vesselsStreamProvider);
    final categories = ref.watch(categoriesProvider).valueOrNull ?? [];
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
              child: const Icon(LucideIcons.plus, color: Colors.white),
            ),
      body: vehiclesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(child: Text('Erreur: $err')),
        data: (vehicles) {
          final displayedVehicles = _filterVehicles(vehicles);

          return Column(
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
                    ? Center(
                        child: Text(
                          'Aucun véhicule',
                          style: AppTypography.body14.copyWith(color: AppColors.textSecondary),
                        ),
                      )
                    : ListView.separated(
                        itemCount: displayedVehicles.length,
                        separatorBuilder: (context, index) => const Divider(),
                        itemBuilder: (context, index) {
                          final v = displayedVehicles[index];
                          final catIndex = _categoryColorIndex(v.categoryId, categories);
                            return ListTile(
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
                            ).animate().fadeIn(duration: 200.ms, delay: (20 * index).ms);
                        },
                      ),
              ),
            ],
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
