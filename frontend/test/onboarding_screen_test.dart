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
    expect(find.text('Smart Nutrition Insights'), findsOneWidget);

    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Tailored Nutrition'), findsOneWidget);
    expect(find.text('Get Started'), findsOneWidget);
  });

  testWidgets('Skip advances one page at a time, like Next', (tester) async {
    await tester.pumpWidget(wrap());

    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    expect(find.text('Smart Nutrition Insights'), findsOneWidget);
    expect(find.text('Create an Account'), findsNothing);

    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    expect(find.text('Tailored Nutrition'), findsOneWidget);
  });

  testWidgets('Skip is hidden (non-interactive) on the last page', (tester) async {
    await tester.pumpWidget(wrap());

    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Tailored Nutrition'), findsOneWidget);

    // Tapping where "Skip" sits should be a no-op — it's faded out and
    // ignoring pointer events, so the page must not change.
    await tester.tap(find.text('Skip'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.text('Tailored Nutrition'), findsOneWidget);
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
}
