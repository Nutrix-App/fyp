import 'package:flutter_test/flutter_test.dart';

import 'package:nutrix/data/exercise_data.dart';

void main() {
  group('exercise library coverage (task requirement: minimum 60 exercises)', () {
    test('has at least 60 exercises total', () {
      expect(allExercises.length, greaterThanOrEqualTo(60));
    });

    test('every body part is covered', () {
      for (final bodyPart in kBodyParts) {
        expect(
          exercisesForBodyPart(bodyPart),
          isNotEmpty,
          reason: '$bodyPart should have at least one exercise',
        );
      }
    });

    test('every level is covered', () {
      for (final level in kLevels) {
        expect(
          allExercises.where((e) => e.level == level),
          isNotEmpty,
          reason: '$level should have at least one exercise',
        );
      }
    });

    test('every body part has a mix of levels (8-10 per body part per spec)', () {
      for (final bodyPart in kBodyParts) {
        final levelsPresent = exercisesForBodyPart(bodyPart).map((e) => e.level).toSet();
        expect(
          levelsPresent.length,
          greaterThan(1),
          reason: '$bodyPart should mix more than one difficulty level',
        );
        expect(exercisesForBodyPart(bodyPart).length, greaterThanOrEqualTo(8));
      }
    });

    test('every exercise has non-empty instructions, mistakes, and muscles', () {
      for (final e in allExercises) {
        expect(e.instructions, isNotEmpty, reason: '${e.name} needs instructions');
        expect(e.commonMistakes, isNotEmpty, reason: '${e.name} needs common mistakes');
        expect(e.musclesWorked, isNotEmpty, reason: '${e.name} needs muscles worked');
      }
    });

    test('every exercise has a valid bodyPart, level, and goal', () {
      for (final e in allExercises) {
        expect(kBodyParts, contains(e.bodyPart), reason: '${e.name} has an unknown bodyPart');
        expect(kLevels, contains(e.level), reason: '${e.name} has an unknown level');
        expect(kGoals, contains(e.goal), reason: '${e.name} has an unknown goal');
      }
    });

    test('exercise ids are unique (derived from name)', () {
      final ids = allExercises.map((e) => e.id).toSet();
      expect(ids.length, allExercises.length, reason: 'two exercises produced the same id');
    });

    test('every high-impact (jump-based) exercise has a lower-impact counterpart in the same body part', () {
      for (final bodyPart in kBodyParts) {
        final exercises = exercisesForBodyPart(bodyPart);
        final hasHighImpact = exercises.any((e) => !e.lowImpact);
        if (hasHighImpact) {
          expect(
            exercises.any((e) => e.lowImpact),
            isTrue,
            reason: '$bodyPart has a high-impact move but no low-impact alternative',
          );
        }
      }
    });
  });

  group('exercisesForGoal', () {
    test('includes exercises tagged with the goal and exercises tagged "all"', () {
      final burnFat = exercisesForGoal('burn_fat');
      expect(burnFat, isNotEmpty);
      expect(burnFat.every((e) => e.goal == 'burn_fat' || e.goal == 'all'), isTrue);
    });
  });

  group('ChallengePackage 30-day plan generation', () {
    test('all 6 packages exist with a non-empty pool', () {
      expect(challengePackages.length, 6);
      for (final package in challengePackages) {
        expect(package.pool, isNotEmpty, reason: '${package.name} has an empty exercise pool');
      }
    });

    test('generates exactly 30 day-entries', () {
      final package = challengePackages.first;
      expect(package.dayPlans.length, 30);
    });

    test('every 7th day is a scheduled rest day', () {
      final package = challengePackages.first;
      for (var day = 7; day <= 30; day += 7) {
        expect(package.dayPlans[day - 1], isEmpty, reason: 'day $day should be a rest day');
      }
    });

    test('non-rest days have the configured number of exercises per day', () {
      final package = challengePackages.first;
      for (var day = 1; day <= 30; day++) {
        if (day % 7 == 0) continue;
        expect(package.dayPlans[day - 1].length, package.exercisesPerDay);
      }
    });
  });
}
