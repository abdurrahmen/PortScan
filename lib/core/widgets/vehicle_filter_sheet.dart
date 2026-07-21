import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../theme/app_colors.dart';
import '../theme/app_typography.dart';
import 'ps_button.dart';

/// Data class holding all filter selections.
class VehicleFilters {
  final int statusIndex; // 0=Tous, 1=En attente, 2=Trouvés, 3=Faits
  final String? vesselId;
  final String? categoryId;
  final String? transitaire; // null=all, 'NON_ASSIGNE' for unassigned

  const VehicleFilters({
    this.statusIndex = 0,
    this.vesselId,
    this.categoryId,
    this.transitaire,
  });

  VehicleFilters copyWith({
    int? statusIndex,
    String? Function()? vesselId,
    String? Function()? categoryId,
    String? Function()? transitaire,
  }) {
    return VehicleFilters(
      statusIndex: statusIndex ?? this.statusIndex,
      vesselId: vesselId != null ? vesselId() : this.vesselId,
      categoryId: categoryId != null ? categoryId() : this.categoryId,
      transitaire: transitaire != null ? transitaire() : this.transitaire,
    );
  }

  int get activeCount {
    int count = 0;
    if (statusIndex != 0) count++;
    if (vesselId != null) count++;
    if (categoryId != null) count++;
    if (transitaire != null) count++;
    return count;
  }

  List<ActiveFilter> activeFilterLabels({
    required Map<String, String> vesselNames,
    required Map<String, String> categoryNames,
  }) {
    final list = <ActiveFilter>[];
    if (statusIndex == 1) list.add(ActiveFilter('En attente', 'status'));
    if (statusIndex == 2) list.add(ActiveFilter('Trouvés', 'status'));
    if (statusIndex == 3) list.add(ActiveFilter('Faits', 'status'));
    if (vesselId != null) {
      list.add(ActiveFilter(vesselNames[vesselId] ?? 'Navire', 'vessel'));
    }
    if (categoryId != null) {
      list.add(ActiveFilter(categoryNames[categoryId] ?? 'Catégorie', 'category'));
    }
    if (transitaire != null) {
      list.add(ActiveFilter(
        transitaire == 'NON_ASSIGNE' ? 'Non assigné' : transitaire!,
        'transitaire',
      ));
    }
    return list;
  }
}

class ActiveFilter {
  final String label;
  final String key;
  const ActiveFilter(this.label, this.key);
}

/// Bottom sheet with four filter sections: Statut, Navire, Catégorie, Transitaire.
class VehicleFilterSheet extends StatefulWidget {
  final VehicleFilters current;
  final List<VesselOption> vessels;
  final List<CategoryOption> categories;
  final List<String> transitaires;
  final bool hasUnassignedTransitaire;

  const VehicleFilterSheet({
    super.key,
    required this.current,
    required this.vessels,
    required this.categories,
    required this.transitaires,
    required this.hasUnassignedTransitaire,
  });

  static Future<VehicleFilters?> show(
    BuildContext context, {
    required VehicleFilters current,
    required List<VesselOption> vessels,
    required List<CategoryOption> categories,
    required List<String> transitaires,
    required bool hasUnassignedTransitaire,
  }) {
    return showModalBottomSheet<VehicleFilters>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) => VehicleFilterSheet(
        current: current,
        vessels: vessels,
        categories: categories,
        transitaires: transitaires,
        hasUnassignedTransitaire: hasUnassignedTransitaire,
      ),
    );
  }

  @override
  State<VehicleFilterSheet> createState() => _VehicleFilterSheetState();
}

class _VehicleFilterSheetState extends State<VehicleFilterSheet> {
  late int _statusIndex;
  late String? _vesselId;
  late String? _categoryId;
  late String? _transitaire;

  @override
  void initState() {
    super.initState();
    _statusIndex = widget.current.statusIndex;
    _vesselId = widget.current.vesselId;
    _categoryId = widget.current.categoryId;
    _transitaire = widget.current.transitaire;
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.75,
      maxChildSize: 0.9,
      expand: false,
      builder: (context, scrollController) {
        return ListView(
          controller: scrollController,
          padding: const EdgeInsets.all(20),
          children: [
            // Handle
            Center(
              child: Container(
                width: 32,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Text('Filtres', style: AppTypography.heading20),
            const SizedBox(height: 20),

            // ── Statut ──
            _SectionTitle(title: 'STATUT'),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _FilterChip(label: 'Tous', isActive: _statusIndex == 0, onTap: () => setState(() => _statusIndex = 0)),
                _FilterChip(label: 'En attente', isActive: _statusIndex == 1, onTap: () => setState(() => _statusIndex = 1)),
                _FilterChip(label: 'Trouvés', isActive: _statusIndex == 2, onTap: () => setState(() => _statusIndex = 2)),
                _FilterChip(label: 'Faits', isActive: _statusIndex == 3, onTap: () => setState(() => _statusIndex = 3)),
              ],
            ),
            const SizedBox(height: 20),

            // ── Navire ──
            _SectionTitle(title: 'NAVIRE'),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _FilterChip(
                  label: 'Tous les navires',
                  isActive: _vesselId == null,
                  onTap: () => setState(() => _vesselId = null),
                ),
                ...widget.vessels.map((v) => _FilterChip(
                  label: v.name,
                  isActive: _vesselId == v.id,
                  onTap: () => setState(() => _vesselId = _vesselId == v.id ? null : v.id),
                )),
              ],
            ),
            const SizedBox(height: 20),

            // ── Catégorie ──
            _SectionTitle(title: 'CATÉGORIE'),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _FilterChip(
                  label: 'Toutes',
                  isActive: _categoryId == null,
                  onTap: () => setState(() => _categoryId = null),
                ),
                ...widget.categories.map((c) => _FilterChip(
                  label: c.name,
                  isActive: _categoryId == c.id,
                  onTap: () => setState(() => _categoryId = _categoryId == c.id ? null : c.id),
                )),
              ],
            ),
            const SizedBox(height: 20),

            // ── Transitaire ──
            _SectionTitle(title: 'TRANSITAIRE'),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _FilterChip(
                  label: 'Tous',
                  isActive: _transitaire == null,
                  onTap: () => setState(() => _transitaire = null),
                ),
                ...widget.transitaires.map((t) => _FilterChip(
                  label: t.length > 18 ? '${t.substring(0, 16)}…' : t,
                  isActive: _transitaire == t,
                  onTap: () => setState(() => _transitaire = _transitaire == t ? null : t),
                )),
                if (widget.hasUnassignedTransitaire)
                  _FilterChip(
                    label: 'Non assigné',
                    isActive: _transitaire == 'NON_ASSIGNE',
                    onTap: () => setState(() => _transitaire = _transitaire == 'NON_ASSIGNE' ? null : 'NON_ASSIGNE'),
                  ),
              ],
            ),
            const SizedBox(height: 24),

            // ── Action buttons ──
            Row(
              children: [
                Expanded(
                  child: PSButton(
                    label: 'Réinitialiser',
                    variant: PSButtonVariant.secondary,
                    onPressed: () {
                      Navigator.of(context).pop(const VehicleFilters());
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: PSButton(
                    label: 'Appliquer',
                    onPressed: () {
                      Navigator.of(context).pop(VehicleFilters(
                        statusIndex: _statusIndex,
                        vesselId: _vesselId,
                        categoryId: _categoryId,
                        transitaire: _transitaire,
                      ));
                    },
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String title;
  const _SectionTitle({required this.title});
  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: AppTypography.sectionHeader.copyWith(
        color: AppColors.textSecondary,
        letterSpacing: 1.0,
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  final String label;
  final bool isActive;
  final VoidCallback onTap;
  const _FilterChip({required this.label, required this.isActive, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: isActive ? AppColors.primaryLight : AppColors.surface,
          border: Border.all(color: isActive ? AppColors.primary : AppColors.border),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          style: AppTypography.body13.copyWith(
            color: isActive ? AppColors.primary : AppColors.textPrimary,
            fontWeight: isActive ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
      ),
    );
  }
}

/// Lightweight option classes for filter sheet
class VesselOption {
  final String id;
  final String name;
  const VesselOption(this.id, this.name);
}

class CategoryOption {
  final String id;
  final String name;
  const CategoryOption(this.id, this.name);
}
