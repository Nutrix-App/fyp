import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:nutrix/models/saved_exercise_progress.dart';
import 'package:nutrix/providers/exercise_provider.dart';
import 'package:nutrix/utils/monthly_plan.dart';

import 'support/fake_exercise_service.dart';
import 'support/fake_token_storage.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  // 12:00 in Pakistan.
  DateTime noon(int day) => DateTime.utc(2026, 12, day, 7);

  SavedWorkout workout(String id, DateTime at, {int? planDay, int minutes = 10, int kcal = 50, bool complete = true}) =>
      SavedWorkout(
    workoutId: id,
    planDay: planDay,
    title: 'W$id',
    minutes: minutes,
    kcal: kcal,
    exerciseCount: 4,
    complete: complete,
    completedAt: at,
  );

  group('effort', () {
    test('"too easy" adds, "too hard" takes away, within -2..2', () async {
      final provider = ExerciseProvider();
      await provider.giveFeedback(WorkoutFeedback.good);
      expect(provider.effort, 0);
      for (var i = 0; i < 4; i++) {
        await provider.giveFeedback(WorkoutFeedback.easy);
      }
      expect(provider.effort, 2);
      await provider.giveFeedback(WorkoutFeedback.hard);
      expect(provider.effort, 1);
    });

    test('changing level or restarting clears days, swaps and effort', () async {
      final provider = ExerciseProvider();
      await provider.completeMonthlyDay(1);
      await provider.giveFeedback(WorkoutFeedback.easy);
      await provider.swapExercise(day: 2, originalId: 'crunches', toId: 'dead_bug');

      await provider.chooseMonthlyLevel(PlanLevel.heavy);
      expect(provider.monthlyCompleted, isEmpty);
      expect(provider.effort, 0);
      expect(provider.swaps, isEmpty);
    });

    test('choosing the original exercise again removes the swap', () async {
      final provider = ExerciseProvider();
      await provider.swapExercise(day: 2, originalId: 'crunches', toId: 'dead_bug');
      expect(provider.swaps, {'2:crunches': 'dead_bug'});
      await provider.swapExercise(day: 2, originalId: 'crunches', toId: 'crunches');
      expect(provider.swaps, isEmpty);
    });
  });

  group('workout history', () {
    test('totals, and saving the same entry again replaces it', () async {
      final provider = ExerciseProvider();
      await provider.saveWorkout(workout('a', noon(10), planDay: 1, minutes: 4, kcal: 30, complete: false));
      await provider.saveWorkout(workout('a', noon(10), planDay: 1, minutes: 12, kcal: 80));
      await provider.saveWorkout(workout('b', noon(11), minutes: 5, kcal: 20));

      expect(provider.workouts.map((w) => w.workoutId), ['a', 'b']);
      expect(provider.totalMinutes, 17);
      expect(provider.totalKcal, 100);
      expect(provider.totalExercises, 8);
    });

    test('a half-done day is remembered until the day is completed', () async {
      final provider = ExerciseProvider();
      await provider.savePartialDay(2, {'crunches': 3, 'dead_bug': 1});
      expect(provider.setsDoneOn(2), {'crunches': 3, 'dead_bug': 1});
      expect(provider.setsDoneOn(3), isEmpty);

      await provider.completeMonthlyDay(2);
      expect(provider.setsDoneOn(2), isEmpty);

      await provider.savePartialDay(3, {'crunches': 1});
      await provider.startDayOver();
      expect(provider.setsDoneOn(3), isEmpty);
    });

    test('done today means a plan workout on the Pakistani date', () async {
      final provider = ExerciseProvider();
      await provider.saveWorkout(workout('practice', noon(16)));
      expect(provider.planWorkoutDoneToday(now: noon(16)), isFalse);
      // 20:30 UTC on the 15th is already the 16th in Pakistan.
      // half done does not count as done
      await provider.saveWorkout(workout('half', noon(16), planDay: 1, complete: false));
      expect(provider.planWorkoutDoneToday(now: noon(16)), isFalse);
      await provider.saveWorkout(workout('a', DateTime.utc(2026, 12, 15, 20, 30), planDay: 1));
      expect(provider.planWorkoutDoneToday(now: noon(16)), isTrue);
      expect(provider.planWorkoutDoneToday(now: noon(17)), isFalse);
    });

    test('the streak survives up to two days off and ends after three', () async {
      final provider = ExerciseProvider();
      expect(provider.streak(now: noon(16)), 0);
      for (final day in [1, 9, 12, 14, 14]) {
        await provider.saveWorkout(workout('$day-${provider.workouts.length}', noon(day)));
      }
      // 9, 12, 14 are in a row; 1 -> 9 is a break. Two workouts on the 14th count once.
      expect(provider.streak(now: noon(14)), 3);
      expect(provider.streak(now: noon(17)), 3);
      expect(provider.streak(now: noon(18)), 0);
    });
  });

  group('saved to the account (/api/exercise)', () {
    late FakeExerciseService server;
    late FakeTokenStorage tokens;

    ExerciseProvider synced() => ExerciseProvider(service: server, tokenStorage: tokens);

    setUp(() {
      server = FakeExerciseService();
      tokens = FakeTokenStorage()..savedToken = 'token-1';
    });

    test('every change is saved, and a new app session loads it back', () async {
      final a = synced();
      expect(await a.chooseMonthlyLevel(PlanLevel.heavy), isTrue);
      expect(await a.swapExercise(day: 3, originalId: 'crunches', toId: 'dead_bug'), isTrue);
      expect(await a.saveWorkout(workout('a', noon(10), planDay: 1)), isTrue);
      expect(await a.completeMonthlyDay(1), isTrue);
      expect(await a.savePartialDay(2, {'crunches': 2}), isTrue);
      expect(await a.giveFeedback(WorkoutFeedback.easy), isTrue);
      expect(server.tokensSeen.toSet(), {'token-1'});

      final b = synced(); // app restart: empty until load()
      expect(b.isReady, isFalse);
      await b.load();
      expect(b.isReady, isTrue);
      expect(b.chosenLevel, PlanLevel.heavy);
      expect(b.swaps, {'3:crunches': 'dead_bug'});
      expect(b.monthlyCompleted, {1});
      expect(b.setsDoneOn(2), {'crunches': 2}); // continue after logging in again
      expect(b.effort, 1);
      expect(b.workouts.single.workoutId, 'a');
    });

    test('a failed save is undone and reported', () async {
      final a = synced();
      await a.completeMonthlyDay(1);
      server.failWrites = true;

      expect(await a.saveWorkout(workout('b', noon(10), planDay: 2)), isFalse);
      expect(a.workouts, isEmpty);
      expect(await a.savePartialDay(2, {'crunches': 1}), isFalse);
      expect(a.setsDoneOn(2), isEmpty);
      expect(a.monthlyCompleted, {1});

      expect(await a.giveFeedback(WorkoutFeedback.hard), isFalse);
      expect(a.effort, 0);
    });

    test('a failed load leaves an error to show and retry', () async {
      server.failReads = true;
      final a = synced();
      await a.load();
      expect(a.loadError, contains('Could not connect'));
      server.failReads = false;
      await a.load();
      expect(a.loadError, isNull);
    });

    test('without a saved login nothing loads and changes are undone', () async {
      tokens.savedToken = null;
      final a = synced();
      await a.load();
      expect(a.loadError, 'Please log in again.');
      expect(await a.completeMonthlyDay(1), isFalse);
      expect(a.monthlyCompleted, isEmpty);
    });

    test('ensureLoaded fetches only once per session, again after reset', () async {
      final a = synced();
      await a.ensureLoaded();
      await a.ensureLoaded();
      expect(server.reads, 1);
      a.reset();
      expect(a.workouts, isEmpty);
      await a.ensureLoaded();
      expect(server.reads, 2);
    });

    test('a monthly plan saved on the phone by the older app moves to the account once', () async {
      SharedPreferences.setMockInitialValues({
        'nutrix_monthly_plan_level': 'light',
        'nutrix_monthly_plan_started_at': DateTime.utc(2026, 12, 1).millisecondsSinceEpoch,
        'nutrix_monthly_plan_done': ['1', '2', '3'],
      });
      final a = synced();
      await a.load();

      expect(a.chosenLevel, PlanLevel.light);
      expect(a.monthlyCompleted, {1, 2, 3});
      expect(server.state.monthlyPlan.completedDays, {1, 2, 3});
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList('nutrix_monthly_plan_done'), isNull);
    });

    test('if the account already has a monthly plan, it wins over the phone copy', () async {
      server = FakeExerciseService(
        initial: SavedExerciseProgress(
          monthlyPlan: SavedMonthlyPlan(level: 'heavy', startedAt: DateTime.utc(2026, 12, 5), completedDays: const {1}),
        ),
      );
      SharedPreferences.setMockInitialValues({'nutrix_monthly_plan_level': 'light'});
      final a = synced();
      await a.load();

      expect(a.chosenLevel, PlanLevel.heavy);
      expect(server.writes, 0);
    });
  });
}
