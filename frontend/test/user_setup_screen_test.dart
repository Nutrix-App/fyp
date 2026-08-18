import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:nutrix/screens/user_setup_screen.dart';

void main() {
  Widget wrapPushed() => MaterialApp(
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

  testWidgets('progress bar reflects this step\'s own field completion, not step number', (
    tester,
  ) async {
    await pumpTallAndOpen(tester);

    // Identity has 2 fields (gender, age); step label stays "Step 1 of 3"
    // throughout even as the completion percent changes.
    expect(find.text('Step 1 of 3'), findsOneWidget);
    expect(find.text('0% Complete'), findsOneWidget);

    await tester.tap(find.text('Male'));
    await tester.pump();
    expect(find.text('Step 1 of 3'), findsOneWidget);
    expect(find.text('50% Complete'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).first, '25');
    await tester.pump();
    expect(find.text('Step 1 of 3'), findsOneWidget);
    expect(find.text('100% Complete'), findsOneWidget);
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
  });

  testWidgets('stats step blocks Next when empty', (tester) async {
    await pumpTallAndOpen(tester);
    await goToStatsStep(tester);

    await tester.tap(find.text('Next Step'));
    await tester.pump();

    expect(find.text('Height is required'), findsOneWidget);
    expect(find.text('Weight is required'), findsOneWidget);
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
    expect(find.text('Goal: maintain_weight'), findsOneWidget);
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
