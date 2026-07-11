import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/ps_app_bar.dart';
import '../../core/widgets/ps_button.dart';
import '../../core/widgets/ps_card.dart';
import '../../core/widgets/ps_chip.dart';
import '../../core/widgets/ps_progress.dart';
import '../../core/widgets/ps_input.dart';
import '../../data/models.dart';
import '../../data/repositories/vessel_repository.dart';
import '../../core/widgets/highlighted_text.dart';
import '../../core/widgets/add_vessel_sheet.dart';
import 'vessel_detail_page.dart';

class VesselsListPage extends ConsumerStatefulWidget {
  const VesselsListPage({super.key});

  @override
  ConsumerState<VesselsListPage> createState() => _VesselsListPageState();
}

class _VesselsListPageState extends ConsumerState<VesselsListPage> {
  int _activeSegment = 0; // 0: Actifs, 1: Terminés, 2: Archivés
  final _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Filter DB status based on segment
    final statuses = ['actif', 'terminé', 'archivé'];
    final query = _searchCtrl.text.toLowerCase();

    final vesselsAsync = ref.watch(vesselsStreamProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: PSAppBar(
        title: 'Navires',
        actions: [
          if (MediaQuery.of(context).size.width > AppSpacing.breakpointMobile)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
              child: PSButton(
                label: 'Nouveau navire',
                icon: LucideIcons.plus,
                isSmall: true,
                onPressed: () => _showAddVessel(),
              ),
            ),
        ],
      ),
      floatingActionButton: MediaQuery.of(context).size.width <= AppSpacing.breakpointMobile
          ? FloatingActionButton(
              onPressed: () => _showAddVessel(),
              child: const Icon(LucideIcons.plus),
            )
          : null,
      body: Column(
        children: [
          const SizedBox(height: AppSpacing.base),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
            child: PSSearchBar(
              controller: _searchCtrl,
              hint: 'Rechercher un navire...',
              onChanged: (v) => setState(() {}),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(AppSpacing.radiusInput),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                children: [
                  _buildSegment(0, 'Actifs'),
                  _buildSegment(1, 'Terminés'),
                  _buildSegment(2, 'Archivés'),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          Expanded(
            child: vesselsAsync.when(
              data: (vesselsList) {
                List<Vessel> filtered = vesselsList.where((v) => v.status == statuses[_activeSegment]).toList();
                if (query.isNotEmpty) {
                  filtered = filtered.where((v) => v.name.toLowerCase().contains(query)).toList();
                }

                if (filtered.isEmpty) {
                  return Center(
                    child: Text('Aucun navire trouvé', style: AppTypography.body14.copyWith(color: AppColors.textSecondary)),
                  );
                }

                return ListView.separated(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl, vertical: 8),
                  itemCount: filtered.length,
                  separatorBuilder: (context, index) => const SizedBox(height: AppSpacing.base),
                  itemBuilder: (context, index) {
                    final vessel = filtered[index];
                    return RepaintBoundary(
                      child: PSCard(
                        onTap: () {
                          Navigator.of(context).push(MaterialPageRoute(
                            builder: (ctx) => VesselDetailPage(vessel: vessel),
                          ));
                        },
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: HighlightedText(
                                    text: vessel.name,
                                    query: _searchCtrl.text,
                                    style: AppTypography.heading18.copyWith(color: AppColors.textPrimary),
                                  ),
                                ),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    PSChip(
                                      label: vessel.status.toUpperCase(),
                                      variant: vessel.status == 'actif' ? PSChipVariant.success : PSChipVariant.filter,
                                    ),
                                    PopupMenuButton<String>(
                                      icon: const Icon(LucideIcons.moreVertical, size: 18, color: AppColors.textMuted),
                                      onSelected: (value) => _handleVesselAction(vessel, value),
                                      itemBuilder: (ctx) => [
                                        if (vessel.status == 'actif')
                                          const PopupMenuItem(
                                            value: 'archive',
                                            child: Row(
                                              children: [
                                                Icon(LucideIcons.archiveX, size: 16),
                                                SizedBox(width: 8),
                                                Text('Archiver'),
                                              ],
                                            ),
                                          ),
                                        if (vessel.status == 'archivé')
                                          const PopupMenuItem(
                                            value: 'restore',
                                            child: Row(
                                              children: [
                                                Icon(LucideIcons.archiveRestore, size: 16),
                                                SizedBox(width: 8),
                                                Text('Restaurer'),
                                              ],
                                            ),
                                          ),
                                        const PopupMenuItem(
                                          value: 'delete',
                                          child: Row(
                                            children: [
                                              Icon(LucideIcons.trash2, size: 16, color: AppColors.error),
                                              SizedBox(width: 8),
                                              Text('Supprimer', style: TextStyle(color: AppColors.error)),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.md),
                            Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Récente : ${vessel.foundRecente}/${vessel.totalRecente}',
                                        style: AppTypography.body13.copyWith(color: AppColors.textSecondary),
                                      ),
                                      const SizedBox(height: 6),
                                      PSProgressBar(value: vessel.recenteProgress, height: 6),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.base),
                            Row(
                              children: [
                                Icon(LucideIcons.target, size: 16, color: AppColors.textSecondary),
                                const SizedBox(width: AppSpacing.sm),
                                Text(
                                  'Véhicules anciens attendus : ${vessel.foundAncienne}/${vessel.expectedAncienne}',
                                  style: AppTypography.body13.copyWith(color: AppColors.textSecondary),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ).animate().fadeIn(duration: 200.ms, delay: (50 * index).ms).slideY(begin: 0.04, end: 0),
                    );
                  },
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => Center(child: Text('Erreur: $err', style: const TextStyle(color: AppColors.error))),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _handleVesselAction(Vessel vessel, String action) async {
    final repo = ref.read(vesselRepositoryProvider);
    if (repo == null) return;

    if (action == 'archive') {
      try {
        await repo.updateVesselStatus(vessel.id, 'archivé');
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(e.toString()), backgroundColor: AppColors.error),
          );
        }
      }
      return;
    }

    if (action == 'restore') {
      try {
        await repo.updateVesselStatus(vessel.id, 'actif');
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(e.toString()), backgroundColor: AppColors.error),
          );
        }
      }
      return;
    }

    if (action == 'delete') {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Supprimer ce navire ?'),
          content: Text(
            '« ${vessel.name} » et tous ses véhicules (${vessel.totalRecente} récents) '
            'seront supprimés définitivement. Cette action est irréversible.',
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Annuler')),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: TextButton.styleFrom(foregroundColor: AppColors.error),
              child: const Text('Supprimer définitivement'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;

      try {
        await repo.deleteVessel(vessel.id);
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(e.toString()), backgroundColor: AppColors.error),
          );
        }
      }
    }
  }

  void _showAddVessel() {
    AddVesselSheet.show(context, onAdd: (name) async {
      try {
        final repo = ref.read(vesselRepositoryProvider);
        if (repo == null) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Session expirée. Reconnectez-vous.'), backgroundColor: Color(0xFFEF4444)),
          );
          return;
        }
        await repo.addVessel(name);
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(e.toString()), backgroundColor: const Color(0xFFEF4444)),
          );
        }
      }
    });
  }

  Widget _buildSegment(int index, String label) {
    final isActive = _activeSegment == index;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _activeSegment = index),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: isActive ? AppColors.background : Colors.transparent,
            borderRadius: BorderRadius.circular(AppSpacing.radiusInput - 4),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: AppTypography.label.copyWith(
              color: isActive ? AppColors.textPrimary : AppColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}
