import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:expertise_manager/core/responsive/responsive_layout.dart';

void main() {
  testWidgets('ResponsiveContext correctly detects breakpoints at 360, 768, 1280, 1920 px', (tester) async {
    late ResponsiveBreakpoint capturedBreakpoint;
    late bool capturedIsMobile;
    late bool capturedIsTablet;
    late bool capturedIsDesktop;

    Widget buildTestWidget() {
      return MaterialApp(
        home: Builder(
          builder: (context) {
            capturedBreakpoint = context.breakpoint;
            capturedIsMobile = context.isMobile;
            capturedIsTablet = context.isTablet;
            capturedIsDesktop = context.isDesktop;
            return const Scaffold(body: Text('OK'));
          },
        ),
      );
    }

    // 1. Mobile width: 360px
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(buildTestWidget());
    expect(capturedBreakpoint, ResponsiveBreakpoint.mobile);
    expect(capturedIsMobile, isTrue);
    expect(capturedIsTablet, isFalse);
    expect(capturedIsDesktop, isFalse);

    // 2. Tablet width: 768px
    tester.view.physicalSize = const Size(768, 1024);
    await tester.pumpWidget(buildTestWidget());
    expect(capturedBreakpoint, ResponsiveBreakpoint.tablet);
    expect(capturedIsMobile, isFalse);
    expect(capturedIsTablet, isTrue);
    expect(capturedIsDesktop, isFalse);

    // 3. Desktop width: 1280px
    tester.view.physicalSize = const Size(1280, 800);
    await tester.pumpWidget(buildTestWidget());
    expect(capturedBreakpoint, ResponsiveBreakpoint.desktop);
    expect(capturedIsMobile, isFalse);
    expect(capturedIsTablet, isFalse);
    expect(capturedIsDesktop, isTrue);

    // 4. Large Desktop / 1080p: 1920px
    tester.view.physicalSize = const Size(1920, 1080);
    await tester.pumpWidget(buildTestWidget());
    expect(capturedBreakpoint, ResponsiveBreakpoint.desktop);
    expect(capturedIsMobile, isFalse);
    expect(capturedIsTablet, isFalse);
    expect(capturedIsDesktop, isTrue);
  });

  testWidgets('ResponsiveContent limits max width on 1920px screen', (tester) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ResponsiveContent(
            maxWidth: 1200,
            child: SizedBox(key: Key('inner'), height: 100),
          ),
        ),
      ),
    );

    final box = tester.renderObject(find.byKey(const Key('inner'))) as RenderBox;
    expect(box.size.width, lessThanOrEqualTo(1200));
  });

  testWidgets('ResponsiveGrid adapts columns across breakpoints', (tester) async {
    Widget buildGrid() {
      return const MaterialApp(
        home: Scaffold(
          body: ResponsiveGrid(
            mobileColumns: 1,
            tabletColumns: 2,
            desktopColumns: 4,
            children: [
              Text('Item 1'),
              Text('Item 2'),
              Text('Item 3'),
              Text('Item 4'),
            ],
          ),
        ),
      );
    }

    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    // Mobile: 1 column
    tester.view.physicalSize = const Size(360, 640);
    await tester.pumpWidget(buildGrid());
    expect(find.byType(Column), findsWidgets);

    // Desktop: 4 columns
    tester.view.physicalSize = const Size(1920, 1080);
    await tester.pumpWidget(buildGrid());
    expect(find.byType(Wrap), findsWidgets);
  });
}
