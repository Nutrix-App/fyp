import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:nutrix/data/coach_lines.dart';
import 'package:nutrix/data/exercise_data.dart';
import 'package:nutrix/data/exercise_motion.dart';
import 'package:nutrix/providers/exercise_provider.dart';
import 'package:nutrix/widgets/exercise_animation.dart';
import 'package:nutrix/providers/profile_provider.dart';
import 'package:nutrix/providers/workout_session_provider.dart';
import 'package:nutrix/screens/workout_timer_screen.dart';
import 'package:nutrix/services/workout_audio.dart';

import 'workout_session_provider_test.dart' show FakeTtsService;

class FakeMusic implements WorkoutMusic {
  final calls = <String>[];
  final cues = <CoachCue>[];

  @override
  Future<void> cue(CoachCue cue) async => cues.add(cue);
  @override
  Future<void> finish() async => calls.add('finish');

  @override
  Future<void> start() async => calls.add('start');
  @override
  Future<void> pause() async => calls.add('pause');
  @override
  Future<void> resume() async => calls.add('resume');
  @override
  Future<void> stop() async => calls.add('stop');
  @override
  Future<void> dispose() async => calls.add('dispose');
}

void main() {
  group('coach lines', () {
    test('every line has its own recording name and both languages', () {
      final ids = CoachLines.all.map((l) => l.id).toList();
      expect(ids.toSet().length, ids.length);
      for (final line in CoachLines.all) {
        expect(line.english, isNotEmpty);
        expect(line.romanUrdu, isNotEmpty);
      }
    });

    test('a spoken phrase finds its line, "Next up: X" too', () {
      expect(CoachLines.byEnglish(CoachLines.finish.english), CoachLines.finish);
      expect(CoachLines.byEnglish('Next up: Squats'), CoachLines.nextUp);
      expect(CoachLines.byEnglish('3'), CoachLines.countdown[3]);
      expect(CoachLines.byEnglish('something else'), isNull);
    });

    test('the coach starts, cheers in the middle of each set with a new line, and praises at the end', () {
      final tts = FakeTtsService();
      final session = WorkoutSessionProvider(tts: tts);
      final squat = allExercises.firstWhere((e) => e.name == 'Bodyweight Squats');
      session.start(exercises: [squat], level: 'beginner');
      expect(tts.spoken.first, CoachLines.start.english);
      while (session.phase != WorkoutPhase.complete) {
        session.tick();
      }
      final cheers = tts.spoken.where((s) => CoachLines.motivation.any((m) => m.english == s)).toList();
      expect(cheers.length, WorkoutSessionProvider.totalSets);
      expect(cheers.toSet().length, cheers.length); // a different one each set
      expect(tts.spoken.last, CoachLines.finish.english);
    });
  });

  group('coach voice and music', () {
    tearDown(() => pickedMotionFigure.value = null);

    test(
      'the male figure gets the male coach, the female figure the female coach; every line and the music exist',
      () {
        expect(coachClipAsset(MotionFigure.male, CoachCue.go), 'audio/coach/male/go.mp3');
        expect(
          coachClipAsset(MotionFigure.female, CoachCue.lastStretch),
          'audio/coach/female/last_stretch.mp3',
        );
        for (final f in MotionFigure.values) {
          for (final cue in CoachCue.values) {
            expect(File('assets/${coachClipAsset(f, cue)}').existsSync(), isTrue, reason: '$f $cue');
          }
        }
        expect(File('assets/$workoutBedAsset').existsSync(), isTrue);
      },
    );

    testWidgets('the figure picked on a how-to screen wins over the profile, until sign-out clears it', (
      tester,
    ) async {
      late BuildContext ctx;
      final profile = ProfileProvider(); // the dummy profile is female
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: profile,
          child: Builder(
            builder: (c) {
              ctx = c;
              return const SizedBox();
            },
          ),
        ),
      );
      expect(motionFigureOf(ctx, listen: false), MotionFigure.female);
      pickedMotionFigure.value = MotionFigure.male;
      expect(motionFigureOf(ctx, listen: false), MotionFigure.male);
      ExerciseProvider().reset();
      expect(pickedMotionFigure.value, isNull);
    });
  });

  group('when the coach speaks', () {
    test('a 25 s set: go, rhythm, halfway, last stretch, then the countdown', () {
      expect(coachCuesForSet(25), {8: CoachCue.rhythm, 13: CoachCue.halfway, 17: CoachCue.lastStretch});
    });

    test('a 40 s and a 60 s set', () {
      expect(coachCuesForSet(40), {11: CoachCue.rhythm, 20: CoachCue.halfway, 32: CoachCue.lastStretch});
      expect(coachCuesForSet(60), {
        16: CoachCue.rhythm,
        30: CoachCue.halfway,
        42: CoachCue.rhythm,
        52: CoachCue.lastStretch,
      });
    });

    test('lines never run into each other or into the countdown', () {
      for (var w = 12; w <= 120; w++) {
        final times = [0, ...coachCuesForSet(w).keys.toList()..sort()];
        for (var i = 1; i < times.length; i++) {
          expect(times[i] - times[i - 1], greaterThanOrEqualTo(3), reason: 'set of $w s: $times');
        }
        // Nothing but the countdown in the last 5 s; "Last stretch" ends first.
        expect(times.last, lessThanOrEqualTo(w - 7), reason: 'set of $w s');
      }
    });

    test('a whole beginner workout, second by second', () {
      final session = WorkoutSessionProvider();
      final heard = <String>[];
      var second = 0;
      session.onCue = (cue) => heard.add('$second ${cue.name}');
      final squat = allExercises.firstWhere((e) => e.name == 'Bodyweight Squats');
      session.start(exercises: [squat], level: 'beginner');
      while (session.phase != WorkoutPhase.complete) {
        second++;
        session.tick();
      }
      // Ready (3 s), then a 25 s set, a 30 s rest, ...: the first set and rest.
      expect(heard.take(16).toList(), [
        '0 three',
        '1 two',
        '2 one',
        '3 go',
        '11 rhythm',
        '16 halfway',
        '20 lastStretch',
        '23 five',
        '24 four',
        '25 three',
        '26 two',
        '27 one',
        '28 rest',
        '53 five',
        '54 four',
        '55 three',
      ]);
      expect(heard.where((h) => h.endsWith(' go')).length, 3); // one per set
      expect(heard.last, endsWith(' rest')); // "And rest. Great job." at the end
    });

    test('Done Set ends the set with "And rest", and Skip Rest starts the next with "Let\'s go"', () {
      final session = WorkoutSessionProvider();
      final heard = <CoachCue>[];
      session.onCue = heard.add;
      session.start(exercises: [allExercises.first], level: 'beginner');
      while (!session.canFinishSet) {
        session.tick();
      }
      heard.clear();
      session.finishSet();
      expect(heard, [CoachCue.rest]);
      session.skipRest();
      expect(heard, [CoachCue.rest, CoachCue.go]);
    });
  });

  group('workout music', () {
    late FakeMusic music;
    late WorkoutSessionProvider session;

    Future<void> open(WidgetTester tester) async {
      music = FakeMusic();
      session = WorkoutSessionProvider(tts: FakeTtsService());
      tester.view.physicalSize = const Size(420, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        ChangeNotifierProvider(
          create: (_) => ProfileProvider(),
          child: MaterialApp(
            home: WorkoutTimerScreen(
              queue: [allExercises.first],
              level: 'beginner',
              sessionProvider: session,
              music: music,
            ),
          ),
        ),
      );
    }

    testWidgets('starts with the workout and pauses / resumes with it', (tester) async {
      await open(tester);
      expect(music.calls, ['start']);

      await tester.tap(find.byKey(const Key('workout-pause')));
      await tester.pump();
      expect(music.calls.last, 'pause');

      await tester.tap(find.byKey(const Key('workout-pause')));
      await tester.pump();
      expect(music.calls.last, 'resume');
    });

    testWidgets('the music button turns it off and on', (tester) async {
      await open(tester);
      await tester.tap(find.byKey(const Key('workout-music')));
      await tester.pump();
      expect(music.calls.last, 'stop');
      expect(find.byIcon(Icons.music_off_rounded), findsOneWidget);

      await tester.tap(find.byKey(const Key('workout-music')));
      await tester.pump();
      expect(music.calls.last, 'start');
    });

    testWidgets("the coach's lines go to the player, but not while the music button is off", (tester) async {
      await open(tester);
      while (session.phase == WorkoutPhase.ready) {
        session.tick();
      }
      expect(music.cues.last, CoachCue.go);
      await tester.tap(find.byKey(const Key('workout-music')));
      await tester.pump();
      final before = music.cues.length;
      for (var i = 0; i < 20; i++) {
        session.tick();
      }
      expect(music.cues.length, before);
    });

    testWidgets(
      'the music ends when the workout is done (the last line plays out), and all stops when the screen closes',
      (tester) async {
        await open(tester);
        while (session.phase != WorkoutPhase.complete) {
          session.tick();
        }
        await tester.pump();
        expect(music.calls.last, 'finish');
        expect(music.cues.last, CoachCue.rest);

        await tester.pumpWidget(const SizedBox());
        expect(music.calls.last, 'dispose');
      },
    );
  });

  test('the coach never takes the audio focus from the music (Android)', () {
    // A player that asks for focus makes Android stop our music player for good.
    expect(coachVoiceContext.android.audioFocus, AndroidAudioFocus.none);
    expect(workoutMusicContext.android.audioFocus, AndroidAudioFocus.gain);
    expect(coachVoiceContext.android.usageType, AndroidUsageType.media);
  });
}
