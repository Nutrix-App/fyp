import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:nutrix/data/exercise_data.dart';
import 'package:nutrix/providers/exercise_provider.dart';
import 'package:nutrix/providers/profile_provider.dart';
import 'package:nutrix/providers/workout_session_provider.dart';
import 'package:nutrix/screens/challenge_detail_screen.dart';
import 'package:nutrix/screens/custom_plan_builder_screen.dart';
import 'package:nutrix/screens/exercise_detail_screen.dart';
import 'package:nutrix/screens/workout_timer_screen.dart';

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

  testWidgets('opening a challenge day and going back does not complete it', (tester) async {
    final exercises = ExerciseProvider();
    final package = challengePackages.first;
    await exercises.startChallenge(package.id);
    await pump(tester, exercises, ChallengeDetailScreen(package: package));

    await tester.tap(find.text('Go').first);
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(exercises.isDayCompleted(package.id, 1), isFalse);
  });

  testWidgets('Start begins with the exercise that was opened and wraps round', (tester) async {
    final queue = allExercises.take(3).toList();
    await pump(
      tester,
      ExerciseProvider(),
      ExerciseDetailScreen(exercise: queue[2], queue: queue, level: 'beginner'),
    );

    await tester.tap(find.text('Start Exercise'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    final timer = tester.widget<WorkoutTimerScreen>(find.byType(WorkoutTimerScreen));
    expect(timer.queue.map((e) => e.id), [queue[2].id, queue[0].id, queue[1].id]);
    await tester.pumpWidget(const SizedBox()); // stop the periodic timer
  });

  testWidgets('a reps exercise shows its target and Done Set ends the set early', (tester) async {
    final reps = allExercises.firstWhere((e) => e.duration.contains('reps'));
    final session = WorkoutSessionProvider();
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

  testWidgets('a saved plan can be deleted after confirming', (tester) async {
    final exercises = ExerciseProvider();
    await exercises.saveCustomPlan(
      CustomPlan(
        id: 'p1',
        title: 'Morning plan',
        bodyParts: const ['abs'],
        level: 'beginner',
        durationMinutes: 15,
        exercises: allExercises.take(2).toList(),
        createdAt: DateTime(2026, 12, 15),
      ),
    );
    await pump(tester, exercises, const CustomPlanBuilderScreen());

    await tester.tap(find.byKey(const Key('delete-plan-p1')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(exercises.customPlans, hasLength(1));

    await tester.tap(find.byKey(const Key('delete-plan-p1')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(exercises.customPlans, isEmpty);
    expect(find.text('Morning plan'), findsNothing);
  });
}
