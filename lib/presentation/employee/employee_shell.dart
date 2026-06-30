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
  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);
    final memberId = session?.memberId ?? '';
    final memberName = session?.memberName ?? 'Employé';
    final nav = ref.watch(employeeNavProvider);
    final unreadCount = ref.watch(unreadMessagesCountProvider(memberId));

    final pages = [
      const EmployeeHomePage(),   // 0 — Accueil
      const SearchPage(),          // 1 — Rechercher
      const ImportScreen(),        // 2 — Importer
      ChatListScreen(currentMemberId: memberId), // 3 — Messages
      const MyReservePage(),       // 4 — Ma Réserve
      const HistoryPage(),         // 5 — Historique
      const ProfilePage(),         // 6 — Profil
    ];

    return PSAdaptiveNav(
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
      onLogout: () {
        Navigator.of(context).pushReplacementNamed('/');
      },
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          Navigator.of(context).push(MaterialPageRoute(
            builder: (ctx) => const NewInspectionPage(),
            fullscreenDialog: true,
          ));
        },
        backgroundColor: AppColors.primary,
        icon: const Icon(LucideIcons.camera, color: Colors.white),
        label: const Text('Nouvelle inspection', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
      ),
      body: pages[nav.tabIndex],
    );
  }
}
