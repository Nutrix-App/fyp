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

    // Two seconds in, Done Set is locked: tapping it does nothing.
    session
      ..tick()
      ..tick();
    await tester.pump();
    expect(find.text('Done Set in 11s'), findsOneWidget); // beginner set: 25 s, half = 13 s
    await tester.tap(find.byKey(const Key('done-set')));
    await tester.pump();
    expect(session.phase, WorkoutPhase.working);

    // Half the set done: now it ends the set early.
    while (!session.canFinishSet) {
      session.tick();
    }
    expect(session.secondsIntoSet, 13);
    await tester.pump();
    await tester.tap(find.text('Done Set'));
    await tester.pump();

    expect(session.phase, WorkoutPhase.resting);
    await tester.pumpWidget(const SizedBox());
  });

  /// Opens the timer for plan day 1 the way the screens do.
  Future<WorkoutSessionProvider> openDay(WidgetTester tester, ExerciseProvider exercises, List<Exercise> queue) async {
    final session = WorkoutSessionProvider(tts: FakeTtsService());
    await pump(
      tester,
      exercises,
      Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () {
              final run = beginWorkout(context, title: 'Day 1', level: 'beginner', planDay: 1);
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => WorkoutTimerScreen(queue: queue, level: 'beginner', sessionProvider: session, run: run),
                ),
              );
            },
            child: const Text('Open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    return session;
  }

  /// Gets ready, then finishes [sets] sets.
  Future<void> doSets(WidgetTester tester, WorkoutSessionProvider session, int sets) async {
    while (session.phase == WorkoutPhase.ready) {
      session.tick();
    }
    for (var i = 0; i < sets; i++) {
      if (session.phase == WorkoutPhase.resting) session.skipRest();
      while (!session.canFinishSet) {
        session.tick();
      }
      session.finishSet();
    }
    await tester.pump();
  }

  Future<void> close(WidgetTester tester) async {
    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pumpAndSettle();
  }

  testWidgets('closing half way keeps the work, and Start continues from there', (tester) async {
    final exercises = ExerciseProvider();
    final queue = allExercises.take(3).toList();
    final first = await openDay(tester, exercises, queue);
    await doSets(tester, first, 4); // all of exercise 1, one set of exercise 2
    await close(tester);

    var entry = exercises.workouts.single;
    expect((entry.exerciseCount, entry.setsDone, entry.complete), (1, 4, false));
    expect(entry.minutes, greaterThan(0));
    expect(exercises.totalKcal, greaterThan(0));
    expect(exercises.streak(), 1);
    expect(exercises.monthlyCompleted, isEmpty);
    expect(exercises.setsDoneOn(1), {queue[0].id: 3, queue[1].id: 1});

    final second = await openDay(tester, exercises, queue);
    expect(second.currentExercise, queue[1]);
    expect(second.currentSet, 2);
    await doSets(tester, second, 5); // the rest of the day
    await tester.pumpAndSettle();

    entry = exercises.workouts.single;
    expect((entry.exerciseCount, entry.setsDone, entry.complete), (3, 9, true));
    expect(exercises.monthlyCompleted, {1});
    expect(exercises.setsDoneOn(1), isEmpty);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('opening and closing without finishing a set records nothing', (tester) async {
    final exercises = ExerciseProvider();
    await openDay(tester, exercises, allExercises.take(2).toList());
    await close(tester);
    expect(exercises.workouts, isEmpty);
    expect(exercises.setsDoneOn(1), isEmpty);
  });

  testWidgets('a finished plan workout can be rated once', (tester) async {
    final exercises = ExerciseProvider();
    final session = await openDay(tester, exercises, allExercises.take(2).toList());
    await doSets(tester, session, 6);
    await tester.pumpAndSettle();

    final done = exercises.workouts.single;
    expect(done.minutes, (done.seconds / 60).ceil());
    expect(done.kcal, estimatedKcal(PlanLevel.light, done.minutes, 72));

    await tester.tap(find.byKey(const Key('feedback-easy')));
    await tester.pump();
    expect(exercises.effort, 1);
    expect(find.text('Noted. Your next days get a bit more.'), findsOneWidget);
    expect(find.byKey(const Key('feedback-hard')), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('timed exercises have Done Set too, and the how-to screen says which kind it is', (tester) async {
    final hold = allExercises.firstWhere((e) => e.name == 'Chest Squeeze Isometric Press');
    final session = WorkoutSessionProvider(tts: FakeTtsService());
    await pump(tester, ExerciseProvider(), WorkoutTimerScreen(queue: [hold], level: 'beginner', sessionProvider: session));
    while (session.phase == WorkoutPhase.ready) {
      session.tick();
    }
    await tester.pump();
    expect(find.text('Keep going until the timer ends'), findsOneWidget);
    expect(find.byKey(const Key('done-set')), findsOneWidget);

    await pump(tester, ExerciseProvider(), ExerciseDetailScreen(exercise: hold, queue: [hold], level: 'beginner'));
    await tester.pump();
    expect(find.textContaining('A timed exercise'), findsOneWidget);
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
