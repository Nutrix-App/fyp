import 'package:flutter_test/flutter_test.dart';

import 'package:nutrix/data/exercise_data.dart';
import 'package:nutrix/providers/exercise_provider.dart';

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
}
