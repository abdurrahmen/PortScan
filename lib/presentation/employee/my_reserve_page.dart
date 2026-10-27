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
  bool _isSelectionMode = false;
  final Set<String> _selectedIds = {};
  bool _isProcessingBatch = false;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _toggleSelection(String id) {
    setState(() {
      if (_selectedIds.contains(id)) {
        _selectedIds.remove(id);
        if (_selectedIds.isEmpty) _isSelectionMode = false;
      } else {
        _selectedIds.add(id);
        _isSelectionMode = true;
      }
    });
  }

  Future<void> _batchMarkDone() async {
    if (_selectedIds.isEmpty || _isProcessingBatch) return;
    final repo = ref.read(reserveRepositoryProvider);
    if (repo == null) return;
    setState(() => _isProcessingBatch = true);
    try {
      await repo.batchUpdateStatus(_selectedIds.toList(), 'done');
      ref.invalidate(reserveItemsStreamProvider);
      setState(() {
        _selectedIds.clear();
        _isSelectionMode = false;
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Éléments marqués comme faits ✓'), backgroundColor: AppColors.success),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur: $e'), backgroundColor: AppColors.error),
        );
      }
    } finally {
      if (mounted) setState(() => _isProcessingBatch = false);
    }
  }

  Future<void> _batchDelete() async {
    if (_selectedIds.isEmpty || _isProcessingBatch) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Supprimer les éléments sélectionnés ?'),
        content: Text('Voulez-vous vraiment supprimer ${_selectedIds.length} élément(s) de la réserve ?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    final repo = ref.read(reserveRepositoryProvider);
    if (repo == null) return;
    setState(() => _isProcessingBatch = true);
    try {
      await repo.batchDelete(_selectedIds.toList());
      ref.invalidate(reserveItemsStreamProvider);
      setState(() {
        _selectedIds.clear();
        _isSelectionMode = false;
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Éléments supprimés ✓'), backgroundColor: AppColors.success),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur: $e'), backgroundColor: AppColors.error),
        );
      }
    } finally {
      if (mounted) setState(() => _isProcessingBatch = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);
    final employeeId = session?.memberId ?? '';
    final reserveAsync = ref.watch(reserveItemsStreamProvider);
    final query = _searchCtrl.text.toLowerCase();

    return reserveAsync.when(
      loading: () => const Scaffold(
        backgroundColor: AppColors.background,
        body: Center(child: PSLoadingState(message: 'Chargement de la réserve...')),
      ),
      error: (err, _) => Scaffold(
        backgroundColor: AppColors.background,
        body: Center(
          child: PSErrorState(
            message: err.toString(),
            onRetry: () => ref.refresh(reserveItemsStreamProvider),
          ),
        ),
      ),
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
      appBar: PSAppBar(
        title: _isSelectionMode ? '${_selectedIds.length} sélectionné(s)' : 'Ma réserve',
        actions: [
          if (_isSelectionMode) ...[
            IconButton(
              icon: Icon(
                _selectedIds.length == filtered.length ? LucideIcons.checkSquare : LucideIcons.square,
                color: Colors.white,
              ),
              onPressed: () {
                setState(() {
                  if (_selectedIds.length == filtered.length) {
                    _selectedIds.clear();
                    _isSelectionMode = false;
                  } else {
                    _selectedIds.addAll(filtered.map((e) => e.id));
                  }
                });
              },
            ),
            IconButton(
              icon: const Icon(LucideIcons.x, color: Colors.white),
              onPressed: () {
                setState(() {
                  _selectedIds.clear();
                  _isSelectionMode = false;
                });
              },
            ),
          ] else ...[
            if (filtered.isNotEmpty)
              IconButton(
                icon: const Icon(LucideIcons.checkSquare),
                tooltip: 'Sélection multiple',
                onPressed: () => setState(() => _isSelectionMode = true),
              ),
            const SyncStatusPill(),
          ],
        ],
      ),
      bottomNavigationBar: _isSelectionMode && _selectedIds.isNotEmpty
          ? Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: const BoxDecoration(
                color: Colors.white,
                boxShadow: [BoxShadow(color: Colors.black12, blurRadius: 8, offset: Offset(0, -2))],
              ),
              child: SafeArea(
                child: Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.success,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        icon: const Icon(LucideIcons.checkCheck, size: 18),
                        label: const Text('Marquer fait'),
                        onPressed: _isProcessingBatch ? null : _batchMarkDone,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.error,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        icon: const Icon(LucideIcons.trash2, size: 18),
                        label: const Text('Supprimer'),
                        onPressed: _isProcessingBatch ? null : _batchDelete,
                      ),
                    ),
                  ],
                ),
              ),
            )
          : null,
      body: ResponsiveContent(
        maxWidth: 1000,
        child: Column(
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
                        children: const [
                          Padding(
                            padding: EdgeInsets.symmetric(vertical: AppSpacing.xxl),
                            child: Center(
                              child: PSEmptyState(
                                icon: LucideIcons.archive,
                                title: 'Aucun élément',
                                subtitle: 'Aucun véhicule dans votre réserve pour ce filtre.',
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
                          final isSelected = _selectedIds.contains(item.id);
                          return _EmployeeReserveCard(
                            item: item,
                            isSelectionMode: _isSelectionMode,
                            isSelected: isSelected,
                            onToggleSelect: () => _toggleSelection(item.id),
                          );
                        },
                      ),
              ),
            ),
          ],
        ),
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
  const _EmployeeReserveCard({
    required this.item,
    this.isSelectionMode = false,
    this.isSelected = false,
    this.onToggleSelect,
  });

  final ReserveItem item;
  final bool isSelectionMode;
  final bool isSelected;
  final VoidCallback? onToggleSelect;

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

    return GestureDetector(
      onLongPress: onToggleSelect,
      child: PSCard(
        backgroundColor: isSelected
            ? AppColors.primaryLight
            : (isMatched ? AppColors.successBg : AppColors.surface),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (isSelectionMode) ...[
                  Checkbox(
                    value: isSelected,
                    onChanged: (_) => onToggleSelect?.call(),
                    activeColor: AppColors.primary,
                  ),
                  const SizedBox(width: 4),
                ],
                Expanded(
                  child: VehicleListRow(
                    vin: item.vin,
                    model: item.model,
                    status: statusStr,
                    memberName: item.employeeName,
                    photoCount: item.photoUrls.length,
                    onTap: isSelectionMode
                        ? () => onToggleSelect?.call()
                        : () => VehicleDetailSheet.show(
                              context,
                              vehicle: _getOrCreateVehicle(),
                              reservePhotoUrls: item.photoUrls,
                            ),
                  ),
                ),
              ],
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
    ),
    );
  }

  static Widget _buildPhotoThumb(String url) {
    return CachedPhotoThumbnail(url: url, width: 40, height: 40, borderRadius: 6);
  }
}
