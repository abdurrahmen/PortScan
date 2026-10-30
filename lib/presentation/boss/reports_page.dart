import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/responsive/responsive_layout.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/ps_app_bar.dart';
import '../../core/widgets/ps_card.dart';
import '../../core/widgets/ps_chip.dart';
import '../../core/widgets/ps_empty_state.dart';
import '../../core/widgets/ps_input.dart';
import '../../core/widgets/ps_progress.dart';
import '../../core/widgets/vehicle_detail_sheet.dart';
import '../../core/widgets/vehicle_list_row.dart';
import '../../core/widgets/highlighted_text.dart';
import '../../data/models.dart';
import '../../data/repositories/inspection_repository.dart';
import '../../data/repositories/vehicle_repository.dart';
import '../../features/pv/widgets/pv_history_tab.dart';

class ReportsPage extends ConsumerStatefulWidget {
  const ReportsPage({super.key});

  @override
  ConsumerState<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends ConsumerState<ReportsPage> {
  void _shareReport() {
    // ignore: deprecated_member_use
    Share.share('Exportation des rapports de PortScan - ${DateTime.now()}');
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: PSAppBar(
          title: 'Rapports',
          actions: [
            IconButton(
              icon: const Icon(LucideIcons.share2),
              tooltip: 'Exporter',
              onPressed: _shareReport,
            ),
          ],
        ),
        body: Column(
          children: [
            Container(
              color: AppColors.surface,
              child: TabBar(
                indicatorColor: AppColors.primary,
                labelColor: AppColors.primary,
                unselectedLabelColor: AppColors.textSecondary,
                labelStyle: AppTypography.label,
                tabs: const [
                  Tab(icon: Icon(LucideIcons.clipboardCheck, size: 18), text: 'Inspections'),
                  Tab(icon: Icon(LucideIcons.fileText, size: 18), text: 'PV d\'Expertise'),
                ],
              ),
            ),
            const Expanded(
              child: TabBarView(
                children: [
                  _InspectionsTab(),
                  PvHistoryTab(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InspectionsTab extends ConsumerStatefulWidget {
  const _InspectionsTab();

  @override
  ConsumerState<_InspectionsTab> createState() => _InspectionsTabState();
}

class _InspectionsTabState extends ConsumerState<_InspectionsTab> {
  final _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _searchCtrl.text.toLowerCase();
    final inspectionsAsync = ref.watch(inspectionsStreamProvider);

    return inspectionsAsync.when(
      loading: () => const Center(
        child: PSLoadingState(message: 'Chargement des rapports...'),
      ),
      error: (err, _) => Center(
        child: PSErrorState(
          message: err.toString(),
          onRetry: () => ref.refresh(inspectionsStreamProvider),
        ),
      ),
      data: (allInspections) {
        List<Inspection> filtered = allInspections;
        if (query.isNotEmpty) {
          filtered = filtered.where((insp) =>
            (insp.vin?.toLowerCase().contains(query) ?? false) ||
            insp.memberName.toLowerCase().contains(query) ||
            insp.vesselName.toLowerCase().contains(query) ||
            (insp.model?.toLowerCase().contains(query) ?? false)
          ).toList();
        }

        return ResponsiveContent(
          maxWidth: 1000,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(AppSpacing.base),
                child: Column(
                  children: [
                    PSSearchBar(
                      controller: _searchCtrl,
                      hint: 'Rechercher par VIN, employé, navire...',
                      onChanged: (v) => setState(() {}),
                    ),
                    const SizedBox(height: AppSpacing.base),
                    SizedBox(
                      height: 32,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: const [
                          PSChip(label: 'Aujourd\'hui', variant: PSChipVariant.filter, icon: LucideIcons.calendar),
                          SizedBox(width: 8),
                          PSChip(label: 'Navire', variant: PSChipVariant.filter, icon: LucideIcons.ship),
                          SizedBox(width: 8),
                          PSChip(label: 'Catégorie', variant: PSChipVariant.filter, icon: LucideIcons.tag),
                          SizedBox(width: 8),
                          PSChip(label: 'Employé', variant: PSChipVariant.filter, icon: LucideIcons.users),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              if (filtered.isEmpty)
                Expanded(
                  child: Center(
                    child: PSEmptyState(
                      icon: query.isNotEmpty ? LucideIcons.searchX : LucideIcons.fileText,
                      title: query.isNotEmpty ? 'Aucun rapport trouvé' : 'Aucun rapport',
                      subtitle: query.isNotEmpty
                          ? 'Aucun résultat correspondant à "$query"'
                          : 'Les inspections validées apparaîtront ici.',
                    ),
                  ),
                )
              else
                Expanded(
                  child: ListView.separated(
                    padding: const EdgeInsets.all(AppSpacing.base),
                    itemCount: filtered.length,
                    separatorBuilder: (context, index) => const SizedBox(height: AppSpacing.base),
                    itemBuilder: (context, index) {
                      final insp = filtered[index];
                      return PSCard(
                        padding: EdgeInsets.zero,
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.base),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              VehicleListRow(
                                vin: insp.vin ?? '',
                                model: insp.model,
                                status: 'done',
                                memberName: insp.memberName,
                                query: _searchCtrl.text,
                                onTap: () async {
                                  if (insp.vin != null) {
                                    final veh = await ref.read(vehicleRepositoryProvider)?.getVehicleByVin(insp.vin!);
                                    if (context.mounted && veh != null) VehicleDetailSheet.show(context, vehicle: veh);
                                  }
                                },
                              ),
                              const SizedBox(height: AppSpacing.base),
                              Row(
                                children: List.generate(4, (i) {
                                  return Container(
                                    margin: const EdgeInsets.only(right: 8),
                                    width: 48,
                                    height: 48,
                                    decoration: BoxDecoration(
                                      color: AppColors.border,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: const Icon(LucideIcons.image, size: 20, color: AppColors.textMuted),
                                  );
                                }),
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              Row(
                                children: [
                                  const Icon(LucideIcons.ship, size: 16, color: AppColors.textSecondary),
                                  const SizedBox(width: AppSpacing.xs),
                                  Expanded(
                                    child: HighlightedText(
                                      text: insp.vesselName,
                                      query: _searchCtrl.text,
                                      style: AppTypography.body14.copyWith(color: AppColors.textPrimary),
                                    ),
                                  ),
                                  const SizedBox(width: AppSpacing.md),
                                  Text(insp.timestamp, style: AppTypography.body12.copyWith(color: AppColors.textSecondary)),
                                ],
                              ),
                              if (insp.notes != null) ...[
                                const SizedBox(height: AppSpacing.md),
                                Text(insp.notes!, style: AppTypography.body13.copyWith(color: AppColors.textPrimary, fontStyle: FontStyle.italic)),
                              ],
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
