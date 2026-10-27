import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:expertise_manager/data/repositories/notification_repository.dart';
import 'package:expertise_manager/features/import/screens/import_screen.dart';

/// Regression test for the crash when leaving the Import page.
///
/// The Import page lives inside a shell route as a tab. Previously it called
/// `Navigator.pop()`, which removed the shell (the only route) and left an
/// empty navigation stack. It must now hand control back to the shell, which
/// switches to the Home tab.
void main() {
  Widget buildShell() {
    var tab = 2; // start on Import tab
    return ProviderScope(
      overrides: [
        unreadNotificationCountProvider.overrideWith((ref) => Stream.value(0)),
      ],
      child: MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) {
            return PopScope(
              canPop: false,
              onPopInvokedWithResult: (didPop, _) {
                // Mirrors the real shells: the Import tab owns its back logic.
                if (didPop || tab == 2) return;
              },
              child: tab == 2
                  ? ImportScreen(onExit: () => setState(() => tab = 0))
                  : const Scaffold(body: Text('HOME')),
            );
          },
        ),
      ),
    );
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('AppBar back on Import tab returns Home', (tester) async {
    await tester.pumpWidget(buildShell());
    await settle(tester);

    await tester.tap(find.byIcon(Icons.arrow_back_ios_new));
    await settle(tester);

    expect(tester.takeException(), isNull);
    expect(find.text('HOME'), findsOneWidget);
    expect(find.byType(ImportScreen), findsNothing);
  });

  testWidgets('System/browser back on Import tab returns Home', (tester) async {
    await tester.pumpWidget(buildShell());
    await settle(tester);

    // Same entry point used by the Android back button and the browser
    // back button on web (Navigator 1.0 → didPopRoute).
    final dynamic appState = tester.state(find.byType(WidgetsApp));
    await appState.didPopRoute();
    await settle(tester);

    expect(tester.takeException(), isNull);
    expect(find.text('HOME'), findsOneWidget);
  });
}
