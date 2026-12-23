import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:nutrix/screens/onboarding_screen.dart';

void main() {
  Widget wrap() => const MaterialApp(home: OnboardingScreen());

  testWidgets('shows first page content and Skip button', (tester) async {
    await tester.pumpWidget(wrap());

    expect(find.text('Scan Your Food with AI'), findsOneWidget);
    expect(find.text('Skip'), findsOneWidget);
    expect(find.text('Next'), findsOneWidget);
  });

  testWidgets('Next button advances through all three pages', (tester) async {
    await tester.pumpWidget(wrap());

    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Your AI Dietitian'), findsOneWidget);

    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Goals That Fit You'), findsOneWidget);
    expect(find.text('Get Started'), findsOneWidget);
  });

  testWidgets('Skip advances one page at a time, like Next', (tester) async {
    await tester.pumpWidget(wrap());

    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    expect(find.text('Your AI Dietitian'), findsOneWidget);
    expect(find.text('Create an Account'), findsNothing);

    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    expect(find.text('Goals That Fit You'), findsOneWidget);
  });

  testWidgets('Skip is hidden (non-interactive) on the last page', (tester) async {
    await tester.pumpWidget(wrap());

    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Goals That Fit You'), findsOneWidget);

    // Tapping where "Skip" sits should be a no-op — it's faded out and
    // ignoring pointer events, so the page must not change.
    await tester.tap(find.text('Skip'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.text('Goals That Fit You'), findsOneWidget);
  });

  testWidgets('Get Started on last page navigates to Signup screen', (
    tester,
  ) async {
    await tester.pumpWidget(wrap());

    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Get Started'));
    await tester.pumpAndSettle();

    expect(find.text('Create an Account'), findsOneWidget);
  });

  for (final size in const [Size(360, 560), Size(320, 480), Size(390, 844), Size(1200, 700)]) {
    testWidgets('fits a ${size.width.toInt()}x${size.height.toInt()} screen without an error', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(wrap());
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.takeException(), isNull);
      expect(find.text('Skip'), findsOneWidget);
      await tester.pumpAndSettle();
    });
  }
}
