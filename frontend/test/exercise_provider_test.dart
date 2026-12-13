import 'package:flutter_test/flutter_test.dart';

import 'package:shared_preferences/shared_preferences.dart';

import 'package:nutrix/data/exercise_data.dart';
import 'package:nutrix/models/saved_exercise_progress.dart';
import 'package:nutrix/providers/exercise_provider.dart';
import 'package:nutrix/utils/monthly_plan.dart';

import 'support/fake_exercise_service.dart';
import 'support/fake_token_storage.dart';

void main() {
  group('challenge progress', () {
    test('a challenge is not started until startChallenge is called', () {
      final provider = ExerciseProvider();
      expect(provider.isStarted('core_crusher'), isFalse);
      expect(provider.currentDayFor('core_crusher', 30), 1);
    });

    test('startChallenge marks it started, current day stays 1 with nothing completed', () {
      final provider = ExerciseProvider();
      provider.startChallenge('core_crusher');
      expect(provider.isStarted('core_crusher'), isTrue);
      expect(provider.currentDayFor('core_crusher', 30), 1);
    });

    test('completeDay advances the current day and marks that day complete', () {
      final provider = ExerciseProvider();
      provider.startChallenge('core_crusher');
      provider.completeDay('core_crusher', 1);

      expect(provider.isDayCompleted('core_crusher', 1), isTrue);
      expect(provider.isDayCompleted('core_crusher', 2), isFalse);
      expect(provider.currentDayFor('core_crusher', 30), 2);
    });

    test('completeDay implicitly starts the challenge if not already started', () {
      final provider = ExerciseProvider();
      provider.completeDay('core_crusher', 1);
      expect(provider.isStarted('core_crusher'), isTrue);
    });

    test('current day never exceeds totalDays', () {
      final provider = ExerciseProvider();
      provider.startChallenge('core_crusher');
      provider.completeDay('core_crusher', 30);
      expect(provider.currentDayFor('core_crusher', 30), 30);
    });

    test('progress is isolated per challenge id', () {
      final provider = ExerciseProvider();
      provider.completeDay('core_crusher', 5);
      expect(provider.isStarted('full_body_blast'), isFalse);
      expect(provider.currentDayFor('full_body_blast', 30), 1);
    });

    test('notifies listeners on start and complete', () {
      final provider = ExerciseProvider();
      var notified = 0;
      provider.addListener(() => notified++);

      provider.startChallenge('core_crusher');
      provider.completeDay('core_crusher', 1);

      expect(notified, 2);
    });
  });

  group('custom plans', () {
    CustomPlan plan(String id) => CustomPlan(
      id: id,
      title: 'Test Plan $id',
      bodyParts: const ['abs'],
      level: 'beginner',
      durationMinutes: 20,
      exercises: allExercises.take(3).toList(),
      createdAt: DateTime(2026, 1, 1),
    );

    test('starts with no saved plans', () {
      expect(ExerciseProvider().customPlans, isEmpty);
    });

    test('saveCustomPlan adds it to the list, retrievable afterwards', () {
      final provider = ExerciseProvider();
      provider.saveCustomPlan(plan('a'));
      expect(provider.customPlans, hasLength(1));
      expect(provider.customPlans.first.id, 'a');
    });

    test('multiple plans can be saved and are all retained', () {
      final provider = ExerciseProvider();
      provider.saveCustomPlan(plan('a'));
      provider.saveCustomPlan(plan('b'));
      expect(provider.customPlans.map((p) => p.id), ['a', 'b']);
    });

    test('deleteCustomPlan removes only the matching plan', () {
      final provider = ExerciseProvider();
      provider.saveCustomPlan(plan('a'));
      provider.saveCustomPlan(plan('b'));
      provider.deleteCustomPlan('a');
      expect(provider.customPlans.map((p) => p.id), ['b']);
    });
  });

  group('reset', () {
    test('clears both challenge progress and custom plans', () {
      final provider = ExerciseProvider();
      provider.startChallenge('core_crusher');
      provider.saveCustomPlan(
        CustomPlan(
          id: 'a',
          title: 'Plan',
          bodyParts: const ['abs'],
          level: 'beginner',
          durationMinutes: 20,
          exercises: allExercises.take(2).toList(),
          createdAt: DateTime(2026, 1, 1),
        ),
      );

      provider.reset();

      expect(provider.isStarted('core_crusher'), isFalse);
      expect(provider.customPlans, isEmpty);
    });
  });

  group('saved to the account (/api/exercise)', () {
    late FakeExerciseService server;
    late FakeTokenStorage tokens;

    ExerciseProvider synced() => ExerciseProvider(service: server, tokenStorage: tokens);

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      server = FakeExerciseService();
      tokens = FakeTokenStorage()..savedToken = 'token-1';
    });

    CustomPlan plan() => CustomPlan(
      id: 'plan1',
      title: '20 min Beginner · Abs',
      bodyParts: const ['abs'],
      level: 'beginner',
      durationMinutes: 20,
      exercises: allExercises.take(3).toList(),
      createdAt: DateTime.utc(2026, 12, 13),
    );

    test('every change is saved, and a new app session loads it back', () async {
      final a = synced();
      expect(await a.startChallenge('core_crusher'), isTrue);
      expect(await a.completeDay('core_crusher', 1), isTrue);
      expect(await a.saveCustomPlan(plan()), isTrue);
      expect(await a.chooseMonthlyLevel(PlanLevel.heavy), isTrue);
      expect(await a.completeMonthlyDay(1), isTrue);
      expect(tokens.savedToken, 'token-1');
      expect(server.tokensSeen.toSet(), {'token-1'});

      final b = synced(); // app restart: empty until load()
      expect(b.isStarted('core_crusher'), isFalse);
      await b.load();
      expect(b.loadError, isNull);
      expect(b.isDayCompleted('core_crusher', 1), isTrue);
      expect(b.customPlans.single.title, '20 min Beginner · Abs');
      // exercises come back from their ids, in order
      expect(b.customPlans.single.exercises, allExercises.take(3).toList());
      expect(b.chosenLevel, PlanLevel.heavy);
      expect(b.monthlyCompleted, {1});
      expect(b.monthlyStarted, isTrue);
    });

    test('deleting a custom plan is saved', () async {
      final a = synced();
      await a.saveCustomPlan(plan());
      expect(await a.deleteCustomPlan('plan1'), isTrue);
      expect(a.customPlans, isEmpty);
      expect(server.state.customPlans, isEmpty);
    });

    test('a failed save is undone and reported', () async {
      final a = synced();
      await a.saveCustomPlan(plan());
      server.failWrites = true;

      expect(await a.startChallenge('core_crusher'), isFalse);
      expect(a.isStarted('core_crusher'), isFalse);

      expect(await a.completeMonthlyDay(1), isFalse);
      expect(a.monthlyStarted, isFalse);
      expect(a.monthlyCompleted, isEmpty);

      expect(await a.deleteCustomPlan('plan1'), isFalse);
      expect(a.customPlans.single.id, 'plan1'); // put back

      expect(await a.saveCustomPlan(plan()), isFalse);
      expect(a.customPlans, hasLength(1));
    });

    test('a failed day completion keeps the earlier days', () async {
      final a = synced();
      await a.completeDay('core_crusher', 1);
      server.failWrites = true;
      expect(await a.completeDay('core_crusher', 2), isFalse);
      expect(a.isDayCompleted('core_crusher', 1), isTrue);
      expect(a.isDayCompleted('core_crusher', 2), isFalse);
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
      expect(server.state.monthlyPlan.level, 'light');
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
      SharedPreferences.setMockInitialValues({
        'nutrix_monthly_plan_level': 'light',
        'nutrix_monthly_plan_done': ['1', '2'],
      });
      final a = synced();
      await a.load();

      expect(a.chosenLevel, PlanLevel.heavy);
      expect(a.monthlyCompleted, {1});
      expect(server.writes, 0);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('nutrix_monthly_plan_level'), isNull);
    });

    test('a custom plan exercise that no longer exists is skipped', () async {
      server = FakeExerciseService(
        initial: SavedExerciseProgress(
          customPlans: [
            SavedCustomPlan(
              planId: 'p',
              title: 'Old',
              bodyParts: const ['abs'],
              level: 'beginner',
              durationMinutes: 10,
              exerciseIds: [allExercises.first.id, 'removed_exercise'],
              createdAt: DateTime.utc(2026, 12, 1),
            ),
          ],
        ),
      );
      final a = synced();
      await a.load();
      expect(a.customPlans.single.exercises, [allExercises.first]);
    });
  });
}
