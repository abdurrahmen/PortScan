import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/ps_nav.dart';
import '../../core/services/session_service.dart';
import '../../core/providers/navigation_providers.dart';

import '../../data/repositories/chat_repository.dart';
import '../../features/chat/screens/chat_list_screen.dart';
import 'boss_dashboard_page.dart';
import 'reports_page.dart';
import 'settings_page.dart';
import 'team_categories_page.dart';
import 'vessels_list_page.dart';
import '../../features/import/screens/import_screen.dart';

/// Boss shell with adaptive navigation.
class BossShell extends ConsumerStatefulWidget {
  const BossShell({super.key});

  @override
  ConsumerState<BossShell> createState() => _BossShellState();
}

class _BossShellState extends ConsumerState<BossShell> {
  static const int _homeTab = 0;
  static const int _importTab = 2;

  Future<bool> _onWillPop() async {
    final currentIndex = ref.read(bossNavProvider).tabIndex;
    if (currentIndex != _homeTab) {
      ref.read(bossNavProvider.notifier).selectTab(_homeTab);

      return false;
    }
    final shouldExit = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Quitter l\'application ?'),
        content: const Text('Voulez-vous vraiment quitter PortScan ?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text('Quitter'),
          ),
        ],
      ),
    );
    return shouldExit ?? false;
  }

  void _goHome() => ref.read(bossNavProvider.notifier).selectTab(_homeTab);

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);
    final memberId = session?.memberId ?? '';
    final name = session?.name ?? 'Administrateur';

    final List<Widget> pages = [
      const BossDashboardPage(),
      const VesselsListPage(),
      ImportScreen(onExit: _goHome),
      ChatListScreen(currentMemberId: memberId),
      const TeamCategoriesPage(),
      const ReportsPage(),
      const SettingsPage(),
    ];

    final unreadCount = ref.watch(unreadMessagesCountProvider(memberId));

    final currentIndex = ref.watch(bossNavProvider).tabIndex;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        // The Import tab owns its back handling (confirmation dialogs, then
        // onExit → Home). Handling it here too would race the dialog.
        if (ref.read(bossNavProvider).tabIndex == _importTab) return;
        final shouldExit = await _onWillPop();
        // Never pop this route: it is the only one on the stack. Calling
        // maybePop() would just re-enter this callback.
        if (shouldExit) await SystemNavigator.pop();
      },
      child: PSAdaptiveNav(
      items: [
        const PSNavItem(icon: LucideIcons.layoutDashboard, label: 'Tableau de bord', section: 'Principal'),
        const PSNavItem(icon: LucideIcons.ship, label: 'Navires', section: 'Flotte'),
        const PSNavItem(icon: LucideIcons.sparkles, label: 'Importer', section: 'Outils'),
        PSNavItem(icon: LucideIcons.messageSquare, label: 'Messages', section: 'Principal', badgeCount: unreadCount),
        const PSNavItem(icon: LucideIcons.users, label: 'Équipe', section: 'Management'),
        const PSNavItem(icon: LucideIcons.fileText, label: 'Rapports', section: 'Management'),
        const PSNavItem(icon: LucideIcons.settings, label: 'Paramètres', section: 'Système'),
      ],
      currentIndex: currentIndex,
      onIndexChanged: (i) => ref.read(bossNavProvider.notifier).selectTab(i),
      userName: name,
      roleLabel: 'Administrateur',
      onLogout: () async {
        await ref.read(sessionProvider.notifier).logout();
        if (context.mounted) {
          Navigator.of(context).pushReplacementNamed('/');
        }
      },
      body: pages[currentIndex],
      ),
    );
  }
}

