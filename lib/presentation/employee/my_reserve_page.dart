import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/ps_app_bar.dart';
import '../../core/widgets/ps_card.dart';
import '../../core/widgets/ps_chip.dart';
import '../../core/widgets/ps_input.dart';
import '../../core/widgets/vehicle_detail_sheet.dart';
import '../../core/widgets/vehicle_list_row.dart';
import '../../data/models.dart';
import '../../core/services/session_service.dart';
import '../../data/repositories/reserve_repository.dart';
import '../../core/widgets/sync_status_pill.dart';
import '../../core/utils/photo_cache.dart';
import '../../core/widgets/photo_gallery_viewer.dart';

class MyReservePage extends ConsumerStatefulWidget {
  const MyReservePage({super.key});

  @override
  ConsumerState<MyReservePage> createState() => _MyReservePageState();
}

class _MyReservePageState extends ConsumerState<MyReservePage> {
  final _searchCtrl = TextEditingController();
  int _statusFilter = 0; // 0: Tous, 1: Capturé, 2: Matchés, 3: Fait, 4: À vérifier

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);
    final employeeId = session?.memberId ?? '';
    final reserveAsync = ref.watch(reserveItemsStreamProvider);
    final query = _searchCtrl.text.toLowerCase();

    return reserveAsync.when(
      loading: () => const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (err, _) => Scaffold(body: Center(child: Text('Erreur: $err'))),
      data: (allItems) {
        List<ReserveItem> filtered = employeeId.isEmpty
            ? allItems
            : allItems.where((i) => i.employeeId == employeeId).toList();
        if (_statusFilter == 1) filtered = filtered.where((i) => i.status == 'captured').toList();
        if (_statusFilter == 2) filtered = filtered.where((i) => i.status == 'matched').toList();
        if (_statusFilter == 3) filtered = filtered.where((i) => i.status == 'done').toList();
        if (_statusFilter == 4) filtered = filtered.where((i) => !i.vinConfirmed || i.vin.isEmpty).toList();
        if (query.isNotEmpty) {
          filtered = filtered.where((i) =>
            i.vin.toLowerCase().contains(query) ||
            (i.model?.toLowerCase().contains(query) ?? false)
          ).toList();
        }
        return _buildBody(context, filtered);
      },
    );
  }

  Widget _buildBody(BuildContext context, List<ReserveItem> filtered) {

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: const PSAppBar(
        title: 'Ma réserve',
        actions: [
          SyncStatusPill(),
        ],
      ),
      body: Column(
        children: [
          // Filters
          Padding(
            padding: const EdgeInsets.all(AppSpacing.base),
            child: Column(
              children: [
                PSSearchBar(
                  controller: _searchCtrl,
                  hint: 'Rechercher dans ma réserve...',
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
          ),
          const Divider(),

          // List
          Expanded(
            child: RefreshIndicator(
              onRefresh: () async {
                ref.invalidate(reserveItemsStreamProvider);
              },
              child: filtered.isEmpty
                  ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        SizedBox(
                          height: MediaQuery.of(context).size.height * 0.4,
                          child: Center(
                            child: Text(
                              'Aucun élément dans la réserve',
                              style: AppTypography.body14.copyWith(color: AppColors.textSecondary),
                            ),
                          ),
                        ),
                      ],
                    )
                  : ListView.separated(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.all(AppSpacing.base),
                      itemCount: filtered.length,
                      separatorBuilder: (context, index) => const SizedBox(height: AppSpacing.base),
                      itemBuilder: (context, index) {
                        final item = filtered[index];
                        return _EmployeeReserveCard(item: item);
                      },
                    ),
            ),
          ),
        ],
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

class _EmployeeReserveCard extends StatelessWidget {
  const _EmployeeReserveCard({required this.item});
  final ReserveItem item;

  Vehicle _getOrCreateVehicle() {
    VehicleStatus status = VehicleStatus.enAttente;
    if (item.status == 'captured') status = VehicleStatus.capture;
    else if (item.status == 'matched') status = VehicleStatus.trouve;
    else if (item.status == 'done') status = VehicleStatus.fait;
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
      backgroundColor: isMatched ? AppColors.successBg : AppColors.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          VehicleListRow(
            vin: item.vin,
            model: item.model,
            status: statusStr,
            memberName: item.employeeName,
            onTap: () => VehicleDetailSheet.show(
              context,
              vehicle: _getOrCreateVehicle(),
              reservePhotoUrls: item.photoUrls,
            ),
          ),
          if (item.photoUrls.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            SizedBox(
              height: 40,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: item.photoUrls.length > 6 ? 6 : item.photoUrls.length,
                separatorBuilder: (_, __) => const SizedBox(width: 6),
                itemBuilder: (context, i) {
                  final url = item.photoUrls[i];
                  return GestureDetector(
                    onTap: () => PhotoGalleryViewer.show(
                      context,
                      photoUrls: item.photoUrls,
                      initialIndex: i,
                      title: item.model ?? item.vin,
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: SizedBox(
                        width: 40,
                        height: 40,
                        child: _buildPhotoThumb(url),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
          if (isMatched) ...[
            const SizedBox(height: AppSpacing.sm),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(color: AppColors.success, borderRadius: BorderRadius.circular(6)),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(LucideIcons.checkCheck, size: 14, color: Colors.white),
                  const SizedBox(width: 4),
                  Text('Correspondance trouvée !', style: AppTypography.labelSmall.copyWith(color: Colors.white)),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  static Widget _buildPhotoThumb(String url) {
    return CachedPhotoThumbnail(url: url, width: 40, height: 40, borderRadius: 6);
  }
}
