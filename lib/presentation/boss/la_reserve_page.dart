import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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
import '../../data/models.dart';
import '../../data/repositories/reserve_repository.dart';
import '../../core/widgets/sync_status_pill.dart';

class LaReservePage extends ConsumerStatefulWidget {
  const LaReservePage({super.key});

  @override
  ConsumerState<LaReservePage> createState() => _LaReservePageState();
}

class _LaReservePageState extends ConsumerState<LaReservePage> {
  final _searchCtrl = TextEditingController();
  int _statusFilter = 0; // 0: Tous, 1: Capturé, 2: Matchés, 3: Fait, 4: À vérifier

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reserveAsync = ref.watch(reserveItemsStreamProvider);
    final query = _searchCtrl.text.toLowerCase();

    return reserveAsync.when(
      loading: () => const Scaffold(
        backgroundColor: AppColors.background,
        body: Center(child: PSLoadingState(message: 'Chargement de la réserve...')),
      ),
      error: (err, _) => Scaffold(
        backgroundColor: AppColors.background,
        body: Center(child: PSErrorState(message: 'Erreur: $err', onRetry: () => ref.refresh(reserveItemsStreamProvider))),
      ),
      data: (reserveItems) {
        List<ReserveItem> filtered = reserveItems;
        if (_statusFilter == 1) filtered = filtered.where((i) => i.status == 'captured').toList();
        if (_statusFilter == 2) filtered = filtered.where((i) => i.status == 'matched').toList();
        if (_statusFilter == 3) filtered = filtered.where((i) => i.status == 'done').toList();
        if (_statusFilter == 4) filtered = filtered.where((i) => !i.vinConfirmed || i.vin.isEmpty).toList();

        if (query.isNotEmpty) {
          filtered = filtered.where((i) => 
            i.vin.toLowerCase().contains(query) || 
            (i.model?.toLowerCase().contains(query) ?? false) ||
            i.employeeName.toLowerCase().contains(query)
          ).toList();
        }
        return _buildBody(context, reserveItems, filtered);
      },
    );
  }

  Widget _buildBody(BuildContext context, List<ReserveItem> reserveItems, List<ReserveItem> filtered) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: PSAppBar(
        title: 'La Réserve',
        actions: [
          const SyncStatusPill(),
          IconButton(icon: const Icon(LucideIcons.share2), tooltip: 'Partager', onPressed: () {}),
        ],
      ),
      body: ResponsiveContent(
        maxWidth: 1000,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.base, vertical: AppSpacing.base),
        child: Column(
          children: [
            // Info banner
            Container(
              padding: const EdgeInsets.all(AppSpacing.base),
              decoration: BoxDecoration(
                color: AppColors.primarySubtle,
                borderRadius: BorderRadius.circular(AppSpacing.radiusInput),
              ),
              child: Row(
                children: [
                  const Icon(LucideIcons.archive, size: 20, color: AppColors.primary),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Text(
                      'Véhicules capturés par l\'équipe avant toute demande. Auto-livrés si le patron les demande.',
                      style: AppTypography.body13.copyWith(color: AppColors.textPrimary),
                    ),
                  ),
                ],
              ),
            ),
            
            // Stats row
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.base),
              child: Row(
                children: [
                  Expanded(child: _buildStatChip('${reserveItems.length} Total', AppColors.primarySubtle, AppColors.primary)),
                  const SizedBox(width: 8),
                  Expanded(child: _buildStatChip('${reserveItems.where((i) => i.status == 'matched').length} Matchés', AppColors.successBg, AppColors.success)),
                  const SizedBox(width: 8),
                  Expanded(child: _buildStatChip('${reserveItems.where((i) => !i.vinConfirmed || i.vin.isEmpty).length} Non confirmés', AppColors.warningBg, AppColors.warning)),
                ],
              ),
            ),

            // Search & Filters
            Column(
              children: [
                PSSearchBar(
                  controller: _searchCtrl,
                  hint: 'Rechercher un VIN, modèle ou employé...',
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
                      _buildFilterChip(1, 'Capturé'),
                      const SizedBox(width: 8),
                      _buildFilterChip(2, 'Matchés'),
                      const SizedBox(width: 8),
                      _buildFilterChip(3, 'Fait'),
                      const SizedBox(width: 8),
                      _buildFilterChip(4, '⚠ À vérifier'),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),

            // List
            Expanded(
              child: filtered.isEmpty
                  ? const Center(
                      child: PSEmptyState(
                        icon: LucideIcons.archive,
                        title: 'Aucun véhicule en réserve',
                        subtitle: 'Aucun véhicule ne correspond à votre filtre ou recherche',
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      itemCount: filtered.length,
                      separatorBuilder: (context, index) => const SizedBox(height: AppSpacing.base),
                      itemBuilder: (context, index) {
                        final item = filtered[index];
                        return _ReserveCard(item: item, searchQuery: _searchCtrl.text);
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatChip(String label, Color bg, Color text) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
      child: Text(label, textAlign: TextAlign.center, style: AppTypography.labelSmall.copyWith(color: text)),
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

class _ReserveCard extends StatelessWidget {
  const _ReserveCard({required this.item, this.searchQuery = ''});
  final ReserveItem item;
  final String searchQuery;

  Vehicle _getOrCreateVehicle() {
    VehicleStatus status = VehicleStatus.enAttente;
    if (item.status == 'captured') {
      status = VehicleStatus.capture;
    } else if (item.status == 'matched') {
      status = VehicleStatus.trouve;
    } else if (item.status == 'done') {
      status = VehicleStatus.fait;
    }

    return Vehicle(
      id: item.id,
      vin: item.vin,
      model: item.model ?? 'Inconnu',
      type: VehicleType.ancienne,
      status: status,
      categoryId: item.categoryId,
      foundByName: item.employeeName,
      foundTime: item.timestamp.toString(),
      vesselId: '',
    );
  }

  @override
  Widget build(BuildContext context) {
    final isMatched = item.status == 'matched';
    final statusStr = item.status == 'done'
        ? 'done'
        : item.status == 'matched'
            ? 'matched'
            : 'captured';

    return PSCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          VehicleListRow(
            vin: item.vin,
            model: item.model,
            status: statusStr,
            memberName: item.employeeName,
            query: searchQuery,
            onTap: () => VehicleDetailSheet.show(
              context,
              vehicle: _getOrCreateVehicle(),
              reservePhotoUrls: item.photoUrls,
            ),
          ),
          if (isMatched && item.linkedVesselName != null) ...[
            const SizedBox(height: AppSpacing.sm),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.accentSubtle,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(LucideIcons.cornerDownRight, size: 14, color: AppColors.accent),
                  const SizedBox(width: 4),
                  Text('Lié à : ${item.linkedVesselName}', style: AppTypography.labelSmall.copyWith(color: AppColors.accent)),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
