import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../theme/app_colors.dart';
import '../theme/app_typography.dart';
import '../responsive/responsive_layout.dart';
import 'ps_button.dart';

/// Data class holding all filter selections.
class VehicleFilters {
  final Set<int> statuses; // 1=En attente, 2=Trouvés, 3=Faits
  final Set<String> vesselIds;
  final Set<String> categoryIds;
  final Set<String> transitaires; // contains 'NON_ASSIGNE' for unassigned

  const VehicleFilters({
    this.statuses = const {},
    this.vesselIds = const {},
    this.categoryIds = const {},
    this.transitaires = const {},
  });

  VehicleFilters copyWith({
    Set<int>? statuses,
    Set<String>? vesselIds,
    Set<String>? categoryIds,
    Set<String>? transitaires,
  }) {
    return VehicleFilters(
      statuses: statuses ?? this.statuses,
      vesselIds: vesselIds ?? this.vesselIds,
      categoryIds: categoryIds ?? this.categoryIds,
      transitaires: transitaires ?? this.transitaires,
    );
  }

  int get activeCount {
    return statuses.length + vesselIds.length + categoryIds.length + transitaires.length;
  }

  List<ActiveFilter> activeFilterLabels({
    required Map<String, String> vesselNames,
    required Map<String, String> categoryNames,
  }) {
    final list = <ActiveFilter>[];
    for (final st in statuses) {
      if (st == 1) list.add(ActiveFilter('En attente', 'status_$st'));
      if (st == 2) list.add(ActiveFilter('Trouvés', 'status_$st'));
      if (st == 3) list.add(ActiveFilter('Faits', 'status_$st'));
    }
    for (final vId in vesselIds) {
      list.add(ActiveFilter(vesselNames[vId] ?? 'Navire', 'vessel_$vId'));
    }
    for (final cId in categoryIds) {
      list.add(ActiveFilter(categoryNames[cId] ?? 'Catégorie', 'category_$cId'));
    }
    for (final t in transitaires) {
      list.add(ActiveFilter(
        t == 'NON_ASSIGNE' ? 'Non assigné' : t,
        'transitaire_$t',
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
      constraints: const BoxConstraints(maxWidth: AppBreakpoints.sheetMaxWidth),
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
  late Set<int> _statuses;
  late Set<String> _vesselIds;
  late Set<String> _categoryIds;
  late Set<String> _transitaires;
  final _searchCtrl = TextEditingController();
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _statuses = Set.from(widget.current.statuses);
    _vesselIds = Set.from(widget.current.vesselIds);
    _categoryIds = Set.from(widget.current.categoryIds);
    _transitaires = Set.from(widget.current.transitaires);
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final filteredVessels = _searchQuery.isEmpty
        ? widget.vessels
        : widget.vessels.where((v) => v.name.toLowerCase().contains(_searchQuery)).toList();
    final filteredCategories = _searchQuery.isEmpty
        ? widget.categories
        : widget.categories.where((c) => c.name.toLowerCase().contains(_searchQuery)).toList();
    final filteredTransitaires = _searchQuery.isEmpty
        ? widget.transitaires
        : widget.transitaires.where((t) => t.toLowerCase().contains(_searchQuery)).toList();

    return DraggableScrollableSheet(
      initialChildSize: 0.75,
      maxChildSize: 0.9,
      expand: false,
      builder: (context, scrollController) {
        return Column(
          children: [
            // Handle
            const SizedBox(height: 12),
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
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Filtres', style: AppTypography.heading20),
                  TextButton(
                    onPressed: () {
                      setState(() {
                        _statuses.clear();
                        _vesselIds.clear();
                        _categoryIds.clear();
                        _transitaires.clear();
                      });
                    },
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.primary,
                    ),
                    child: const Text('Tout effacer'),
                  ),
                ],
              ),
            ),
            // Search filter field
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              child: Container(
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.border),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  children: [
                    const Icon(LucideIcons.search, size: 16, color: AppColors.textMuted),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _searchCtrl,
                        decoration: const InputDecoration(
                          hintText: 'Filtrer les navires, transitaires...',
                          border: InputBorder.none,
                          isDense: true,
                          contentPadding: EdgeInsets.symmetric(vertical: 10),
                        ),
                        onChanged: (v) => setState(() => _searchQuery = v.trim().toLowerCase()),
                      ),
                    ),
                    if (_searchQuery.isNotEmpty)
                      GestureDetector(
                        onTap: () {
                          _searchCtrl.clear();
                          setState(() => _searchQuery = '');
                        },
                        child: const Icon(LucideIcons.x, size: 16, color: AppColors.textMuted),
                      ),
                  ],
                ),
              ),
            ),
            const Divider(height: 1),

            // Scrollable filter contents
            Expanded(
              child: ListView(
                controller: scrollController,
                padding: const EdgeInsets.all(20),
                children: [
                  // ── Statut ──
                  const _SectionTitle(title: 'STATUT'),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _FilterChip(
                        label: 'En attente',
                        isActive: _statuses.contains(1),
                        onTap: () => setState(() {
                          if (_statuses.contains(1)) {
                            _statuses.remove(1);
                          } else {
                            _statuses.add(1);
                          }
                        }),
                      ),
                      _FilterChip(
                        label: 'Trouvés',
                        isActive: _statuses.contains(2),
                        onTap: () => setState(() {
                          if (_statuses.contains(2)) {
                            _statuses.remove(2);
                          } else {
                            _statuses.add(2);
                          }
                        }),
                      ),
                      _FilterChip(
                        label: 'Faits',
                        isActive: _statuses.contains(3),
                        onTap: () => setState(() {
                          if (_statuses.contains(3)) {
                            _statuses.remove(3);
                          } else {
                            _statuses.add(3);
                          }
                        }),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // ── Navires ──
                  if (filteredVessels.isNotEmpty) ...[
                    const _SectionTitle(title: 'NAVIRES'),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: filteredVessels.map((v) => _FilterChip(
                            label: v.name,
                            isActive: _vesselIds.contains(v.id),
                            onTap: () => setState(() {
                              if (_vesselIds.contains(v.id)) {
                                _vesselIds.remove(v.id);
                              } else {
                                _vesselIds.add(v.id);
                              }
                            }),
                          )).toList(),
                    ),
                    const SizedBox(height: 20),
                  ],

                  // ── Catégories ──
                  if (filteredCategories.isNotEmpty) ...[
                    const _SectionTitle(title: 'CATÉGORIES'),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: filteredCategories.map((c) => _FilterChip(
                            label: c.name,
                            isActive: _categoryIds.contains(c.id),
                            onTap: () => setState(() {
                              if (_categoryIds.contains(c.id)) {
                                _categoryIds.remove(c.id);
                              } else {
                                _categoryIds.add(c.id);
                              }
                            }),
                          )).toList(),
                    ),
                    const SizedBox(height: 20),
                  ],

                  // ── Transitaire ──
                  if (filteredTransitaires.isNotEmpty || widget.hasUnassignedTransitaire) ...[
                    const _SectionTitle(title: 'TRANSITAIRE'),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ...filteredTransitaires.map((t) => _FilterChip(
                              label: t.length > 18 ? '${t.substring(0, 16)}…' : t,
                              isActive: _transitaires.contains(t),
                              onTap: () => setState(() {
                                if (_transitaires.contains(t)) {
                                  _transitaires.remove(t);
                                } else {
                                  _transitaires.add(t);
                                }
                              }),
                            )),
                        if (widget.hasUnassignedTransitaire)
                          _FilterChip(
                            label: 'Non assigné',
                            isActive: _transitaires.contains('NON_ASSIGNE'),
                            onTap: () => setState(() {
                              if (_transitaires.contains('NON_ASSIGNE')) {
                                _transitaires.remove('NON_ASSIGNE');
                              } else {
                                _transitaires.add('NON_ASSIGNE');
                              }
                            }),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),

            // Sticky Bottom Bar
            const Divider(height: 1),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              color: Colors.white,
              child: SafeArea(
                child: Row(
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
                            statuses: _statuses,
                            vesselIds: _vesselIds,
                            categoryIds: _categoryIds,
                            transitaires: _transitaires,
                          ));
                        },
                      ),
                    ),
                  ],
                ),
              ),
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
