import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';

const _kOnboardingDoneKey = 'employee_onboarding_done_v1';

// ─── Provider ────────────────────────────────────────────────────────────────

final onboardingDoneProvider =
    StateNotifierProvider<_OnboardingNotifier, AsyncValue<bool>>(
  (ref) => _OnboardingNotifier(),
);

class _OnboardingNotifier extends StateNotifier<AsyncValue<bool>> {
  _OnboardingNotifier() : super(const AsyncValue.loading()) {
    _load();
  }

  static const _storage = FlutterSecureStorage();

  Future<void> _load() async {
    final done = await _storage.read(key: _kOnboardingDoneKey);
    state = AsyncValue.data(done == 'true');
  }

  Future<void> markDone() async {
    await _storage.write(key: _kOnboardingDoneKey, value: 'true');
    state = const AsyncValue.data(true);
  }
}

// ─── Overlay Widget ──────────────────────────────────────────────────────────

class OnboardingOverlay extends ConsumerWidget {
  final Widget child;

  const OnboardingOverlay({super.key, required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(onboardingDoneProvider);

    return state.when(
      loading: () => child,
      error: (_, __) => child,
      data: (done) {
        if (done) return child;
        return Stack(
          children: [
            child,
            _OnboardingSheet(onDone: () => ref.read(onboardingDoneProvider.notifier).markDone()),
          ],
        );
      },
    );
  }
}

// ─── Onboarding Sheet ────────────────────────────────────────────────────────

class _OnboardingSheet extends StatefulWidget {
  final VoidCallback onDone;
  const _OnboardingSheet({required this.onDone});

  @override
  State<_OnboardingSheet> createState() => _OnboardingSheetState();
}

class _OnboardingSheetState extends State<_OnboardingSheet>
    with SingleTickerProviderStateMixin {
  late final PageController _pageCtrl;
  late final AnimationController _fadeCtrl;
  int _currentPage = 0;

  static const _steps = [
    _OnboardingStep(
      icon: LucideIcons.searchCheck,
      color: Color(0xFF3B82F6),
      title: 'Bienvenue sur PortScan 👋',
      description:
          'PortScan vous aide à localiser, inspecter et gérer les véhicules sur le port. Quelques étapes rapides pour commencer.',
    ),
    _OnboardingStep(
      icon: LucideIcons.search,
      color: Color(0xFF8B5CF6),
      title: 'Rechercher un véhicule',
      description:
          'Utilisez l\'onglet Rechercher pour trouver un véhicule par VIN ou modèle. Filtrez par navire ou statut.',
    ),
    _OnboardingStep(
      icon: LucideIcons.camera,
      color: Color(0xFF10B981),
      title: 'Inspecter & photographier',
      description:
          'Appuyez sur un véhicule en attente → Inspecter. Prenez des photos, confirmez le VIN, et soumettez l\'inspection.',
    ),
    _OnboardingStep(
      icon: LucideIcons.archive,
      color: Color(0xFFF59E0B),
      title: 'Ma Réserve',
      description:
          'Les véhicules capturés en réserve apparaissent ici. Vous pouvez les marquer comme faits ou les supprimer en lot.',
    ),
    _OnboardingStep(
      icon: LucideIcons.history,
      color: Color(0xFFEF4444),
      title: 'Historique & partage',
      description:
          'Retrouvez toutes vos inspections passées dans l\'onglet Historique. Partagez un rapport complet avec photos en un tap.',
    ),
  ];

  @override
  void initState() {
    super.initState();
    _pageCtrl = PageController();
    _fadeCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
      value: 0,
    )..forward();
  }

  @override
  void dispose() {
    _pageCtrl.dispose();
    _fadeCtrl.dispose();
    super.dispose();
  }

  void _next() {
    if (_currentPage < _steps.length - 1) {
      _pageCtrl.nextPage(
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeInOut,
      );
    } else {
      _dismiss();
    }
  }

  void _dismiss() {
    _fadeCtrl.reverse().then((_) => widget.onDone());
  }

  @override
  Widget build(BuildContext context) {
    final step = _steps[_currentPage];

    return FadeTransition(
      opacity: _fadeCtrl,
      child: Material(
        color: Colors.black54,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.base),
            child: Column(
              children: [
                // Skip button
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: _dismiss,
                    child: Text(
                      'Passer',
                      style: AppTypography.body14.copyWith(
                        color: Colors.white70,
                      ),
                    ),
                  ),
                ),

                const Spacer(),

                // Card
                AnimatedBuilder(
                  animation: _pageCtrl,
                  builder: (_, __) => const SizedBox.shrink(),
                  // We use PageView directly for content
                ),
                SizedBox(
                  height: 420,
                  child: PageView.builder(
                    controller: _pageCtrl,
                    itemCount: _steps.length,
                    onPageChanged: (i) => setState(() => _currentPage = i),
                    itemBuilder: (_, i) => _StepCard(step: _steps[i]),
                  ),
                ),

                const SizedBox(height: AppSpacing.xl),

                // Dot indicators
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(
                    _steps.length,
                    (i) => AnimatedContainer(
                      duration: const Duration(milliseconds: 250),
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      width: i == _currentPage ? 24 : 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: i == _currentPage
                            ? step.color
                            : Colors.white38,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: AppSpacing.xl),

                // CTA Button
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: step.color,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      elevation: 0,
                    ),
                    onPressed: _next,
                    child: Text(
                      _currentPage == _steps.length - 1
                          ? 'Commencer 🚀'
                          : 'Suivant',
                      style: AppTypography.body16.copyWith(
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: AppSpacing.xl),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StepCard extends StatelessWidget {
  final _OnboardingStep step;
  const _StepCard({required this.step});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xxl),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 100,
              height: 100,
              decoration: BoxDecoration(
                color: step.color.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(step.icon, size: 48, color: step.color),
            ),
            const SizedBox(height: AppSpacing.xxl),
            Text(
              step.title,
              textAlign: TextAlign.center,
              style: AppTypography.heading18.copyWith(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: AppSpacing.base),
            Text(
              step.description,
              textAlign: TextAlign.center,
              style: AppTypography.body15.copyWith(
                color: AppColors.textSecondary,
                height: 1.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Data class ──────────────────────────────────────────────────────────────

class _OnboardingStep {
  final IconData icon;
  final Color color;
  final String title;
  final String description;

  const _OnboardingStep({
    required this.icon,
    required this.color,
    required this.title,
    required this.description,
  });
}
