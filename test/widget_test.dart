import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:expertise_manager/features/import/models/import_models.dart';
import 'package:expertise_manager/presentation/auth/splash_page.dart';

void main() {
  test('agent smoke test', () {
    expect(true, isTrue);
  });

  testWidgets('Splash page smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: const SplashPage(),
          routes: {
            '/welcome': (context) => const Scaffold(body: Text('Welcome')),
          },
        ),
      ),
    );

    expect(find.text('PortScan'), findsOneWidget);
    expect(find.text('Gestion logistique portuaire'), findsOneWidget);

    await tester.pumpAndSettle(const Duration(seconds: 3));
  });

  test('looksLikeGarbageModelCode unit tests', () {
    expect(looksLikeGarbageModelCode('Shacman F2000 Camion Benne'), isFalse);
    expect(looksLikeGarbageModelCode('XCMG GR215 Niveleuse'), isFalse);
    expect(looksLikeGarbageModelCode('JMC T822 Camion Benne'), isFalse);
    expect(looksLikeGarbageModelCode('CIMC Semi-remorque Plateau'), isFalse);
    expect(looksLikeGarbageModelCode('HOWO A7'), isFalse);
    expect(looksLikeGarbageModelCode(null), isFalse);
    expect(looksLikeGarbageModelCode(''), isFalse);
    expect(looksLikeGarbageModelCode('   '), isFalse);

    expect(looksLikeGarbageModelCode('zvdn73838zv'), isTrue);
    expect(looksLikeGarbageModelCode('T2007289'), isTrue);
    expect(looksLikeGarbageModelCode('LEFYECC31THN09842'), isTrue);
  });
}
