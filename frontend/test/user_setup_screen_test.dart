import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:nutrix/providers/dashboard_provider.dart';
import 'package:nutrix/providers/profile_provider.dart';
import 'package:nutrix/screens/user_setup_screen.dart';

void main() {
  Widget wrapPushed() => MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => ProfileProvider()),
      ChangeNotifierProvider(create: (_) => DashboardProvider()),
    ],
    child: MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const UserSetupScreen()),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    ),
  );

  Future<void> pumpTallAndOpen(WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(wrapPushed());
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  Future<void> goToStatsStep(WidgetTester tester) async {
    await tester.tap(find.text('Male'));
    await tester.pump();
    await tester.enterText(find.byType(TextFormField).first, '25');
    await tester.tap(find.text('Next Step'));
    await tester.pumpAndSettle();
  }

  Future<void> goToGoalStep(WidgetTester tester) async {
    await goToStatsStep(tester);
    await tester.enterText(find.byType(TextFormField).at(0), '175');
    await tester.enterText(find.byType(TextFormField).at(1), '70');
    await tester.tap(find.text('Light'));
    await tester.pump();
    await tester.tap(find.text('Next Step'));
    await tester.pumpAndSettle();
  }

  testWidgets('identity step shows gender options, age field, header', (tester) async {
    await pumpTallAndOpen(tester);

    expect(find.text('Step 1 of 3'), findsOneWidget);
    expect(find.text('Tell us about yourself'), findsOneWidget);
    expect(find.text('Male'), findsOneWidget);
    expect(find.text('Female'), findsOneWidget);
    expect(find.text('Other'), findsOneWidget);
    expect(find.byType(TextFormField), findsOneWidget);
    expect(find.text('Next Step'), findsOneWidget);
  });

  testWidgets('progress bar reflects TRUE overall progress across all 3 steps, not just the current step', (
    tester,
  ) async {
    await pumpTallAndOpen(tester);

    // 6 total fields across all steps: gender, age, height, weight,
    // activityLevel, goal. "Step X of 3" is the step-number label;
    // "% Complete" is separately the overall filled/total fraction and
    // must persist across steps.
    expect(find.text('Step 1 of 3'), findsOneWidget);
    expect(find.text('0% Complete'), findsOneWidget);

    await tester.tap(find.text('Male'));
    await tester.pump();
    expect(find.text('17% Complete'), findsOneWidget); // 1/6

    await tester.enterText(find.byType(TextFormField).first, '25');
    await tester.pump();
    expect(find.text('33% Complete'), findsOneWidget); // 2/6

    await tester.tap(find.text('Next Step'));
    await tester.pumpAndSettle();
    expect(find.text('Step 2 of 3'), findsOneWidget);
    expect(find.text('33% Complete'), findsOneWidget); // unchanged by moving steps

    await tester.enterText(find.byType(TextFormField).at(0), '175');
    await tester.pump();
    expect(find.text('50% Complete'), findsOneWidget); // 3/6

    await tester.enterText(find.byType(TextFormField).at(1), '70');
    await tester.pump();
    expect(find.text('67% Complete'), findsOneWidget); // 4/6

    await tester.tap(find.text('Moderate'));
    await tester.pump();
    expect(find.text('83% Complete'), findsOneWidget); // 5/6

    await tester.tap(find.text('Next Step'));
    await tester.pumpAndSettle();
    expect(find.text('Step 3 of 3'), findsOneWidget);
    expect(find.text('83% Complete'), findsOneWidget); // still unchanged

    await tester.tap(find.text('Maintain Weight'));
    await tester.pump();
    expect(find.text('100% Complete'), findsOneWidget); // 6/6
  });

  testWidgets('identity step blocks Next without gender or age', (tester) async {
    await pumpTallAndOpen(tester);

    await tester.tap(find.text('Next Step'));
    await tester.pump();

    expect(find.text('Please select your gender'), findsOneWidget);
    expect(find.text('Age is required'), findsOneWidget);
    expect(find.text('Step 1 of 3'), findsOneWidget);
  });

  testWidgets('identity step rejects out-of-range age', (tester) async {
    await pumpTallAndOpen(tester);

    await tester.tap(find.text('Male'));
    await tester.enterText(find.byType(TextFormField).first, '150');
    await tester.tap(find.text('Next Step'));
    await tester.pump();

    expect(find.text('Enter an age between 1 and 120'), findsOneWidget);
  });

  testWidgets('valid identity advances to stats step', (tester) async {
    await pumpTallAndOpen(tester);
    await goToStatsStep(tester);

    expect(find.text('Step 2 of 3'), findsOneWidget);
    expect(find.text('What are your current stats?'), findsOneWidget);
    expect(find.text('HEIGHT'), findsOneWidget);
    expect(find.text('WEIGHT'), findsOneWidget);
    expect(find.text('CM'), findsOneWidget);
    expect(find.text('KG'), findsOneWidget);
    expect(find.text('ACTIVITY LEVEL'), findsOneWidget);
    expect(find.text('Sedentary'), findsOneWidget);
    expect(find.text('Light'), findsOneWidget);
    expect(find.text('Moderate'), findsOneWidget);
    expect(find.text('Active'), findsOneWidget);
  });

  testWidgets('stats step blocks Next when empty', (tester) async {
    await pumpTallAndOpen(tester);
    await goToStatsStep(tester);

    await tester.tap(find.text('Next Step'));
    await tester.pump();

    expect(find.text('Height is required'), findsOneWidget);
    expect(find.text('Weight is required'), findsOneWidget);
    expect(find.text('Please select your activity level'), findsOneWidget);
  });

  testWidgets('stats step blocks Next without an activity level even when height/weight are valid', (
    tester,
  ) async {
    await pumpTallAndOpen(tester);
    await goToStatsStep(tester);

    await tester.enterText(find.byType(TextFormField).at(0), '175');
    await tester.enterText(find.byType(TextFormField).at(1), '70');
    await tester.tap(find.text('Next Step'));
    await tester.pump();

    expect(find.text('Please select your activity level'), findsOneWidget);
    expect(find.text('Step 2 of 3'), findsOneWidget); // still on Stats

    await tester.tap(find.text('Moderate'));
    await tester.pump();
    expect(find.text('Please select your activity level'), findsNothing);

    await tester.tap(find.text('Next Step'));
    await tester.pumpAndSettle();
    expect(find.text('Step 3 of 3'), findsOneWidget);
  });

  testWidgets('stats step rejects out-of-range height and weight (cm/kg mode)', (tester) async {
    await pumpTallAndOpen(tester);
    await goToStatsStep(tester);

    await tester.enterText(find.byType(TextFormField).at(0), '10'); // too short
    await tester.enterText(find.byType(TextFormField).at(1), '999'); // too heavy
    await tester.tap(find.text('Next Step'));
    await tester.pump();

    expect(find.text('Height should be between 50-250 cm'), findsOneWidget);
    expect(find.text('Weight should be between 20-300 kg'), findsOneWidget);
  });

  testWidgets('stats step rejects out-of-range height in ft/in mode', (tester) async {
    await pumpTallAndOpen(tester);
    await goToStatsStep(tester);

    await tester.tap(find.text('FT/IN'));
    await tester.pump();
    await tester.enterText(find.byType(TextFormField).at(0), '1'); // feet
    await tester.enterText(find.byType(TextFormField).at(1), '0'); // inches -> 1'0", too short
    await tester.enterText(find.byType(TextFormField).at(2), '70'); // weight, valid
    await tester.tap(find.text('Next Step'));
    await tester.pump();

    // Both the Feet and Inches fields carry the same combined-height range
    // error, since they're both part of one logical "height" value.
    expect(find.textContaining('Height should be between'), findsWidgets);
  });

  testWidgets('stats step rejects out-of-range weight in lb mode', (tester) async {
    await pumpTallAndOpen(tester);
    await goToStatsStep(tester);

    await tester.enterText(find.byType(TextFormField).at(0), '175'); // height, valid
    await tester.tap(find.text('LB'));
    await tester.pump();
    await tester.enterText(find.byType(TextFormField).at(1), '5'); // ~2.3kg, too light
    await tester.tap(find.text('Next Step'));
    await tester.pump();

    expect(find.textContaining('Weight should be between'), findsOneWidget);
    expect(find.textContaining('lb'), findsWidgets);
  });

  testWidgets('height unit toggle switches to feet/inches and converts the value', (
    tester,
  ) async {
    await pumpTallAndOpen(tester);
    await goToStatsStep(tester);

    await tester.enterText(find.byType(TextFormField).at(0), '175');
    await tester.tap(find.text('FT/IN'));
    await tester.pump();

    expect(find.text('CM'), findsOneWidget); // toggle still shows both segments
    expect(find.text('5'), findsOneWidget); // 175cm -> 5 ft
    expect(find.text('8.9'), findsOneWidget); // remaining inches
  });

  testWidgets('weight unit toggle switches to lb and converts the value', (tester) async {
    await pumpTallAndOpen(tester);
    await goToStatsStep(tester);

    await tester.enterText(find.byType(TextFormField).at(1), '70');
    await tester.tap(find.text('LB'));
    await tester.pump();

    expect(find.text('154.3'), findsOneWidget); // 70kg -> ~154.3 lb
  });

  testWidgets('valid stats advances to goal step', (tester) async {
    await pumpTallAndOpen(tester);
    await goToGoalStep(tester);

    expect(find.text('Step 3 of 3'), findsOneWidget);
    expect(find.text('What is your primary goal?'), findsOneWidget);
    expect(find.text('Lose Weight'), findsOneWidget);
    expect(find.text('Maintain Weight'), findsOneWidget);
    expect(find.text('Gain Weight'), findsOneWidget);
    expect(find.text('Complete Setup'), findsOneWidget);
  });

  testWidgets('goal step blocks completion without a selection', (tester) async {
    await pumpTallAndOpen(tester);
    await goToGoalStep(tester);

    await tester.tap(find.text('Complete Setup'));
    await tester.pump();

    expect(find.text('Please select a goal'), findsOneWidget);
  });

  testWidgets('completing setup shows the collected-data confirmation dialog', (
    tester,
  ) async {
    await pumpTallAndOpen(tester);
    await goToGoalStep(tester);

    await tester.tap(find.text('Maintain Weight'));
    await tester.tap(find.text('Complete Setup'));
    await tester.pumpAndSettle();

    expect(find.text('Setup Complete (Demo)'), findsOneWidget);
    expect(find.text('Gender: male'), findsOneWidget);
    expect(find.text('Age: 25'), findsOneWidget);
    expect(find.text('Height: 175.0 cm'), findsOneWidget);
    expect(find.text('Weight: 70.0 kg'), findsOneWidget);
    expect(find.text('Activity Level: Light'), findsOneWidget);
    expect(find.text('Goal: maintain_weight'), findsOneWidget);
    // Mifflin-St Jeor (male, 70kg, 175cm, 25yo) x light activity, maintain:
    // BMR=1673.75, TDEE=1673.75*1.375=2301.4... -> rounds to 2301.
    expect(find.text('Calculated Daily Calorie Goal: 2301 kcal'), findsOneWidget);
  });

  testWidgets('completing setup saves gender/age/goal/calorie-goal into the app providers', (
    tester,
  ) async {
    await pumpTallAndOpen(tester);
    await goToGoalStep(tester);

    await tester.tap(find.text('Maintain Weight'));
    await tester.tap(find.text('Complete Setup'));
    await tester.pumpAndSettle();

    final context = tester.element(find.text('Setup Complete (Demo)'));
    final profile = context.read<ProfileProvider>().profile;
    expect(profile.gender, 'male');
    expect(profile.age, 25);
    expect(profile.activityLevel, 'light');
    expect(profile.goal, 'maintain_weight');
    expect(profile.heightCm, 175.0);
    expect(profile.weightKg, 70.0);

    final dashboardData = context.read<DashboardProvider>().data;
    expect(dashboardData.calorieGoal, 2301);
  });

  testWidgets('back arrow steps backward through the flow, then pops', (tester) async {
    await pumpTallAndOpen(tester);
    await goToGoalStep(tester);

    expect(find.text('Step 3 of 3'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Step 2 of 3'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Step 1 of 3'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Open'), findsOneWidget);
  });
}
