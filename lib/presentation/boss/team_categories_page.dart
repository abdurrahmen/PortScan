import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/responsive/responsive_layout.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/ps_app_bar.dart';
import '../../core/widgets/ps_button.dart';
import '../../core/widgets/ps_card.dart';
import '../../core/widgets/ps_chip.dart';
import '../../core/widgets/ps_empty_state.dart';
import '../../core/widgets/ps_input.dart';
import '../../core/widgets/ps_progress.dart';
import '../../data/models.dart';
import '../../data/repositories/category_repository.dart';
import '../../data/repositories/member_repository.dart';

class TeamCategoriesPage extends StatelessWidget {
  const TeamCategoriesPage({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: const PSAppBar(
          title: 'Équipe & Catégories',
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
                  Tab(text: 'Catégories'),
                  Tab(text: 'Équipe'),
                ],
              ),
            ),
            const Expanded(
              child: TabBarView(
                children: [
                  _CategoriesTab(),
                  _TeamTab(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CategoriesTab extends ConsumerStatefulWidget {
  const _CategoriesTab();

  @override
  ConsumerState<_CategoriesTab> createState() => _CategoriesTabState();
}

class _CategoriesTabState extends ConsumerState<_CategoriesTab> {
  void _showCategoryDialog([VehicleCategory? category]) {
    final nameCtrl = TextEditingController(text: category?.name);
    int selectedColor = category?.colorIndex ?? 0;

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppSpacing.radiusModal),
          ),
          title: Text(
            category == null ? 'Nouvelle catégorie' : 'Modifier la catégorie',
            style: AppTypography.heading18,
          ),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AppBreakpoints.dialogMaxWidth),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PSInput(controller: nameCtrl, label: 'Nom de la catégorie', hint: 'ex: Berline, SUV...'),
                const SizedBox(height: AppSpacing.md),
                Text('Couleur', style: AppTypography.label.copyWith(color: AppColors.textSecondary)),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: List.generate(5, (index) {
                    return MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: GestureDetector(
                        onTap: () => setDialogState(() => selectedColor = index),
                        child: Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color: AppColors.getCategoryBg(index),
                            shape: BoxShape.circle,
                            border: selectedColor == index ? Border.all(color: AppColors.primary, width: 2) : null,
                          ),
                        ),
                      ),
                    );
                  }),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
            PSButton(
              label: 'Enregistrer',
              isSmall: true,
              onPressed: () async {
                final name = nameCtrl.text.trim();
                if (name.isEmpty) return;
                final repo = ref.read(categoryRepositoryProvider);
                if (repo == null) return;
                try {
                  if (category == null) {
                    await repo.addCategory(name, selectedColor, []);
                  } else {
                    await repo.updateCategory(category.id, name, selectedColor);
                  }
                  ref.invalidate(categoriesProvider);
                  if (context.mounted) Navigator.pop(context);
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
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final categoriesAsync = ref.watch(categoriesProvider);

    return ResponsiveContent(
      maxWidth: 1000,
      child: categoriesAsync.when(
        loading: () => const Center(
          child: PSLoadingState(message: 'Chargement des catégories...'),
        ),
        error: (err, _) => Center(
          child: PSErrorState(
            message: err.toString(),
            onRetry: () => ref.refresh(categoriesProvider),
          ),
        ),
        data: (categories) {
          final totalCount = categories.isEmpty ? 2 : categories.length + 1;
          return ListView.builder(
            padding: EdgeInsets.zero,
            itemCount: totalCount,
            itemBuilder: (context, index) {
              if (index == 0) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.xl),
                  child: PSButton(
                    label: 'Nouvelle catégorie',
                    icon: LucideIcons.plus,
                    onPressed: () => _showCategoryDialog(),
                  ),
                );
              }
              if (categories.isEmpty) {
                return const Padding(
                  padding: EdgeInsets.symmetric(vertical: AppSpacing.xxl),
                  child: PSEmptyState(
                    icon: LucideIcons.tag,
                    title: 'Aucune catégorie',
                    subtitle: 'Créez votre première catégorie pour organiser les véhicules.',
                  ),
                );
              }
              final cat = categories[index - 1];
              return Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.base),
                child: PSCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 16,
                                height: 16,
                                decoration: BoxDecoration(
                                  color: AppColors.getCategoryBg(cat.colorIndex),
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              Text(cat.name, style: AppTypography.heading18.copyWith(color: AppColors.textPrimary)),
                            ],
                          ),
                          IconButton(
                            icon: const Icon(LucideIcons.pencil, size: 18),
                            onPressed: () => _showCategoryDialog(cat),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Text('${cat.vehicleCount} véhicules · ${cat.memberCount} employés',
                          style: AppTypography.body13.copyWith(color: AppColors.textSecondary)),
                      if (cat.keywords.isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.md),
                        Wrap(
                          spacing: 4,
                          runSpacing: 4,
                          children: cat.keywords.map((k) => Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(color: AppColors.background, borderRadius: BorderRadius.circular(4)),
                            child: Text(k, style: AppTypography.mono13.copyWith(color: AppColors.textSecondary)),
                          )).toList(),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _TeamTab extends ConsumerStatefulWidget {
  const _TeamTab();

  @override
  ConsumerState<_TeamTab> createState() => _TeamTabState();
}

class _TeamTabState extends ConsumerState<_TeamTab> {
  void _showAddMemberDialog() {
    final nameCtrl = TextEditingController();
    final pinCtrl = TextEditingController(text: '1234');
    final selectedCatIds = <String>{};

    showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppSpacing.radiusModal),
          ),
          title: Text('Ajouter un membre', style: AppTypography.heading18),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AppBreakpoints.dialogMaxWidth),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  PSInput(controller: nameCtrl, label: 'Nom complet', hint: 'Jean Dupont'),
                  const SizedBox(height: AppSpacing.md),
                  PSInput(controller: pinCtrl, label: 'Code PIN (4 chiffres)', hint: '1234', keyboardType: TextInputType.number, maxLength: 4),
                  const SizedBox(height: AppSpacing.md),
                  Text('Assigner des catégories', style: AppTypography.label.copyWith(color: AppColors.textSecondary)),
                  const SizedBox(height: AppSpacing.sm),
                  Consumer(builder: (ctx, cRef, _) {
                    final cats = cRef.watch(categoriesProvider).valueOrNull ?? [];
                    return Wrap(
                      spacing: 8,
                      children: cats.map((c) => PSChip(
                        label: c.name,
                        variant: PSChipVariant.filter,
                        isActive: selectedCatIds.contains(c.id),
                        onTap: () => setDialogState(() {
                          if (selectedCatIds.contains(c.id)) {
                            selectedCatIds.remove(c.id);
                          } else {
                            selectedCatIds.add(c.id);
                          }
                        }),
                      )).toList(),
                    );
                  }),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
            PSButton(
              label: 'Créer',
              isSmall: true,
              onPressed: () async {
                final name = nameCtrl.text.trim();
                final pin = pinCtrl.text.trim();
                if (name.isEmpty || pin.length != 4) return;
                final repo = ref.read(memberRepositoryProvider);
                if (repo == null) return;
                try {
                  await repo.addMember(
                    name: name,
                    role: UserRole.employee,
                    pin: pin,
                    avatarColorIndex: selectedCatIds.length % 6,
                    categoryIds: selectedCatIds.toList(),
                  );
                  ref.invalidate(membersStreamProvider);
                  ref.invalidate(membersProvider);
                  if (context.mounted) Navigator.pop(context);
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
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final membersAsync = ref.watch(membersStreamProvider);

    return ResponsiveContent(
      maxWidth: 1000,
      child: membersAsync.when(
        loading: () => const Center(
          child: PSLoadingState(message: 'Chargement des membres...'),
        ),
        error: (err, _) => Center(
          child: PSErrorState(
            message: err.toString(),
            onRetry: () => ref.refresh(membersStreamProvider),
          ),
        ),
        data: (members) {
          final totalCount = members.isEmpty ? 2 : members.length + 1;
          return ListView.builder(
            padding: EdgeInsets.zero,
            itemCount: totalCount,
            itemBuilder: (context, index) {
              if (index == 0) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.xl),
                  child: PSButton(
                    label: 'Ajouter un membre',
                    icon: LucideIcons.plus,
                    onPressed: _showAddMemberDialog,
                  ),
                );
              }
              if (members.isEmpty) {
                return const Padding(
                  padding: EdgeInsets.symmetric(vertical: AppSpacing.xxl),
                  child: PSEmptyState(
                    icon: LucideIcons.users,
                    title: 'Aucun membre',
                    subtitle: 'Ajoutez des employés ou gestionnaires à votre équipe.',
                  ),
                );
              }
              final member = members[index - 1];
              return Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.base),
                child: PSCard(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      CircleAvatar(
                        radius: 24,
                        backgroundColor: AppColors.getCategoryBg(member.avatarColorIndex),
                        child: Text(
                          member.initials,
                          style: AppTypography.heading18.copyWith(
                            color: AppColors.getCategoryText(member.avatarColorIndex),
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(member.name, style: AppTypography.heading18.copyWith(color: AppColors.textPrimary)),
                                const SizedBox(width: AppSpacing.sm),
                                if (member.role == UserRole.boss)
                                  const Icon(LucideIcons.crown, size: 16, color: AppColors.warning),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            Consumer(builder: (ctx, cRef, _) {
                              final cats = cRef.watch(categoriesProvider).valueOrNull ?? [];
                              return Wrap(
                                spacing: 4,
                                runSpacing: 4,
                                children: member.categoryIds.map((id) {
                                  final cat = cats.firstWhere((c) => c.id == id, orElse: () => VehicleCategory(id: id, name: id, colorIndex: 0, keywords: []));
                                  return PSChip(label: cat.name, variant: PSChipVariant.category, categoryIndex: cat.colorIndex);
                                }).toList(),
                              );
                            }),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          // Boss cannot be deactivated — hide the switch for boss members
                          if (member.role != UserRole.boss)
                            Switch(
                              value: true,
                              onChanged: (v) async {
                                if (!v) {
                                  // Require confirmation before deactivating an employee
                                  final confirmed = await showDialog<bool>(
                                    context: context,
                                    builder: (ctx) => AlertDialog(
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(AppSpacing.radiusModal),
                                      ),
                                      title: const Text('Désactiver ce membre ?'),
                                      content: Text(
                                          '${member.name} ne pourra plus se connecter à l\'application. Vous pourrez le réactiver ultérieurement.'),
                                      actions: [
                                        TextButton(
                                            onPressed: () => Navigator.pop(ctx, false),
                                            child: const Text('Annuler')),
                                        TextButton(
                                          onPressed: () => Navigator.pop(ctx, true),
                                          style: TextButton.styleFrom(
                                              foregroundColor: AppColors.error),
                                          child: const Text('Désactiver'),
                                        ),
                                      ],
                                    ),
                                  );
                                  if (confirmed != true) return;

                                  final repo = ref.read(memberRepositoryProvider);
                                  if (repo == null) return;
                                  try {
                                    await repo.setMemberActive(member.id, false);
                                    ref.invalidate(membersProvider);
                                    ref.invalidate(membersStreamProvider);
                                  } catch (e) {
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(
                                            content: Text(e.toString()),
                                            backgroundColor: AppColors.error),
                                      );
                                    }
                                  }
                                }
                              },
                            ),
                          const SizedBox(height: AppSpacing.sm),
                          Row(
                            children: [
                              const Icon(LucideIcons.trendingUp, size: 14, color: AppColors.success),
                              const SizedBox(width: 4),
                              Text('${member.weekCount}/sem', style: AppTypography.labelSmall.copyWith(color: AppColors.textSecondary)),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}


