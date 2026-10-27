import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/services/session_service.dart';

/// A1 — Splash screen: centered wordmark with fade-in, auto-navigates.
class SplashPage extends ConsumerStatefulWidget {
  const SplashPage({super.key});

  @override
  ConsumerState<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends ConsumerState<SplashPage> {
  @override
  void initState() {
    super.initState();
    _initApp();
  }

  Future<void> _initApp() async {
    // Wait for the animation to play
    await Future.delayed(const Duration(milliseconds: 2000));
    if (!mounted) return;

    final sessionNotifier = ref.read(sessionProvider.notifier);
    await sessionNotifier.init();
    if (!mounted) return;

    final session = ref.read(sessionProvider);
    if (session == null || session.companyId.isEmpty) {
      if (mounted) Navigator.of(context).pushReplacementNamed('/welcome');
      return;
    }

    if (session.memberId.isEmpty) {
      if (mounted) Navigator.of(context).pushReplacementNamed('/select-profile');
      return;
    }

    // Verify member is still active in DB
    try {
      final supabase = Supabase.instance.client;
      final mRow = await supabase
          .from('members')
          .select('active')
          .eq('id', session.memberId)
          .maybeSingle();

      if (mRow == null || mRow['active'] != true) {
        await sessionNotifier.logout();
        if (mounted) Navigator.of(context).pushReplacementNamed('/welcome');
        return;
      }
    } catch (_) {
      // Offline fallback: assume it is fine
    }

    if (!mounted) return;
    final route = session.role == 'boss' ? '/boss' : '/employee';
    Navigator.of(context).pushReplacementNamed(route);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'PortScan',
              style: AppTypography.heading32.copyWith(color: AppColors.primaryDark),
            )
                .animate()
                .fadeIn(duration: 600.ms, curve: AppSpacing.curveDecelerate),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Gestion logistique portuaire',
              style: AppTypography.bodySmall.copyWith(color: AppColors.textSecondary),
            )
                .animate()
                .fadeIn(duration: 600.ms, delay: 200.ms, curve: AppSpacing.curveDecelerate),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Agent Push Test',
              style: AppTypography.caption.copyWith(color: AppColors.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}
