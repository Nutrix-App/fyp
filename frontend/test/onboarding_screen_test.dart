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
    expect(find.text('Tailored Nutrition'), findsOneWidget);
    expect(find.text('Get Started'), findsOneWidget);
  });

  testWidgets('Skip navigates straight to Signup placeholder', (tester) async {
    await tester.pumpWidget(wrap());

    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();

    expect(find.text('Signup — coming next'), findsOneWidget);
  });

  testWidgets('Get Started on last page navigates to Signup placeholder', (
    tester,
  ) async {
    await tester.pumpWidget(wrap());

    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Get Started'));
    await tester.pumpAndSettle();

    expect(find.text('Signup — coming next'), findsOneWidget);
  });
}
