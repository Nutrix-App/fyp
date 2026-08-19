import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:nutrix/providers/dashboard_provider.dart';
import 'package:nutrix/providers/history_provider.dart';
import 'package:nutrix/providers/profile_provider.dart';
import 'package:nutrix/screens/profile_screen.dart';

void main() {
  Widget wrap() => MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => DashboardProvider()),
      ChangeNotifierProvider(create: (_) => HistoryProvider()),
      ChangeNotifierProvider(create: (_) => ProfileProvider()),
    ],
    child: const MaterialApp(home: ProfileScreen()),
  );

  Future<void> pumpTall(WidgetTester tester) async {
    tester.view.physicalSize = const Size(420, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(wrap());
  }

  testWidgets('shows profile identity, stats, and settings sections', (tester) async {
    await pumpTall(tester);

    expect(find.text('Scheeza'), findsWidgets); // heading + avatar initial context
    expect(find.text('scheeza.wellness@email.com'), findsOneWidget);
    expect(find.text('Current Stats'), findsOneWidget);
    expect(find.text('175'), findsOneWidget);
    expect(find.text('72'), findsOneWidget);
    expect(find.text('70'), findsOneWidget);
    expect(find.text('Health Profile'), findsOneWidget);
    expect(find.text('Add Condition'), findsOneWidget);
    expect(find.text('Theme (Dark/Light)'), findsOneWidget);
    expect(find.text('Reminders'), findsOneWidget);
    expect(find.text('Account & Security'), findsOneWidget);
    expect(find.text('Delete Account'), findsOneWidget);
    expect(find.text('About NutriX'), findsOneWidget);
    expect(find.text('v2.4.0'), findsOneWidget);
    expect(find.text('Sign Out'), findsOneWidget);
  });

  testWidgets('shows the BMI card computed from height/weight, color-coded by category', (
    tester,
  ) async {
    await pumpTall(tester);

    // Dummy profile: 175cm/72kg -> BMI 23.5 -> Healthy range.
    expect(find.text('Body Mass Index (BMI)'), findsOneWidget);
    expect(find.text('BMI: 23.5 — Healthy range'), findsOneWidget);
  });

  testWidgets('Add Condition shows a coming-soon snackbar, no medical logic', (tester) async {
    await pumpTall(tester);

    await tester.tap(find.text('Add Condition'));
    await tester.pump();

    expect(find.textContaining('coming soon'), findsOneWidget);
  });

  testWidgets('camera badge on the photo shows a coming-soon snackbar', (tester) async {
    await pumpTall(tester);

    await tester.tap(find.byIcon(Icons.camera_alt_rounded).first);
    await tester.pump();

    expect(find.textContaining('coming soon'), findsOneWidget);
  });

  testWidgets('theme toggle flips and shows a coming-soon snackbar', (tester) async {
    await pumpTall(tester);

    final switchFinder = find.byType(Switch);
    expect(tester.widget<Switch>(switchFinder).value, isFalse);

    await tester.tap(switchFinder);
    await tester.pump();

    expect(tester.widget<Switch>(switchFinder).value, isTrue);
    expect(find.textContaining('coming soon'), findsOneWidget);
  });

  testWidgets('tapping Reminders navigates to the Reminders screen', (tester) async {
    await pumpTall(tester);

    await tester.tap(find.text('Reminders'));
    await tester.pumpAndSettle();

    expect(find.text('MEAL REMINDERS'), findsOneWidget);
  });

  testWidgets('tapping Account & Security navigates to that screen', (tester) async {
    await pumpTall(tester);

    await tester.tap(find.text('Account & Security'));
    await tester.pumpAndSettle();

    expect(find.text('CURRENT EMAIL', skipOffstage: false), findsNothing); // sanity: not Change Email
    expect(find.text('Change Email'), findsOneWidget);
    expect(find.text('Two-Factor Authentication'), findsOneWidget);
  });

  testWidgets('edit-stats pencil navigates to Stats Edit screen', (tester) async {
    await pumpTall(tester);

    await tester.tap(find.byIcon(Icons.edit_rounded).first);
    await tester.pumpAndSettle();

    expect(find.text('Edit Stats'), findsOneWidget);
  });

  testWidgets('Delete Account requires confirmation before showing the Phase 4 notice', (
    tester,
  ) async {
    await pumpTall(tester);

    await tester.tap(find.text('Delete Account'));
    await tester.pumpAndSettle();

    expect(find.text('This action is permanent and cannot be undone. Are you sure you want to delete your account?'), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Backend integration comes in Phase 4'), findsNothing);

    await tester.tap(find.text('Delete Account'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pump();

    expect(find.textContaining('Backend integration comes in Phase 4'), findsOneWidget);
  });

  testWidgets('Sign Out requires confirmation, then navigates to Login', (tester) async {
    await pumpTall(tester);

    await tester.tap(find.text('Sign Out'));
    await tester.pumpAndSettle();

    expect(find.text('Are you sure you want to sign out?'), findsOneWidget);
    await tester.tap(find.text('Sign Out').last);
    await tester.pumpAndSettle();

    expect(find.text('Welcome Back'), findsOneWidget); // Login screen heading
  });
}
