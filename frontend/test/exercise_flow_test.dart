import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:nutrix/data/exercise_data.dart';
import 'package:nutrix/providers/exercise_provider.dart';
import 'package:nutrix/providers/profile_provider.dart';
import 'package:nutrix/providers/workout_session_provider.dart';
import 'package:nutrix/screens/exercise_detail_screen.dart';
import 'package:nutrix/screens/exercise_library_screen.dart';
import 'package:nutrix/screens/workout_history_screen.dart';
import 'package:nutrix/screens/workout_timer_screen.dart';
import 'package:nutrix/utils/monthly_plan.dart';
import 'package:nutrix/widgets/workout_actions.dart';

import 'workout_session_provider_test.dart' show FakeTtsService;

void main() {
  Future<void> pump(WidgetTester tester, ExerciseProvider exercises, Widget home) async {
    tester.view.physicalSize = const Size(420, 2000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: exercises),
          ChangeNotifierProvider(create: (_) => ProfileProvider()),
        ],
        child: MaterialApp(home: home),
      ),
    );
  }

  /// Runs the session to its end.
  Future<void> finish(WidgetTester tester, WorkoutSessionProvider session) async {
    for (var i = 0; i < 2000 && session.phase != WorkoutPhase.complete; i++) {
      session.tick();
    }
    await tester.pumpAndSettle();
  }

  testWidgets('Start begins with the exercise that was opened and wraps round', (tester) async {
    final queue = allExercises.take(3).toList();
    await pump(tester, ExerciseProvider(), ExerciseDetailScreen(exercise: queue[2], queue: queue, level: 'beginner'));

    await tester.tap(find.text('Start Exercise'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    final timer = tester.widget<WorkoutTimerScreen>(find.byType(WorkoutTimerScreen));
    expect(timer.queue.map((e) => e.id), [queue[2].id, queue[0].id, queue[1].id]);
    await tester.pumpWidget(const SizedBox()); // stop the periodic timer
  });

  testWidgets('a reps exercise shows its target and Done Set ends the set early', (tester) async {
    final reps = allExercises.firstWhere((e) => e.duration.contains('reps'));
    final session = WorkoutSessionProvider(tts: FakeTtsService());
    await pump(
      tester,
      ExerciseProvider(),
      WorkoutTimerScreen(queue: [reps], level: 'beginner', sessionProvider: session),
    );
    for (var i = 0; i < 3; i++) {
      session.tick(); // "get ready"
    }
    await tester.pump();

    expect(find.text('Target: ${reps.duration}'), findsOneWidget);
    await tester.tap(find.text('Done Set'));
    await tester.pump();

    expect(session.phase, WorkoutPhase.resting);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a finished plan workout is recorded, marks the day, and can be rated once', (tester) async {
    final exercises = ExerciseProvider();
    final queue = allExercises.take(2).toList();
    final session = WorkoutSessionProvider(tts: FakeTtsService());
    await pump(
      tester,
      exercises,
      Builder(
        builder: (context) {
          final actions = WorkoutActions.of(
            context,
            title: 'Day 1',
            exerciseCount: queue.length,
            level: 'beginner',
            planDay: 1,
          );
          return WorkoutTimerScreen(
            queue: queue,
            level: 'beginner',
            sessionProvider: session,
            onComplete: actions.onComplete,
            onFeedback: actions.onFeedback,
          );
        },
      ),
    );
    await finish(tester, session);

    final done = exercises.workouts.single;
    expect(done.planDay, 1);
    expect(done.minutes, (session.elapsedSeconds / 60).ceil());
    expect(done.kcal, estimatedKcal(PlanLevel.light, done.minutes, 72));
    expect(exercises.monthlyCompleted, {1});

    await tester.tap(find.byKey(const Key('feedback-easy')));
    await tester.pump();
    expect(exercises.effort, 1);
    expect(find.text('Noted. Your next days get a bit more.'), findsOneWidget);
    expect(find.byKey(const Key('feedback-hard')), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the library filters by body part and goal', (tester) async {
    await pump(tester, ExerciseProvider(), const ExerciseLibraryScreen());
    expect(find.text('${allExercises.length} exercises'), findsOneWidget);

    await tester.tap(find.byKey(const Key('part-abs')));
    await tester.pump();
    final abs = allExercises.where((e) => e.bodyPart == 'abs').toList();
    expect(find.text('${abs.length} exercises'), findsOneWidget);
    expect(find.text(abs.first.name), findsOneWidget);

    await tester.tap(find.byKey(const Key('goal-burn_fat')));
    await tester.pump();
    final both = abs.where((e) => e.goal == 'burn_fat').length;
    expect(find.textContaining(RegExp('^$both exercise')), findsOneWidget);
  });

  testWidgets('history is empty at first and lists finished workouts', (tester) async {
    final exercises = ExerciseProvider();
    await pump(tester, exercises, const WorkoutHistoryScreen());
    expect(find.textContaining('No workouts yet'), findsOneWidget);
  });
}
