// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:expertise_manager/main.dart';
import 'package:expertise_manager/features/import/models/import_models.dart';

void main() {
  testWidgets('Splash page smoke test', (WidgetTester tester) async {
    // Build our app and trigger a frame.
    await tester.pumpWidget(const ProviderScope(child: PortScanApp()));

    // Verify that SplashPage is shown (contains 'PortScan').
    expect(find.text('PortScan'), findsOneWidget);

    // Let the splash timer and transition animation finish so no timers are left pending.
    await tester.pumpAndSettle(const Duration(seconds: 3));
  });

  test('looksLikeGarbageModelCode unit tests', () {
    // Legitimate model names (should return false)
    expect(looksLikeGarbageModelCode('Shacman F2000 Camion Benne'), isFalse);
    expect(looksLikeGarbageModelCode('XCMG GR215 Niveleuse'), isFalse);
    expect(looksLikeGarbageModelCode('JMC T822 Camion Benne'), isFalse);
    expect(looksLikeGarbageModelCode('CIMC Semi-remorque Plateau'), isFalse);
    expect(looksLikeGarbageModelCode('HOWO A7'), isFalse); // Short but has known brand
    expect(looksLikeGarbageModelCode(null), isFalse);
    expect(looksLikeGarbageModelCode(''), isFalse);
    expect(looksLikeGarbageModelCode('   '), isFalse);

    // Garbage codes (should return true)
    expect(looksLikeGarbageModelCode('zvdn73838zv'), isTrue);
    expect(looksLikeGarbageModelCode('T2007289'), isTrue);
    expect(looksLikeGarbageModelCode('LEFYECC31THN09842'), isTrue);
  });
}
