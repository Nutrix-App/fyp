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
            targetWeightKg: 70,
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
    // BMR (male, 70kg, 175cm, 25yo) = 1673.75; TDEE x1.375 (light, default)
    // = 2301.40625. Used as the baseline "maintain" TDEE throughout.
    const tdee = 2301.40625;

    test('maintain_weight applies no adjustment, regardless of the weight gap', () {
      final close = calculateCalorieGoal(
        heightCm: 175,
        weightKg: 70,
        targetWeightKg: 71,
        age: 25,
        gender: 'male',
        goal: 'maintain_weight',
      );
      final far = calculateCalorieGoal(
        heightCm: 175,
        weightKg: 70,
        targetWeightKg: 90,
        age: 25,
        gender: 'male',
        goal: 'maintain_weight',
      );
      expect(close, closeTo(tdee, 0.01));
      expect(far, closeTo(tdee, 0.01));
    });

    test('lose_weight: minimal gap (<2kg) uses the gentlest deficit (200 kcal)', () {
      final result = calculateCalorieGoal(
        heightCm: 175,
        weightKg: 70,
        targetWeightKg: 69, // gap = 1kg
        age: 25,
        gender: 'male',
        goal: 'lose_weight',
      );
      expect(result, closeTo(tdee - 200, 0.01));
    });

    test('lose_weight: small gap (2-5kg) uses a light deficit (350 kcal)', () {
      final result = calculateCalorieGoal(
        heightCm: 175,
        weightKg: 70,
        targetWeightKg: 66, // gap = 4kg
        age: 25,
        gender: 'male',
        goal: 'lose_weight',
      );
      expect(result, closeTo(tdee - 350, 0.01));
    });

    test('lose_weight: moderate gap (5-10kg) uses a standard deficit (500 kcal)', () {
      final result = calculateCalorieGoal(
        heightCm: 175,
        weightKg: 70,
        targetWeightKg: 63, // gap = 7kg
        age: 25,
        gender: 'male',
        goal: 'lose_weight',
      );
      expect(result, closeTo(tdee - 500, 0.01));
    });

    test('lose_weight: large gap (10kg+) uses the max safe deficit (750 kcal)', () {
      final result = calculateCalorieGoal(
        heightCm: 175,
        weightKg: 70,
        targetWeightKg: 55, // gap = 15kg
        age: 25,
        gender: 'male',
        goal: 'lose_weight',
      );
      expect(result, closeTo(tdee - 750, 0.01));
    });

    test('gain_weight mirrors the same gap-based tiers as a surplus', () {
      final result = calculateCalorieGoal(
        heightCm: 175,
        weightKg: 70,
        targetWeightKg: 85, // gap = 15kg
        age: 25,
        gender: 'male',
        goal: 'gain_weight',
      );
      expect(result, closeTo(tdee + 750, 0.01));
    });

    test('the deficit/surplus never exceeds the safe 750 kcal/day cap, even for huge gaps', () {
      final result = calculateCalorieGoal(
        heightCm: 175,
        weightKg: 70,
        targetWeightKg: 40, // gap = 30kg
        age: 25,
        gender: 'male',
        goal: 'lose_weight',
      );
      expect(result, closeTo(tdee - maxDailyAdjustmentKcal, 0.01));
    });

    test('clamps extreme inputs to the safe 800-6000 kcal range', () {
      final low = calculateCalorieGoal(
        heightCm: 50,
        weightKg: 20,
        targetWeightKg: 20,
        age: 120,
        gender: 'female',
        goal: 'lose_weight',
      );
      expect(low, minCalorieGoal);

      final high = calculateCalorieGoal(
        heightCm: 250,
        weightKg: 300,
        targetWeightKg: 300,
        age: 18,
        gender: 'male',
        goal: 'gain_weight',
      );
      expect(high, maxCalorieGoal);
    });
  });

  group('calculateMacroGoals', () {
    test('2000 kcal -> 250g carbs / 100g protein / 67g fats (50/20/30 split)', () {
      final goals = calculateMacroGoals(2000);
      expect(goals.carbsGoalG, 250);
      expect(goals.proteinGoalG, 100);
      expect(goals.fatsGoalG, 67);
    });

    test('1500 kcal scales proportionally', () {
      final goals = calculateMacroGoals(1500);
      expect(goals.carbsGoalG, 188); // round(1500*0.50/4) = round(187.5)
      expect(goals.proteinGoalG, 75); // round(1500*0.20/4)
      expect(goals.fatsGoalG, 50); // round(1500*0.30/9) = round(50.0)
    });

    test('a different calorieGoal produces different macro targets, not fixed values', () {
      final low = calculateMacroGoals(800);
      final high = calculateMacroGoals(3500);
      expect(low.carbsGoalG, isNot(high.carbsGoalG));
      expect(low.proteinGoalG, isNot(high.proteinGoalG));
      expect(low.fatsGoalG, isNot(high.fatsGoalG));
    });

    test('calories implied by the split roughly reconstruct calorieGoal, allowing for rounding', () {
      for (final calorieGoal in [800, 1200, 1800, 2000, 2500, 3200, 6000]) {
        final goals = calculateMacroGoals(calorieGoal);
        final impliedKcal =
            goals.carbsGoalG * 4 + goals.proteinGoalG * 4 + goals.fatsGoalG * 9;
        expect(impliedKcal, closeTo(calorieGoal, 5));
      }
    });
  });
}
