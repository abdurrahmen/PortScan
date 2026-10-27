import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/responsive/responsive_layout.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/ps_card.dart';
import '../../core/widgets/ps_empty_state.dart';
import '../../core/widgets/ps_progress.dart';
import '../../core/services/session_service.dart';
import '../../data/repositories/member_repository.dart';
import '../../data/models.dart';

final selectProfileCompanyProvider = FutureProvider<String>((ref) async {
  final session = ref.watch(sessionProvider);
  if (session == null || session.companyId.isEmpty) return 'Entreprise';
  
  try {
    final supabase = Supabase.instance.client;
    final res = await supabase
        .from('companies')
        .select('name')
        .eq('id', session.companyId)
        .maybeSingle();
    return res?['name'] as String? ?? 'Entreprise';
  } catch (_) {
    return 'PortScan';
  }
});

final selectProfileMembersProvider = FutureProvider<List<Member>>((ref) async {
  final session = ref.watch(sessionProvider);
  if (session == null || session.companyId.isEmpty) return [];
  final repo = ref.watch(memberRepositoryProvider);
  if (repo == null) return [];
  return repo.getMembers();
});

/// A5 — Select Profile: grid of member cards.
class SelectProfilePage extends ConsumerWidget {
  const SelectProfilePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final companyAsync = ref.watch(selectProfileCompanyProvider);
    final membersAsync = ref.watch(membersStreamProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: ResponsiveContent(
          maxWidth: 680,
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: AppSpacing.xl),
              companyAsync.when(
                data: (name) => Text(
                  name,
                  style: AppTypography.heading24.copyWith(color: AppColors.textPrimary),
                  textAlign: TextAlign.center,
                ),
                error: (e, __) => Text(
                  'PortScan',
                  style: AppTypography.heading24.copyWith(color: AppColors.textPrimary),
                  textAlign: TextAlign.center,
                ),
                loading: () => const Center(
                  child: SizedBox(
                    height: 24,
                    width: 24,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Center(
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    onTap: () async {
                      await ref.read(sessionProvider.notifier).logout();
                      if (context.mounted) {
                        Navigator.of(context).pushReplacementNamed('/welcome');
                      }
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.xs),
                      child: Text(
                        'Changer d\'entreprise',
                        style: AppTypography.body14.copyWith(
                          color: AppColors.primary,
                          decoration: TextDecoration.underline,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              Text(
                'Qui êtes-vous ?',
                style: AppTypography.heading18.copyWith(color: AppColors.textSecondary),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.xl),
              Expanded(
                child: membersAsync.when(
                  data: (members) {
                    if (members.isEmpty) {
                      return const Center(
                        child: PSEmptyState(
                          icon: LucideIcons.users,
                          title: 'Aucun membre trouvé',
                        ),
                      );
                    }
                    return LayoutBuilder(
                      builder: (context, constraints) {
                        final crossAxisCount = constraints.maxWidth > 500 ? 3 : 2;
                        return GridView.builder(
                          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: crossAxisCount,
                            crossAxisSpacing: AppSpacing.base,
                            mainAxisSpacing: AppSpacing.base,
                            childAspectRatio: 0.95,
                          ),
                          itemCount: members.length,
                          itemBuilder: (context, i) {
                            final member = members[i];
                            return _ProfileCard(member: member, index: i);
                          },
                        );
                      },
                    );
                  },
                  error: (err, _) => Center(
                    child: PSErrorState(
                      message: 'Erreur de chargement: $err',
                      onRetry: () => ref.refresh(membersStreamProvider),
                    ),
                  ),
                  loading: () => const Center(
                    child: PSLoadingState(message: 'Chargement des profils...'),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({required this.member, required this.index});

  final Member member;
  final int index;

  @override
  Widget build(BuildContext context) {
    final bgColor = AppColors.getCategoryBg(member.avatarColorIndex);
    final textColor = AppColors.getCategoryText(member.avatarColorIndex);
    final isBoss = member.role == UserRole.boss;

    return PSCard(
      onTap: () {
        final route = isBoss ? '/boss' : '/employee';
        Navigator.of(context).pushReplacementNamed('/pin', arguments: {'member': member, 'nextRoute': route});
      },
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Stack(
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: bgColor,
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: Text(
                    member.initials,
                    style: AppTypography.heading20.copyWith(color: textColor),
                  ),
                ),
              ),
              Positioned(
                right: 0,
                bottom: 0,
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    shape: BoxShape.circle,
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Icon(
                    isBoss ? LucideIcons.crown : LucideIcons.hardHat,
                    size: 12,
                    color: isBoss ? AppColors.warning : AppColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
            child: Text(
              member.name,
              style: AppTypography.label.copyWith(color: AppColors.textPrimary),
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    )
    .animate()
    .fadeIn(duration: 200.ms, delay: (50 * index).ms)
    .slideY(begin: 0.04, end: 0);
  }
}
