import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:nutrix/providers/exercise_provider.dart';
import 'package:nutrix/providers/history_provider.dart';
import 'package:nutrix/providers/profile_provider.dart';
import 'package:nutrix/screens/exercise_screen.dart';
import 'package:nutrix/screens/monthly_plan_screen.dart';

void main() {
  late ExerciseProvider exercise;

  Widget wrap(Widget home) {
    exercise = ExerciseProvider();
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => HistoryProvider()),
        ChangeNotifierProvider(create: (_) => ProfileProvider()),
        ChangeNotifierProvider.value(value: exercise),
      ],
      child: MaterialApp(home: home),
    );
  }

  Future<void> pumpTall(WidgetTester tester, Widget home) async {
    tester.view.physicalSize = const Size(400, 2600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(wrap(home));
    await tester.pumpAndSettle();
  }

  testWidgets('shows suggestion with reasons, 3 level chips and Start button', (tester) async {
    await pumpTall(tester, const MonthlyPlanScreen());

    expect(find.textContaining('Suggested for you:'), findsOneWidget);
    expect(find.textContaining('BMI'), findsOneWidget);
    expect(find.text('Light'), findsOneWidget);
    expect(find.text('Moderate'), findsOneWidget);
    expect(find.text('Heavy'), findsOneWidget);
    expect(find.text('Start 30-Day Plan'), findsOneWidget);
  });

  testWidgets('user can override the level, and tapping the suggested one returns to auto', (tester) async {
    await pumpTall(tester, const MonthlyPlanScreen());

    // Dummy profile suggests Light; pick Heavy.
    await tester.tap(find.text('Heavy'));
    await tester.pumpAndSettle();
    expect(exercise.chosenLevel, isNotNull);
    expect(find.textContaining('You chose this level'), findsOneWidget);

    await tester.tap(find.text('Suggested')); // the suggested chip's caption
    await tester.pumpAndSettle();
    expect(exercise.chosenLevel, isNull);
  });

  testWidgets('Start begins the plan and marks Day 1 as today', (tester) async {
    await pumpTall(tester, const MonthlyPlanScreen());

    await tester.tap(find.text('Start 30-Day Plan'));
    await tester.pumpAndSettle();

    expect(exercise.monthlyStarted, isTrue);
    expect(find.textContaining('Day 1/30'), findsOneWidget);
    expect(find.textContaining('Today'), findsWidgets);
    expect(find.text('Go'), findsOneWidget); // only today's day is unlocked
  });

  testWidgets('Exercise tab shows the monthly plan card and it opens the screen', (tester) async {
    await pumpTall(tester, const ExerciseScreen());

    expect(find.byKey(const Key('monthlyPlanCard')), findsOneWidget);
    await tester.tap(find.byKey(const Key('monthlyPlanCard')));
    await tester.pumpAndSettle();
    expect(find.byType(MonthlyPlanScreen), findsOneWidget);
  });
}
