import 'package:flutter_test/flutter_test.dart';

import 'package:nutrix/utils/exercise_personalization.dart';

void main() {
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
}
