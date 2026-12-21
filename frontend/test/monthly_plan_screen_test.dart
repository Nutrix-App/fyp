import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:nutrix/widgets/workout_actions.dart';
import 'package:nutrix/data/exercise_data.dart';
import 'package:nutrix/providers/exercise_provider.dart';
import 'package:nutrix/providers/history_provider.dart';
import 'package:nutrix/providers/profile_provider.dart';
import 'package:nutrix/providers/workout_session_provider.dart';
import 'package:nutrix/screens/exercise_detail_screen.dart';
import 'package:nutrix/screens/exercise_screen.dart';
import 'package:nutrix/screens/monthly_plan_screen.dart';
import 'package:nutrix/screens/plan_day_screen.dart';
import 'package:nutrix/screens/workout_timer_screen.dart';
import 'package:nutrix/services/tts_service.dart';
import 'package:nutrix/utils/monthly_plan.dart';
import 'package:nutrix/widgets/app_bottom_nav.dart';

class _SilentTts implements TtsService {
  @override
  Future<void> speak(String text) async {}

  @override
  Future<void> stop() async {}
}

void main() {
  late ExerciseProvider exercise;
  late ProfileProvider profile;

  setUp(() => SharedPreferences.setMockInitialValues({}));

  Widget wrap(Widget home) {
    exercise = ExerciseProvider();
    profile = ProfileProvider();
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => HistoryProvider()),
        ChangeNotifierProvider.value(value: profile),
        ChangeNotifierProvider.value(value: exercise),
      ],
      child: MaterialApp(home: home),
    );
  }

  Future<void> pumpTall(WidgetTester tester, Widget home, {double width = 400}) async {
    tester.view.physicalSize = Size(width, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(wrap(home));
    await tester.pumpAndSettle();
  }

  MonthlyPlanView currentView() => monthlyPlanFor(profile.profile, exercise.chosenLevel);

  group('MonthlyPlanScreen', () {
    testWidgets('has the bottom nav (Exercise selected), hero banner and suggestion', (tester) async {
      await pumpTall(tester, const MonthlyPlanScreen());

      final nav = tester.widget<AppBottomNav>(find.byType(AppBottomNav));
      expect(nav.current, AppTab.exercise);
      expect(find.byKey(const Key('monthlyPlanHero')), findsOneWidget);
      expect(find.text('YOUR 30-DAY PLAN'), findsOneWidget);
      expect(find.textContaining('Suggested for you:'), findsOneWidget);
      expect(find.textContaining('BMI'), findsOneWidget);
      expect(find.text('Week 1'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Week 5'), 400);
      expect(find.text('Week 5'), findsOneWidget);
    });

    testWidgets('every workout day lists the actual exercise names', (tester) async {
      await pumpTall(tester, const MonthlyPlanScreen());

      final day1 = currentView().days.first;
      final firstName = day1.exercises.first.name;
      expect(find.textContaining(firstName), findsWidgets);
    });

    testWidgets('Start Plan starts the plan and opens Day 1 with its exercises', (tester) async {
      await pumpTall(tester, const MonthlyPlanScreen());

      await tester.tap(find.byKey(const Key('monthlyPlanPrimaryButton')));
      await tester.pumpAndSettle();

      expect(exercise.monthlyStarted, isTrue);
      expect(find.byType(PlanDayScreen), findsOneWidget);
      for (final e in currentView().days.first.exercises) {
        expect(find.text(e.name), findsOneWidget);
      }
    });

    testWidgets('switching level before starting needs no confirmation', (tester) async {
      await pumpTall(tester, const MonthlyPlanScreen());

      await tester.tap(find.text('Heavy'));
      await tester.pumpAndSettle();
      expect(exercise.chosenLevel, PlanLevel.heavy);
      expect(find.text('Heavy Plan'), findsOneWidget);

      await tester.tap(find.text('Suggested'));
      await tester.pumpAndSettle();
      expect(exercise.chosenLevel, isNull);
    });

    testWidgets('switching level with progress asks first; Cancel keeps progress', (tester) async {
      await pumpTall(tester, const MonthlyPlanScreen());
      exercise.completeMonthlyDay(1);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Heavy'));
      await tester.pumpAndSettle();
      expect(find.text('Switch to Heavy?'), findsOneWidget);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(exercise.monthlyCompleted, {1});
      expect(exercise.chosenLevel, isNull);
    });
  });

  group('PlanDayScreen', () {
    testWidgets('shows sets x time, minutes and kcal for each exercise', (tester) async {
      await pumpTall(tester, const SizedBox());
      final view = currentView();
      final day = view.days.first;
      await tester.pumpWidget(wrap(PlanDayScreen(day: day, level: view.level)));
      await tester.pumpAndSettle();

      final t = view.level.timing;
      expect(find.textContaining('3 × ${t.workSeconds}s'), findsNWidgets(day.exercises.length));
      expect(find.textContaining('${estimatedMinutes(view.level, day.exercises.length)} min'), findsWidgets);
      expect(find.textContaining('kcal'), findsOneWidget);
    });

    testWidgets('tapping an exercise opens the existing how-to screen', (tester) async {
      await pumpTall(tester, const SizedBox());
      final view = currentView();
      final day = view.days.first;
      await tester.pumpWidget(wrap(PlanDayScreen(day: day, level: view.level)));
      await tester.pumpAndSettle();

      await tester.tap(find.text(day.exercises.first.name));
      await tester.pumpAndSettle();
      expect(find.byType(ExerciseDetailScreen), findsOneWidget);
      expect(find.text('HOW TO DO IT'), findsOneWidget);
    });

    testWidgets('a future day is locked until earlier workouts are done', (tester) async {
      await pumpTall(tester, const SizedBox());
      final view = currentView();
      final later = view.days.where((d) => !d.isRest).elementAt(1);
      await tester.pumpWidget(wrap(PlanDayScreen(day: later, level: view.level)));
      await tester.pumpAndSettle();

      final button = tester.widget<ButtonStyleButton>(find.byKey(const Key('planDayStartButton')));
      expect(button.onPressed, isNull);
      expect(find.textContaining('Finish Day 1 first'), findsOneWidget);
    });

    testWidgets('a rest day suggests gentle stretches instead of a workout', (tester) async {
      await pumpTall(tester, const SizedBox());
      final view = currentView();
      final rest = view.days.firstWhere((d) => d.isRest);
      await tester.pumpWidget(wrap(PlanDayScreen(day: rest, level: view.level)));
      await tester.pumpAndSettle();

      expect(find.text('Rest & Recover'), findsOneWidget);
      expect(find.text('ACTIVE RECOVERY (OPTIONAL)'), findsOneWidget);
      expect(find.byKey(const Key('planDayStartButton')), findsNothing);
    });
  });

  group('WorkoutTimerScreen.onComplete', () {
    Exercise ex() => allExercises.first;

    testWidgets('fires once when the whole session finishes', (tester) async {
      final session = WorkoutSessionProvider(tts: _SilentTts());
      var calls = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: WorkoutTimerScreen(queue: [ex()], level: 'beginner', sessionProvider: session, run: WorkoutRun(onProgress: (_) {}, onComplete: (_) => calls++)),
        ),
      );
      for (var i = 0; i < 1000 && session.phase != WorkoutPhase.complete; i++) {
        session.tick();
      }
      await tester.pump();
      session.tick();
      await tester.pump();

      expect(session.phase, WorkoutPhase.complete);
      expect(calls, 1);
      expect(find.text('Workout Complete!'), findsOneWidget);
    });

    testWidgets('does NOT fire when the user leaves the timer early', (tester) async {
      final session = WorkoutSessionProvider(tts: _SilentTts());
      var calls = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: WorkoutTimerScreen(queue: [ex()], level: 'beginner', sessionProvider: session, run: WorkoutRun(onProgress: (_) {}, onComplete: (_) => calls++)),
        ),
      );
      for (var i = 0; i < 10; i++) {
        session.tick(); // part-way through
      }
      await tester.pump();
      expect(find.byIcon(Icons.close_rounded), findsOneWidget);

      await tester.pumpWidget(const MaterialApp(home: SizedBox())); // screen goes away
      expect(session.phase, isNot(WorkoutPhase.complete));
      expect(calls, 0);
    });
  });

  group('Exercise hub connection', () {
    testWidgets('the full plan and the Exercise tab show the same day, and it moves on when done', (tester) async {
      await pumpTall(tester, const ExerciseScreen());
      final day1 = currentView().days.first;
      expect(find.text(day1.exercises.first.name), findsWidgets);
      expect(find.textContaining('Day 1 of 30'), findsOneWidget);

      await tester.tap(find.byKey(const Key('fullPlanButton')));
      await tester.pumpAndSettle();
      expect(find.byType(MonthlyPlanScreen), findsOneWidget);

      // Start the plan, then go back to the hub through the nav bar.
      await tester.tap(find.byKey(const Key('monthlyPlanPrimaryButton')));
      await tester.pumpAndSettle();
      expect(find.byType(PlanDayScreen), findsOneWidget);
      Navigator.of(tester.element(find.byType(PlanDayScreen))).pop();
      await tester.pumpAndSettle();
      tester.element(find.byType(MonthlyPlanScreen)).read<ExerciseProvider>().completeMonthlyDay(day1.day);
      await tester.tap(find.text('Exercise').last);
      await tester.pumpAndSettle();

      expect(find.byType(ExerciseScreen), findsOneWidget);
      expect(find.textContaining('Day 1 of 30'), findsNothing);
    });
  });
}
