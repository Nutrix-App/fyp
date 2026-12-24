import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:nutrix/data/exercise_data.dart';
import 'package:nutrix/providers/exercise_provider.dart';
import 'package:nutrix/providers/profile_provider.dart';
import 'package:nutrix/providers/workout_session_provider.dart';
import 'package:nutrix/screens/workout_timer_screen.dart';
import 'package:nutrix/services/workout_audio.dart';
import 'package:nutrix/widgets/brand_motion.dart' show kSaffron;
import 'package:nutrix/widgets/exercise_animation.dart';

import 'workout_session_provider_test.dart' show FakeTtsService;

class _SilentMusic implements WorkoutMusic {
  @override
  Future<void> cue(CoachCue cue) async {}
  @override
  Future<void> finish() async {}
  @override
  Future<void> start() async {}
  @override
  Future<void> pause() async {}
  @override
  Future<void> resume() async {}
  @override
  Future<void> stop() async {}
  @override
  Future<void> dispose() async {}
}

/// The timer's approved design C ("Big animation"): animation on top, a
/// panel below with the name, set dots, a big m:ss clock, a progress line,
/// and the pause + main buttons.
void main() {
  final reps = allExercises.firstWhere((e) => e.duration.contains('reps'));

  Future<WorkoutSessionProvider> open(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    ThemeData? theme,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    tester.view.padding = const FakeViewPadding(top: 47, bottom: 34);
    tester.view.viewPadding = const FakeViewPadding(top: 47, bottom: 34);
    addTearDown(tester.view.reset);
    final session = WorkoutSessionProvider(tts: FakeTtsService());
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ExerciseProvider()),
          ChangeNotifierProvider(create: (_) => ProfileProvider()),
        ],
        child: MaterialApp(
          theme: theme,
          home: WorkoutTimerScreen(
            queue: [reps, allExercises.firstWhere((e) => e != reps)],
            level: 'beginner',
            sessionProvider: session,
            music: _SilentMusic(),
          ),
        ),
      ),
    );
    while (session.phase == WorkoutPhase.ready) {
      session.tick();
    }
    await tester.pump();
    return session;
  }

  Color dotColor(WidgetTester tester, int i) =>
      ((tester.widget<Container>(find.byKey(Key('set-dot-$i')))).decoration! as BoxDecoration).color!;

  testWidgets('working: animation on top, panel with name, target, dots, m:ss clock and a locked Done Set', (tester) async {
    final session = await open(tester);
    expect(tester.takeException(), isNull);

    final panel = tester.getRect(find.byKey(const Key('timer-panel')));
    expect(panel.bottom, 844);
    expect(tester.getRect(find.byType(ExerciseAnimation)).bottom, lessThanOrEqualTo(panel.top + 1));

    expect(find.text(reps.name), findsOneWidget);
    expect(find.text('Target: ${reps.duration}'), findsOneWidget);
    expect(find.text('Exercise 1 of 2 · Set 1 of 3'), findsOneWidget);

    final secs = session.remainingSeconds;
    expect(find.text('${secs ~/ 60}:${(secs % 60).toString().padLeft(2, '0')}'), findsOneWidget);

    expect(find.byKey(const Key('set-dot-2')), findsOneWidget);
    expect(dotColor(tester, 0), kSaffron); // the set in progress
    expect(find.textContaining('Done Set in'), findsOneWidget);

    // The buttons stay above the gesture bar, the top buttons below the notch.
    expect(tester.getRect(find.byKey(const Key('done-set'))).bottom, lessThanOrEqualTo(844 - 34));
    expect(tester.getRect(find.byKey(const Key('workout-music'))).top, greaterThan(47));
  });

  testWidgets('rest: "Rest", what comes next, and a Skip Rest button', (tester) async {
    final session = await open(tester);
    while (session.phase == WorkoutPhase.working) {
      session.tick();
    }
    await tester.pump();
    expect(session.phase, WorkoutPhase.resting);
    expect(find.text('Rest'), findsOneWidget);
    expect(find.text('Next: set 2 of 3'), findsOneWidget);
    expect(dotColor(tester, 0), isNot(kSaffron)); // first set done

    await tester.tap(find.text('Skip Rest'));
    await tester.pump();
    expect(session.phase, WorkoutPhase.working);
  });

  testWidgets('the round button pauses and resumes', (tester) async {
    final session = await open(tester);
    expect(find.byIcon(Icons.pause_rounded), findsOneWidget);
    await tester.tap(find.byKey(const Key('workout-pause')));
    await tester.pump();
    expect(session.isPaused, isTrue);
    expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
    await tester.tap(find.byKey(const Key('workout-pause')));
    await tester.pump();
    expect(session.isPaused, isFalse);
  });

  testWidgets('a small phone and dark mode draw without errors', (tester) async {
    await open(tester, size: const Size(360, 640));
    expect(tester.takeException(), isNull);
    await open(tester, theme: ThemeData.dark());
    expect(tester.takeException(), isNull);
  });
}
