import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:nutrix/data/exercise_data.dart';
import 'package:nutrix/models/saved_exercise_progress.dart';
import 'package:nutrix/providers/exercise_provider.dart';
import 'package:nutrix/providers/history_provider.dart';
import 'package:nutrix/providers/profile_provider.dart';
import 'package:nutrix/providers/reminders_provider.dart';
import 'package:nutrix/screens/exercise_library_screen.dart';
import 'package:nutrix/screens/exercise_screen.dart';
import 'package:nutrix/screens/monthly_plan_screen.dart';
import 'package:nutrix/screens/plan_day_screen.dart';
import 'package:nutrix/screens/workout_history_screen.dart';
import 'package:nutrix/screens/workout_timer_screen.dart';
import 'package:nutrix/theme/app_theme.dart';
import 'package:nutrix/utils/monthly_plan.dart';
import 'package:nutrix/utils/today_workout.dart';
import 'package:nutrix/widgets/initials_avatar.dart';
import 'package:nutrix/widgets/plan_exercise_row.dart';

import 'support/fake_exercise_service.dart';
import 'support/fake_token_storage.dart';

void main() {
  late ExerciseProvider exercises;
  late ProfileProvider profile;
  setUp(() {
    exercises = ExerciseProvider();
    profile = ProfileProvider();
  });

  Widget wrap({ThemeData? theme}) => MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => HistoryProvider()),
      ChangeNotifierProvider.value(value: profile),
      ChangeNotifierProvider.value(value: exercises),
      ChangeNotifierProvider(create: (_) => RemindersProvider()),
    ],
    child: MaterialApp(theme: theme ?? AppTheme.light, home: const ExerciseScreen()),
  );

  Future<void> pumpTall(WidgetTester tester, {Size size = const Size(400, 2600), ThemeData? theme}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(wrap(theme: theme));
    await tester.pumpAndSettle();
  }

  TodayWorkout today() => todayWorkoutFor(profile.profile, exercises);

  testWidgets('one screen: today\'s workout, progress, the 30 days and the library', (tester) async {
    await pumpTall(tester);

    expect(find.text("TODAY'S WORKOUT"), findsOneWidget);
    expect(find.byKey(const Key('startTodayButton')), findsOneWidget);
    expect(find.byType(PlanExerciseRow), findsNWidgets(today().day.exercises.length));
    expect(find.text('Your Progress'), findsOneWidget);
    expect(find.byKey(const Key('grid-day-1')), findsOneWidget);
    expect(find.byKey(const Key('grid-day-30')), findsOneWidget);
    expect(find.text('Exercise Library'), findsOneWidget);
    // the old separate paths are gone
    for (final gone in ['Challenge Packages', 'Your Plan Today', 'Train by Body Part', 'Build Your Own Plan']) {
      expect(find.text(gone), findsNothing);
    }
  });

  testWidgets('fits a narrow phone in dark mode', (tester) async {
    await pumpTall(tester, size: const Size(320, 2800), theme: AppTheme.dark);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Start runs today\'s exercises in the timer', (tester) async {
    await pumpTall(tester);
    final ids = today().day.exercises.map((e) => e.id).toList();

    await tester.tap(find.byKey(const Key('startTodayButton')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    final timer = tester.widget<WorkoutTimerScreen>(find.byType(WorkoutTimerScreen));
    expect(timer.queue.map((e) => e.id), ids);
    expect(timer.run?.onFeedback, isNotNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a swapped exercise replaces the plan\'s one and is remembered', (tester) async {
    // Moderate: its days always have a same-group exercise left to swap in.
    await exercises.chooseMonthlyLevel(PlanLevel.moderate);
    await pumpTall(tester);
    final before = today().day;
    final view = today().view;
    List<Exercise> optionsFor(int i) => swapOptions(
      day: before,
      index: i,
      level: view.level,
      age: profile.profile.age,
      bmi: view.suggestion.bmi,
    );
    // Some exercises have no other safe one in their muscle group; take the first that has.
    final at = List.generate(before.exercises.length, (i) => i).firstWhere((i) => optionsFor(i).isNotEmpty);
    final options = optionsFor(at);
    expect(options.every((e) => !before.exercises.contains(e)), isTrue);
    expect(options.every((e) => swapGroup(e) == swapGroup(before.exercises[at])), isTrue);

    await tester.tap(find.byKey(Key('swap-${at + 1}')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(options.first.name).last);
    await tester.pumpAndSettle();

    expect(today().day.exercises[at], options.first);
    expect(today().day.originalIds[at], before.exercises[at].id);
    expect(exercises.swaps, {'${before.day}:${before.exercises[at].id}': options.first.id});
    expect(
      find.descendant(of: find.byType(PlanExerciseRow).at(at), matching: find.text(options.first.name)),
      findsOneWidget,
    );
  });

  testWidgets('a half-done day offers to continue and shows what is done', (tester) async {
    final day = today().day;
    await exercises.savePartialDay(day.day, {day.exercises[0].id: 3, day.exercises[1].id: 1});
    await pumpTall(tester);

    expect(find.text('Continue Workout'), findsOneWidget);
    expect(find.textContaining('✓ Done'), findsOneWidget);
    expect(find.textContaining('1 of 3 sets done'), findsOneWidget);
    expect(find.byKey(const Key('swap-1')), findsNothing); // done: nothing to change
    expect(find.text('Change'), findsNWidgets(day.exercises.length - 1));

    await tester.tap(find.byKey(const Key('startOverButton')));
    await tester.pumpAndSettle();
    expect(find.text('Continue Workout'), findsNothing);
  });

  testWidgets('after finishing today: streak and totals update and the next day is offered', (tester) async {
    final day = today().day;
    await pumpTall(tester);
    await exercises.completeMonthlyDay(day.day);
    await exercises.saveWorkout(
      SavedWorkout(
        workoutId: 'a',
        planDay: day.day,
        title: 'Day 1',
        minutes: 14,
        kcal: 90,
        exerciseCount: 4,
        completedAt: DateTime.now().toUtc(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('DONE FOR TODAY · NEXT UP'), findsOneWidget);
    expect(find.text('Do the Next Day'), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('stat-exercises')), matching: find.text('4')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('stat-streak')), matching: find.text('1')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('stat-minutes')), matching: find.text('14')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('stat-kcal')), matching: find.text('≈ 90')), findsOneWidget);
  });

  testWidgets('the grid, full plan, history and library open their screens', (tester) async {
    await pumpTall(tester);

    Future<void> opens(Key key, Type screen) async {
      await tester.tap(find.byKey(key));
      await tester.pumpAndSettle();
      expect(find.byType(screen), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
    }

    await opens(const Key('grid-day-5'), PlanDayScreen);
    await opens(const Key('fullPlanButton'), MonthlyPlanScreen);
    await opens(const Key('workoutHistoryButton'), WorkoutHistoryScreen);
    await opens(const Key('libraryButton'), ExerciseLibraryScreen);
  });

  testWidgets('a finished month offers a new one', (tester) async {
    for (var day = 1; day <= planLength; day++) {
      await exercises.completeMonthlyDay(day);
    }
    await pumpTall(tester);
    expect(find.text('30 DAYS COMPLETE'), findsOneWidget);

    await tester.tap(find.byKey(const Key('newMonthButton')));
    await tester.pumpAndSettle();
    expect(exercises.monthlyCompleted, isEmpty);
    expect(find.text("TODAY'S WORKOUT"), findsOneWidget);
  });

  testWidgets('top-bar avatar navigates to the Profile screen', (tester) async {
    await pumpTall(tester);

    await tester.tap(find.byType(InitialsAvatar));
    await tester.pumpAndSettle();

    expect(find.text('Current Stats'), findsOneWidget);
  });

  testWidgets('a failed load shows a banner, and Retry loads it', (tester) async {
    final server = FakeExerciseService()..failReads = true;
    exercises = ExerciseProvider(service: server, tokenStorage: FakeTokenStorage()..savedToken = 't');
    await exercises.load();
    await pumpTall(tester);
    expect(find.textContaining('Saved progress not loaded.'), findsOneWidget);

    server.failReads = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Saved progress not loaded.'), findsNothing);
  });

  group('plan safety and effort', () {
    test('older or heavier users never get jumping exercises, also after swaps', () {
      for (final (age, weight) in [(50, 85.0), (22, 100.0), (65, 70.0)]) {
        profile
          ..updateSetupInfo(age: age, gender: 'female', activityLevel: 'active', goal: 'lose_weight')
          ..updateStats(heightCm: 165, weightKg: weight, targetWeightKg: 60);
        final jumping = allExercises.firstWhere((e) => !e.lowImpact);
        final view = exercises.planFor(profile.profile);
        for (final d in view.days) {
          expect(d.exercises.every((e) => e.lowImpact), isTrue, reason: '$age/$weight day ${d.day}');
        }
        final first = view.days.first;
        exercises.swapExercise(day: 1, originalId: first.originalIds.first, toId: jumping.id);
        expect(exercises.planFor(profile.profile).days.first.exercises.every((e) => e.lowImpact), isTrue);
        exercises.reset();
      }
    });

    test('effort adds or removes exercises on the coming days', () {
      int count() => exercises.planFor(profile.profile).days.first.exercises.length;
      final normal = count();
      exercises.giveFeedback(WorkoutFeedback.easy);
      expect(count(), normal + 1);
      exercises
        ..giveFeedback(WorkoutFeedback.hard)
        ..giveFeedback(WorkoutFeedback.hard);
      expect(count(), (normal - 1).clamp(3, 8));
    });
  });

  testWidgets('autoStart (the reminder\'s "Start workout") opens today\'s workout by itself', (tester) async {
    tester.view.physicalSize = const Size(400, 2600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final ids = today().day.exercises.map((e) => e.id).toList();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => HistoryProvider()),
          ChangeNotifierProvider.value(value: profile),
          ChangeNotifierProvider.value(value: exercises),
          ChangeNotifierProvider(create: (_) => RemindersProvider()),
        ],
        child: MaterialApp(theme: AppTheme.light, home: const ExerciseScreen(autoStart: true)),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    final timer = tester.widget<WorkoutTimerScreen>(find.byType(WorkoutTimerScreen));
    expect(timer.queue.map((e) => e.id), ids);
    await tester.pumpWidget(const SizedBox());
  });
}
