import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/ps_app_bar.dart';
import '../../core/widgets/ps_button.dart';
import '../../core/widgets/ps_card.dart';
import '../../core/widgets/ps_chip.dart';
import '../../core/widgets/ps_input.dart';
import '../../core/widgets/ps_vin_chip.dart';
import '../../core/widgets/vehicle_detail_sheet.dart';
import '../../data/models.dart';
import '../../core/services/session_service.dart';
import '../../data/repositories/inspection_repository.dart';
import 'package:share_plus/share_plus.dart';
import '../../data/repositories/vehicle_repository.dart';
import '../../core/widgets/highlighted_text.dart';

class HistoryPage extends ConsumerStatefulWidget {
  const HistoryPage({super.key});

  @override
  ConsumerState<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends ConsumerState<HistoryPage> {
  int _activeFilter = 0; // 0: Tous, 1: Récente, 2: Ancienne
  final _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);
    final memberName = session?.memberName ?? '';
    final query = _searchCtrl.text.toLowerCase();
    final inspectionsAsync = ref.watch(inspectionsStreamProvider);

    return inspectionsAsync.when(
      loading: () => const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (err, _) => Scaffold(body: Center(child: Text('Erreur: $err'))),
      data: (allInspections) {
        List<Inspection> filtered = memberName.isEmpty
            ? allInspections
            : allInspections.where((i) => i.memberName == memberName).toList();

        // Filter by type
        if (_activeFilter == 1) {
          filtered = filtered.where((i) => i.type == VehicleType.recente).toList();
        } else if (_activeFilter == 2) {
          filtered = filtered.where((i) => i.type == VehicleType.ancienne).toList();
        }

        // Filter by search query
        if (query.isNotEmpty) {
          filtered = filtered.where((i) {
            final matchesVin = i.vin?.toLowerCase().contains(query) ?? false;
            final matchesModel = i.model?.toLowerCase().contains(query) ?? false;
            final matchesVessel = i.vesselName.toLowerCase().contains(query);
            final matchesNotes = i.notes?.toLowerCase().contains(query) ?? false;
            return matchesVin || matchesModel || matchesVessel || matchesNotes;
          }).toList();
        }
        return _buildBody(context, filtered);
      },
    );
  }

  Widget _buildBody(BuildContext context, List<Inspection> filtered) {

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: PSAppBar(
        title: 'Mon historique',
        actions: [
          IconButton(icon: const Icon(LucideIcons.share2), onPressed: () {}),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(AppSpacing.base),
            child: Column(
              children: [
                PSSearchBar(
                  controller: _searchCtrl,
                  hint: 'Rechercher...',
                  onChanged: (v) => setState(() {}),
                ),
                const SizedBox(height: AppSpacing.base),
                SizedBox(
                  height: 32,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      _buildFilterChip(0, 'Tous'),
                      const SizedBox(width: 8),
                      _buildFilterChip(1, 'Récente'),
                      const SizedBox(width: 8),
                      _buildFilterChip(2, 'Ancienne'),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Divider(),
          Expanded(
            child: filtered.isEmpty
                ? Center(
                    child: Text(
                      'Aucune inspection trouvée',
                      style: AppTypography.body14.copyWith(color: AppColors.textSecondary),
                    ),
                  )
                : ListView.separated(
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
                              Row(
                                children: [
                                  if (insp.vin != null)
                                    PsVinChip(
                                      vin: insp.vin!,
                                      onInfoTap: () => VehicleDetailSheet.show(context, vehicle: _getVehicleForInspection(insp)),
                                    )
                                  else
                                    Expanded(
                                      child: Row(
                                        children: [
                                          const Icon(LucideIcons.ship, size: 16, color: AppColors.textSecondary),
                                          const SizedBox(width: 6),
                                          Expanded(
                                            child: HighlightedText(
                                              text: 'Véhicule ancien — ${insp.vesselName}',
                                              query: _searchCtrl.text,
                                              style: AppTypography.label.copyWith(color: AppColors.textPrimary),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  const Spacer(),
                                  Text(insp.timestamp, style: AppTypography.body12.copyWith(color: AppColors.textSecondary)),
                                ],
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              if (insp.model != null && insp.model!.isNotEmpty)
                                Row(
                                  children: [
                                    Text('Modèle : ', style: AppTypography.body13.copyWith(color: AppColors.textSecondary)),
                                    Expanded(
                                      child: HighlightedText(
                                        text: insp.model!,
                                        query: _searchCtrl.text,
                                        style: AppTypography.body13.copyWith(color: AppColors.textPrimary, fontWeight: FontWeight.bold),
                                      ),
                                    ),
                                  ],
                                ),
                              const SizedBox(height: AppSpacing.md),
                              Row(
                                children: [
                                  if (insp.type == VehicleType.recente)
                                    PSChip(label: 'Récente', variant: PSChipVariant.vehicleRecente, icon: LucideIcons.car)
                                  else
                                    PSChip(label: 'Ancienne', variant: PSChipVariant.vehicleAncienne, icon: LucideIcons.wrench),
                                  const SizedBox(width: AppSpacing.sm),
                                  if (insp.categoryName != null)
                                    PSChip(label: insp.categoryName!, variant: PSChipVariant.category, categoryIndex: insp.categoryIndex ?? 0),
                                ],
                              ),
                              const SizedBox(height: AppSpacing.base),
                              // Fake photo thumbnails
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
                              if (insp.notes != null) ...[
                                const SizedBox(height: AppSpacing.md),
                                HighlightedText(
                                  text: insp.notes!,
                                  query: _searchCtrl.text,
                                  style: AppTypography.body13.copyWith(color: AppColors.textPrimary, fontStyle: FontStyle.italic),
                                ),
                              ],
                              const SizedBox(height: AppSpacing.base),
                              const Divider(),
                              const SizedBox(height: AppSpacing.sm),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  PSButton(
                                    label: 'Partager',
                                    icon: LucideIcons.share2,
                                    variant: PSButtonVariant.ghost,
                                    isSmall: true,
                                    onPressed: () {
                                      final text = [
                                        if (insp.vin != null) 'VIN: ${insp.vin}',
                                        'Modèle: ${insp.model ?? "—"}',
                                        'Navire: ${insp.vesselName}',
                                      ].join('\n');
                                      Share.share(text);
                                    },
                                  ),
                                  PSIconButton(
                                    icon: LucideIcons.trash2,
                                    color: AppColors.error,
                                    onPressed: () async {
                                      final repo = ref.read(inspectionRepositoryProvider);
                                      if (repo == null) return;
                                      try {
                                        await repo.deleteInspection(insp.id);
                                        ref.invalidate(inspectionsStreamProvider);
                                      } catch (e) {
                                        if (context.mounted) {
                                          ScaffoldMessenger.of(context).showSnackBar(
                                            SnackBar(content: Text(e.toString()), backgroundColor: AppColors.error),
                                          );
                                        }
                                      }
                                    },
                                  ),
                                ],
                              ),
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
  }

  Vehicle _getVehicleForInspection(Inspection insp) {
    return Vehicle(
      id: insp.id,
      vin: insp.vin ?? '',
      model: insp.model ?? 'Inconnu',
      type: insp.type,
      status: VehicleStatus.fait,
      categoryId: null,
      foundByName: insp.memberName,
      foundTime: insp.timestamp,
      vesselId: '',
    );
  }

  Widget _buildFilterChip(int index, String label) {
    final isActive = _activeFilter == index;
    return PSChip(
      label: label,
      variant: PSChipVariant.filter,
      isActive: isActive,
      onTap: () => setState(() => _activeFilter = index),
    );
  }
}

