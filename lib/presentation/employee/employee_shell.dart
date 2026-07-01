import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/ps_nav.dart';
import '../../core/providers/navigation_providers.dart';
import '../../core/services/session_service.dart';
import '../../data/repositories/chat_repository.dart';
import '../../features/chat/screens/chat_list_screen.dart';
import '../../features/import/screens/import_screen.dart';
import 'employee_home_page.dart';
import 'history_page.dart';
import 'new_inspection_page.dart';
import 'profile_page.dart';
import 'search_page.dart';
import 'my_reserve_page.dart';

class EmployeeShell extends ConsumerStatefulWidget {
  const EmployeeShell({super.key});

  @override
  ConsumerState<EmployeeShell> createState() => _EmployeeShellState();
}

class _EmployeeShellState extends ConsumerState<EmployeeShell> {
  // Tabs where the FAB should be hidden to avoid overlap
  static const _tabsWithoutFab = {2, 3, 6}; // Import, Messages, Profil

  Future<bool> _onWillPop() async {
    final nav = ref.read(employeeNavProvider);
    if (nav.tabIndex != 0) {
      // Not on home — go back to home tab
      ref.read(employeeNavProvider.notifier).selectTab(0);
      return false;
    }
    // Already on home — ask confirmation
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

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);
    final memberId = session?.memberId ?? '';
    final memberName = session?.memberName ?? 'Employé';
    final nav = ref.watch(employeeNavProvider);
    final unreadCount = ref.watch(unreadMessagesCountProvider(memberId));

    final pages = [
      const EmployeeHomePage(),                          // 0
      const SearchPage(),                                 // 1
      const ImportScreen(),                              // 2
      ChatListScreen(currentMemberId: memberId),          // 3
      const MyReservePage(),                             // 4
      const HistoryPage(),                               // 5
      const ProfilePage(),                               // 6
    ];

    // Only show FAB on tabs where it doesn't conflict with page buttons
    final showFab = !_tabsWithoutFab.contains(nav.tabIndex);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final shouldPop = await _onWillPop();
        if (shouldPop && context.mounted) {
          // Let the system handle the exit
          Navigator.of(context).maybePop();
        }
      },
      child: PSAdaptiveNav(
        items: [
          const PSNavItem(icon: LucideIcons.home, label: 'Accueil', section: 'Principal'),
          const PSNavItem(icon: LucideIcons.search, label: 'Rechercher', section: 'Principal'),
          const PSNavItem(icon: LucideIcons.sparkles, label: 'Importer', section: 'Principal'),
          PSNavItem(icon: LucideIcons.messageSquare, label: 'Messages', section: 'Principal', badgeCount: unreadCount),
          const PSNavItem(icon: LucideIcons.archive, label: 'Ma Réserve', section: 'Inspections'),
          const PSNavItem(icon: LucideIcons.history, label: 'Historique', section: 'Inspections'),
          const PSNavItem(icon: LucideIcons.userCircle, label: 'Profil', section: 'Compte'),
        ],
        currentIndex: nav.tabIndex,
        onIndexChanged: (i) => ref.read(employeeNavProvider.notifier).selectTab(i),
        userName: memberName,
        roleLabel: 'Employé(e)',
        onLogout: () async {
          await ref.read(sessionProvider.notifier).logout();
          if (context.mounted) Navigator.of(context).pushReplacementNamed('/');
        },
        floatingActionButton: showFab
            ? FloatingActionButton.extended(
                onPressed: () {
                  Navigator.of(context).push(MaterialPageRoute(
                    builder: (ctx) => const NewInspectionPage(),
                    fullscreenDialog: true,
                  ));
                },
                backgroundColor: AppColors.primary,
                icon: const Icon(LucideIcons.camera, color: Colors.white),
                label: const Text(
                  'Nouvelle inspection',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                ),
              )
            : null,
        body: pages[nav.tabIndex],
      ),
    );
  }
}
