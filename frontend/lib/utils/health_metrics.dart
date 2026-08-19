import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// BMI = weight(kg) / height(m)^2. Standard WHO categories.
double calculateBmi({required double heightCm, required double weightKg}) {
  final heightM = heightCm / 100;
  return weightKg / (heightM * heightM);
}

enum BmiCategory { underweight, healthy, overweight, obese }

BmiCategory bmiCategory(double bmi) {
  if (bmi < 18.5) return BmiCategory.underweight;
  if (bmi < 25) return BmiCategory.healthy;
  if (bmi < 30) return BmiCategory.overweight;
  return BmiCategory.obese;
}

extension BmiCategoryDisplay on BmiCategory {
  String get label => switch (this) {
    BmiCategory.underweight => 'Underweight',
    BmiCategory.healthy => 'Healthy range',
    BmiCategory.overweight => 'Overweight',
    BmiCategory.obese => 'Obese',
  };

  Color get color => switch (this) {
    BmiCategory.underweight => AppColors.info,
    BmiCategory.healthy => AppColors.primary,
    BmiCategory.overweight => AppColors.warning,
    BmiCategory.obese => AppColors.error,
  };
}

/// Daily activity multiplier for BMR -> TDEE (Total Daily Energy
/// Expenditure). User Setup's Stats step collects this directly (Sedentary/
/// Light/Moderate/Active — [veryActive] exists here for completeness but
/// isn't surfaced as a Setup option). [defaultActivityLevel] only matters
/// as a display/preview fallback before the user has picked one.
enum ActivityLevel { sedentary, light, moderate, active, veryActive }

const _activityFactors = {
  ActivityLevel.sedentary: 1.2,
  ActivityLevel.light: 1.375,
  ActivityLevel.moderate: 1.55,
  ActivityLevel.active: 1.725,
  ActivityLevel.veryActive: 1.9,
};

const defaultActivityLevel = ActivityLevel.light;

extension ActivityLevelDisplay on ActivityLevel {
  String get label => switch (this) {
    ActivityLevel.sedentary => 'Sedentary',
    ActivityLevel.light => 'Light',
    ActivityLevel.moderate => 'Moderate',
    ActivityLevel.active => 'Active',
    ActivityLevel.veryActive => 'Very Active',
  };

  /// Matches User.js's `activityLevel` enum values.
  String get storageValue => name;
}

/// Parses a stored `activityLevel` string (User.js enum values) back into
/// the enum — falls back to [defaultActivityLevel] for null/unrecognized
/// values (e.g. a profile from before this field existed).
ActivityLevel activityLevelFromStorage(String? value) {
  return ActivityLevel.values.firstWhere(
    (level) => level.name == value,
    orElse: () => defaultActivityLevel,
  );
}

const minCalorieGoal = 800.0;
const maxCalorieGoal = 6000.0;

/// Mifflin-St Jeor BMR. No standard version of this formula exists for a
/// non-binary/"other" gender input — this uses the average of the male
/// (+5) and female (-161) constants (-78) as a reasonable middle ground.
double calculateBmr({
  required double heightCm,
  required double weightKg,
  required int age,
  required String gender, // 'male' | 'female' | anything else -> averaged
}) {
  final base = 10 * weightKg + 6.25 * heightCm - 5 * age;
  return switch (gender) {
    'male' => base + 5,
    'female' => base - 161,
    _ => base - 78,
  };
}

/// BMR * activity factor, then adjusted by [goal] (matches
/// User.js's `goal` enum) and clamped to a safe [minCalorieGoal,
/// maxCalorieGoal] range. -500/+400 kcal/day are standard, moderate
/// lose/gain adjustments (~1 lb/week loss, a lean ~0.4 lb/week gain).
double calculateCalorieGoal({
  required double heightCm,
  required double weightKg,
  required int age,
  required String gender,
  required String goal, // 'lose_weight' | 'maintain_weight' | 'gain_weight'
  ActivityLevel activityLevel = defaultActivityLevel,
}) {
  final bmr = calculateBmr(heightCm: heightCm, weightKg: weightKg, age: age, gender: gender);
  final tdee = bmr * _activityFactors[activityLevel]!;
  final adjusted = switch (goal) {
    'lose_weight' => tdee - 500,
    'gain_weight' => tdee + 400,
    _ => tdee,
  };
  return adjusted.clamp(minCalorieGoal, maxCalorieGoal);
}
