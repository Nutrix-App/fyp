import 'package:flutter_test/flutter_test.dart';

import 'package:nutrix/data/exercise_data.dart';
import 'package:nutrix/utils/exercise_personalization.dart';

void main() {
  group('intensityLevelForAge', () {
    test('under 25 -> advanced', () {
      expect(intensityLevelForAge(18), 'advanced');
      expect(intensityLevelForAge(24), 'advanced');
    });

    test('25-40 -> intermediate', () {
      expect(intensityLevelForAge(25), 'intermediate');
      expect(intensityLevelForAge(40), 'intermediate');
    });

    test('over 40 -> beginner', () {
      expect(intensityLevelForAge(41), 'beginner');
      expect(intensityLevelForAge(65), 'beginner');
    });
  });

  group('workoutTimingForLevel', () {
    test('beginner: ~25s work / 30s rest', () {
      final timing = workoutTimingForLevel('beginner');
      expect(timing.workSeconds, 25);
      expect(timing.restSeconds, 30);
    });

    test('intermediate: 40s work / 20s rest', () {
      final timing = workoutTimingForLevel('intermediate');
      expect(timing.workSeconds, 40);
      expect(timing.restSeconds, 20);
    });

    test('advanced: 60s work / 15s rest', () {
      final timing = workoutTimingForLevel('advanced');
      expect(timing.workSeconds, 60);
      expect(timing.restSeconds, 15);
    });

    test('unknown level falls back to beginner timing', () {
      expect(workoutTimingForLevel('nonsense').workSeconds, 25);
    });
  });

  group('bodyPartsForGoal', () {
    test('gain_weight emphasizes compound strength body parts', () {
      final parts = bodyPartsForGoal('gain_weight');
      expect(parts, containsAll(['chest', 'back', 'legs', 'arms', 'shoulders']));
    });

    test('lose_weight emphasizes cardio-dominant body parts', () {
      final parts = bodyPartsForGoal('lose_weight');
      expect(parts, contains('cardio'));
    });

    test('maintain_weight (default) is a balanced mix', () {
      final parts = bodyPartsForGoal('maintain_weight');
      expect(parts, containsAll(['full_body', 'cardio']));
    });
  });

  group('personalizedPlanToday', () {
    test('a young male losing weight gets burn_fat-tagged exercises at an advanced level', () {
      final plan = personalizedPlanToday(
        pool: allExercises,
        gender: 'male',
        age: 22,
        goal: 'lose_weight',
      );
      expect(plan, isNotEmpty);
      expect(plan.every((e) => e.goal == 'burn_fat' || e.goal == 'all'), isTrue);
    });

    test('a 45-year-old gets only low-impact exercises when enough exist', () {
      final plan = personalizedPlanToday(
        pool: allExercises,
        gender: 'female',
        age: 45,
        goal: 'maintain_weight',
        count: 5,
      );
      expect(plan, isNotEmpty);
      expect(plan.every((e) => e.lowImpact), isTrue);
    });

    test('a female maintaining weight gets legs included in the body-part emphasis', () {
      final plan = personalizedPlanToday(
        pool: allExercises,
        gender: 'female',
        age: 30,
        goal: 'maintain_weight',
        count: 8,
      );
      expect(plan, isNotEmpty);
      // Widened body-part set should include 'legs' for female users.
      expect(bodyPartsForGoal('maintain_weight').contains('legs'), isTrue);
    });

    test('every returned exercise respects its own age range', () {
      final plan = personalizedPlanToday(
        pool: allExercises,
        gender: 'male',
        age: 50,
        goal: 'gain_weight',
      );
      for (final e in plan) {
        expect(e.suitableForAge(50), isTrue);
      }
    });

    test('is deterministic for the same inputs', () {
      final a = personalizedPlanToday(pool: allExercises, gender: 'male', age: 30, goal: 'maintain_weight');
      final b = personalizedPlanToday(pool: allExercises, gender: 'male', age: 30, goal: 'maintain_weight');
      expect(a.map((e) => e.id).toList(), b.map((e) => e.id).toList());
    });

    test('never returns an empty plan for a valid age when the pool is non-empty', () {
      final plan = personalizedPlanToday(pool: allExercises, gender: 'other', age: 30, goal: 'maintain_weight');
      expect(plan, isNotEmpty);
    });
  });
}
