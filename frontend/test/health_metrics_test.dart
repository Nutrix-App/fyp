import 'package:flutter_test/flutter_test.dart';

import 'package:nutrix/utils/health_metrics.dart';

void main() {
  group('ActivityLevel', () {
    test('storageValue matches the enum name (User.js enum values)', () {
      expect(ActivityLevel.sedentary.storageValue, 'sedentary');
      expect(ActivityLevel.light.storageValue, 'light');
      expect(ActivityLevel.moderate.storageValue, 'moderate');
      expect(ActivityLevel.active.storageValue, 'active');
    });

    test('label is human-readable', () {
      expect(ActivityLevel.sedentary.label, 'Sedentary');
      expect(ActivityLevel.light.label, 'Light');
      expect(ActivityLevel.moderate.label, 'Moderate');
      expect(ActivityLevel.active.label, 'Active');
    });

    test('higher activity levels produce a higher calorie goal, all else equal', () {
      // sedentary < light < moderate < active < veryActive
      final goals = [
        for (final level in ActivityLevel.values)
          calculateCalorieGoal(
            heightCm: 175,
            weightKg: 70,
            age: 25,
            gender: 'male',
            goal: 'maintain_weight',
            activityLevel: level,
          ),
      ];
      for (var i = 1; i < goals.length; i++) {
        expect(goals[i], greaterThan(goals[i - 1]));
      }
    });
  });

  group('activityLevelFromStorage', () {
    test('parses each valid stored value back to its enum', () {
      expect(activityLevelFromStorage('sedentary'), ActivityLevel.sedentary);
      expect(activityLevelFromStorage('light'), ActivityLevel.light);
      expect(activityLevelFromStorage('moderate'), ActivityLevel.moderate);
      expect(activityLevelFromStorage('active'), ActivityLevel.active);
    });

    test('falls back to the default for null/unrecognized values', () {
      expect(activityLevelFromStorage(null), defaultActivityLevel);
      expect(activityLevelFromStorage('not-a-real-level'), defaultActivityLevel);
    });
  });

  group('calculateBmi', () {
    test('175cm/72kg -> ~23.5 (healthy)', () {
      final bmi = calculateBmi(heightCm: 175, weightKg: 72);
      expect(bmi, closeTo(23.51, 0.01));
    });

    test('160cm/45kg -> ~17.6 (underweight)', () {
      final bmi = calculateBmi(heightCm: 160, weightKg: 45);
      expect(bmi, closeTo(17.58, 0.01));
    });
  });

  group('bmiCategory', () {
    test('boundaries match WHO categories', () {
      expect(bmiCategory(18.4), BmiCategory.underweight);
      expect(bmiCategory(18.5), BmiCategory.healthy);
      expect(bmiCategory(24.9), BmiCategory.healthy);
      expect(bmiCategory(25.0), BmiCategory.overweight);
      expect(bmiCategory(29.9), BmiCategory.overweight);
      expect(bmiCategory(30.0), BmiCategory.obese);
    });

    test('labels are human-readable', () {
      expect(BmiCategory.underweight.label, 'Underweight');
      expect(BmiCategory.healthy.label, 'Healthy range');
      expect(BmiCategory.overweight.label, 'Overweight');
      expect(BmiCategory.obese.label, 'Obese');
    });
  });

  group('calculateBmr (Mifflin-St Jeor)', () {
    test('male: 70kg, 175cm, 25yo -> 1673.75', () {
      final bmr = calculateBmr(heightCm: 175, weightKg: 70, age: 25, gender: 'male');
      expect(bmr, closeTo(1673.75, 0.01));
    });

    test('female: 60kg, 165cm, 30yo -> 1320.25', () {
      final bmr = calculateBmr(heightCm: 165, weightKg: 60, age: 30, gender: 'female');
      expect(bmr, closeTo(1320.25, 0.01));
    });

    test('other gender averages the male/female constants', () {
      final male = calculateBmr(heightCm: 170, weightKg: 65, age: 28, gender: 'male');
      final female = calculateBmr(heightCm: 170, weightKg: 65, age: 28, gender: 'female');
      final other = calculateBmr(heightCm: 170, weightKg: 65, age: 28, gender: 'other');
      expect(other, closeTo((male + female) / 2, 0.01));
    });
  });

  group('calculateCalorieGoal', () {
    test('maintain_weight applies no adjustment beyond TDEE', () {
      final goal = calculateCalorieGoal(
        heightCm: 175,
        weightKg: 70,
        age: 25,
        gender: 'male',
        goal: 'maintain_weight',
      );
      // BMR 1673.75 * 1.375 (light, default) = 2301.40625
      expect(goal, closeTo(2301.40625, 0.01));
    });

    test('lose_weight subtracts 500 kcal from TDEE', () {
      final maintain = calculateCalorieGoal(
        heightCm: 175,
        weightKg: 70,
        age: 25,
        gender: 'male',
        goal: 'maintain_weight',
      );
      final lose = calculateCalorieGoal(
        heightCm: 175,
        weightKg: 70,
        age: 25,
        gender: 'male',
        goal: 'lose_weight',
      );
      expect(lose, closeTo(maintain - 500, 0.01));
    });

    test('gain_weight adds 400 kcal to TDEE', () {
      final maintain = calculateCalorieGoal(
        heightCm: 175,
        weightKg: 70,
        age: 25,
        gender: 'male',
        goal: 'maintain_weight',
      );
      final gain = calculateCalorieGoal(
        heightCm: 175,
        weightKg: 70,
        age: 25,
        gender: 'male',
        goal: 'gain_weight',
      );
      expect(gain, closeTo(maintain + 400, 0.01));
    });

    test('clamps extreme inputs to the safe 800-6000 kcal range', () {
      final low = calculateCalorieGoal(
        heightCm: 50,
        weightKg: 20,
        age: 120,
        gender: 'female',
        goal: 'lose_weight',
      );
      expect(low, minCalorieGoal);

      final high = calculateCalorieGoal(
        heightCm: 250,
        weightKg: 300,
        age: 18,
        gender: 'male',
        goal: 'gain_weight',
      );
      expect(high, maxCalorieGoal);
    });
  });
}
