import 'package:flutter_test/flutter_test.dart';

import 'package:nutrix/data/exercise_data.dart';
import 'package:nutrix/providers/workout_session_provider.dart';
import 'package:nutrix/services/tts_service.dart';
import 'package:nutrix/data/coach_lines.dart';

/// Records every phrase spoken instead of calling the real (platform-
/// channel-backed) flutter_tts, so timer-logic tests never touch a real
/// TTS engine.
class FakeTtsService implements TtsService {
  final List<String> spoken = [];

  @override
  Future<void> speak(String text) async => spoken.add(text);

  @override
  Future<void> stop() async {}
}

Exercise _ex(String name, {int minAge = 13, int maxAge = 99}) => Exercise(
  name: name,
  bodyPart: 'abs',
  level: 'beginner',
  duration: '10 sec',
  instructions: const ['step'],
  commonMistakes: const ['mistake'],
  musclesWorked: const ['abs'],
  goal: 'keep_fit',
  minAge: minAge,
  maxAge: maxAge,
);

void main() {
  group('start', () {
    test('begins in the "ready" phase with a 3-second countdown and speaks "Get ready!"', () {
      final tts = FakeTtsService();
      final session = WorkoutSessionProvider(tts: tts);

      session.start(exercises: [_ex('Plank')], level: 'beginner');

      expect(session.phase, WorkoutPhase.ready);
      expect(session.remainingSeconds, 3);
      expect(tts.spoken, [CoachLines.start.english]);
    });

    test('an empty exercise list starts already complete', () {
      final session = WorkoutSessionProvider(tts: FakeTtsService());
      session.start(exercises: const [], level: 'beginner');
      expect(session.phase, WorkoutPhase.complete);
    });
  });

  group('ready -> working transition', () {
    test('after the 3-second ready countdown, moves to working and speaks "Go!"', () {
      final tts = FakeTtsService();
      final session = WorkoutSessionProvider(tts: tts);
      session.start(exercises: [_ex('Plank')], level: 'beginner');

      session.tick();
      session.tick();
      session.tick(); // 3rd tick hits 0 -> advances

      expect(session.phase, WorkoutPhase.working);
      expect(session.remainingSeconds, 25); // beginner work duration
      expect(tts.spoken, contains(CoachLines.go.english));
    });
  });

  group('working phase countdown cues', () {
    test('speaks a halfway cue and a final 5-second countdown', () {
      final tts = FakeTtsService();
      final session = WorkoutSessionProvider(tts: tts);
      session.start(exercises: [_ex('Plank')], level: 'beginner');
      for (var i = 0; i < 3; i++) {
        session.tick(); // clear the ready phase
      }
      tts.spoken.clear();

      // beginner work = 25s; tick down to halfway (12) then to the end.
      for (var i = 0; i < 25; i++) {
        session.tick();
      }

      expect(tts.spoken, contains(CoachLines.motivation.first.english));
      expect(tts.spoken, containsAll(['5', '4', '3', '2', '1']));
    });
  });

  group('working -> resting -> next set/exercise', () {
    test('after the last tick of a work interval with more sets left, moves to resting', () {
      final tts = FakeTtsService();
      final session = WorkoutSessionProvider(tts: tts);
      session.start(exercises: [_ex('Plank')], level: 'beginner');
      for (var i = 0; i < 3; i++) {
        session.tick();
      }
      for (var i = 0; i < 25; i++) {
        session.tick();
      }

      expect(session.phase, WorkoutPhase.resting);
      expect(session.remainingSeconds, 30); // beginner rest duration
      expect(session.currentSet, 1); // still set 1 — rest happens *after* set 1
      expect(tts.spoken, contains(CoachLines.rest.english));
    });

    test('after resting completes, advances to the next set of the same exercise', () {
      final session = WorkoutSessionProvider(tts: FakeTtsService());
      session.start(exercises: [_ex('Plank')], level: 'beginner');
      for (var i = 0; i < 3 + 25; i++) {
        session.tick(); // through ready + set 1's work
      }
      for (var i = 0; i < 30; i++) {
        session.tick(); // through the rest period
      }

      expect(session.phase, WorkoutPhase.working);
      expect(session.currentSet, 2);
      expect(session.exerciseIndex, 0); // same exercise
      expect(session.remainingSeconds, 25);
    });

    test('after the final set of an exercise, rest leads into the next exercise with a "Next up" cue', () {
      final tts = FakeTtsService();
      final session = WorkoutSessionProvider(tts: tts);
      session.start(exercises: [_ex('Plank'), _ex('Crunches')], level: 'beginner');

      // ready (3) + 3 sets of (25s work + 30s rest) = 3 + 3*55 = 168 ticks
      // to land exactly at the moment the exercise itself finishes and
      // the *next exercise's* first work interval begins.
      for (var i = 0; i < 3 + 3 * (25 + 30); i++) {
        session.tick();
      }

      expect(session.exerciseIndex, 1);
      expect(session.currentExercise?.name, 'Crunches');
      expect(session.currentSet, 1);
      expect(session.phase, WorkoutPhase.working);
      expect(tts.spoken, contains('Next up: Crunches'));
    });
  });

  group('completion', () {
    test('finishing the last set of the last exercise moves to complete and speaks a completion cue', () {
      final tts = FakeTtsService();
      final session = WorkoutSessionProvider(tts: tts);
      session.start(exercises: [_ex('Plank')], level: 'beginner');

      // ready (3) + 2 full (work+rest) cycles + the final work interval.
      for (var i = 0; i < 3 + 2 * (25 + 30) + 25; i++) {
        session.tick();
      }

      expect(session.phase, WorkoutPhase.complete);
      expect(tts.spoken, contains(CoachLines.finish.english));
    });

    test('tick is a no-op once complete', () {
      final session = WorkoutSessionProvider(tts: FakeTtsService());
      session.start(exercises: [_ex('Plank')], level: 'beginner');
      for (var i = 0; i < 3 + 3 * (25 + 30); i++) {
        session.tick();
      }
      expect(session.phase, WorkoutPhase.complete);

      session.tick(); // should not throw or change state
      expect(session.phase, WorkoutPhase.complete);
    });
  });

  group('pause/resume', () {
    test('tick does nothing while paused', () {
      final session = WorkoutSessionProvider(tts: FakeTtsService());
      session.start(exercises: [_ex('Plank')], level: 'beginner');
      session.pause();

      session.tick();
      session.tick();

      expect(session.phase, WorkoutPhase.ready);
      expect(session.remainingSeconds, 3);
      expect(session.isPaused, isTrue);
    });

    test('resume lets tick continue decrementing', () {
      final session = WorkoutSessionProvider(tts: FakeTtsService());
      session.start(exercises: [_ex('Plank')], level: 'beginner');
      session.pause();
      session.tick();
      session.resume();
      session.tick();

      expect(session.remainingSeconds, 2);
    });
  });

  group('skipRest', () {
    test('jumps straight to the next work interval, skipping the remaining rest', () {
      final session = WorkoutSessionProvider(tts: FakeTtsService());
      session.start(exercises: [_ex('Plank')], level: 'beginner');
      for (var i = 0; i < 3 + 25; i++) {
        session.tick(); // ready + full work interval -> now resting
      }
      expect(session.phase, WorkoutPhase.resting);

      session.skipRest();

      expect(session.phase, WorkoutPhase.working);
      expect(session.currentSet, 2);
      expect(session.remainingSeconds, 25);
    });

    test('does nothing if not currently resting', () {
      final session = WorkoutSessionProvider(tts: FakeTtsService());
      session.start(exercises: [_ex('Plank')], level: 'beginner');
      session.skipRest(); // still in "ready"
      expect(session.phase, WorkoutPhase.ready);
      expect(session.remainingSeconds, 3);
    });
  });

  group('reset', () {
    test('returns to idle with an empty queue', () {
      final session = WorkoutSessionProvider(tts: FakeTtsService());
      session.start(exercises: [_ex('Plank')], level: 'beginner');
      session.reset();

      expect(session.phase, WorkoutPhase.idle);
      expect(session.queue, isEmpty);
      expect(session.remainingSeconds, 0);
    });
  });

  group('Done Set needs half the set', () {
    WorkoutSessionProvider working(String level) {
      final session = WorkoutSessionProvider(tts: FakeTtsService())
        ..start(exercises: allExercises.take(2).toList(), level: level);
      while (session.phase == WorkoutPhase.ready) {
        session.tick();
      }
      return session;
    }

    test('a tap two seconds in does not count as a set', () {
      final session = working('beginner')
        ..tick()
        ..tick();
      expect(session.canFinishSet, isFalse);
      expect(session.secondsUntilDoneSet, 11);
      session.finishSet();
      expect(session.phase, WorkoutPhase.working);
      expect(session.newSets, 0);
    });

    test('after half the set it ends the set and counts it', () {
      final session = working('beginner');
      for (var i = 0; i < 13; i++) {
        session.tick();
      }
      expect(session.canFinishSet, isTrue);
      session.finishSet();
      expect(session.phase, WorkoutPhase.resting);
      expect(session.newSets, 1);
    });

    test('the half follows the level', () {
      expect(working('beginner').minSetSeconds, 13); // 25 s sets
      expect(working('intermediate').minSetSeconds, 20); // 40 s
      expect(working('advanced').minSetSeconds, 30); // 60 s
    });

    test('nothing to finish while resting or getting ready', () {
      final session = WorkoutSessionProvider(tts: FakeTtsService())
        ..start(exercises: allExercises.take(1).toList(), level: 'beginner');
      expect(session.canFinishSet, isFalse);
      expect(session.secondsUntilDoneSet, 0);
    });
  });

  group('continuing after sets done earlier', () {
    test('starts at the first unfinished set and skips finished exercises', () {
      final queue = allExercises.take(3).toList();
      final session = WorkoutSessionProvider(tts: FakeTtsService())
        ..start(exercises: queue, level: 'beginner', doneSets: {queue[0].id: 3, queue[1].id: 2});
      expect(session.currentExercise, queue[1]);
      expect(session.currentSet, 3);
      expect(session.newSets, 0);

      while (session.phase == WorkoutPhase.ready) {
        session.tick();
      }
      while (!session.canFinishSet) {
        session.tick();
      }
      session.finishSet();
      expect(session.upNext, queue[2]);
      expect(session.progress.sets, {queue[0].id: 3, queue[1].id: 3});
      expect((session.progress.newSets, session.progress.newExercises), (1, 1));
    });

    test('everything already done is complete at once', () {
      final queue = allExercises.take(1).toList();
      final session = WorkoutSessionProvider(tts: FakeTtsService())
        ..start(exercises: queue, level: 'beginner', doneSets: {queue[0].id: 3});
      expect(session.phase, WorkoutPhase.complete);
    });
  });
}
