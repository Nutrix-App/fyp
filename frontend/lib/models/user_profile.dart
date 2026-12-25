import '../utils/units.dart';

class UserProfile {
  const UserProfile({
    required this.name,
    required this.email,
    required this.heightCm,
    required this.weightKg,
    required this.targetWeightKg,
    required this.age,
    this.dateOfBirth,
    required this.gender,
    required this.activityLevel,
    required this.goal,
    required this.useCustomCalorieGoal,
    this.customCalorieGoalKcal,
    this.heightUnit = HeightUnit.cm,
    this.weightUnit = WeightUnit.kg,
    this.darkTheme,
  });

  final String name;
  final String email;
  final double heightCm;
  final double weightKg;
  final double targetWeightKg;

  // Collected during User Setup — needed for BMI/BMR calorie-goal math.
  final int age;

  /// Null for accounts that only typed an age at setup. Drives the
  /// birthday notification and Home's birthday card.
  final DateTime? dateOfBirth;
  final String gender; // 'male' | 'female' | 'other', matches User.js
  final String activityLevel; // 'sedentary' | 'light' | 'moderate' | 'active'
  final String goal; // 'lose_weight' | 'maintain_weight' | 'gain_weight'

  // Manual calorie-goal override (Profile -> Edit Stats). When false, the
  // Home Dashboard's goal is the Mifflin-St Jeor auto-calculated value.
  final bool useCustomCalorieGoal;
  final double? customCalorieGoalKcal;

  /// How height / weight are shown (Setup, changeable in Profile -> Units).
  final HeightUnit heightUnit;
  final WeightUnit weightUnit;

  /// The user's own theme choice; null = follow the phone (light or dark).
  final bool? darkTheme;

  UserProfile copyWith({
    String? name,
    String? email,
    double? heightCm,
    double? weightKg,
    double? targetWeightKg,
    int? age,
    DateTime? dateOfBirth,
    bool clearDateOfBirth = false,
    String? gender,
    String? activityLevel,
    String? goal,
    bool? useCustomCalorieGoal,
    double? customCalorieGoalKcal,
    bool clearCustomCalorieGoal = false,
    HeightUnit? heightUnit,
    WeightUnit? weightUnit,
    bool? darkTheme,
  }) {
    return UserProfile(
      name: name ?? this.name,
      email: email ?? this.email,
      heightCm: heightCm ?? this.heightCm,
      weightKg: weightKg ?? this.weightKg,
      targetWeightKg: targetWeightKg ?? this.targetWeightKg,
      age: age ?? this.age,
      dateOfBirth: clearDateOfBirth ? null : (dateOfBirth ?? this.dateOfBirth),
      gender: gender ?? this.gender,
      activityLevel: activityLevel ?? this.activityLevel,
      goal: goal ?? this.goal,
      useCustomCalorieGoal: useCustomCalorieGoal ?? this.useCustomCalorieGoal,
      customCalorieGoalKcal: clearCustomCalorieGoal
          ? null
          : (customCalorieGoalKcal ?? this.customCalorieGoalKcal),
      heightUnit: heightUnit ?? this.heightUnit,
      weightUnit: weightUnit ?? this.weightUnit,
      darkTheme: darkTheme ?? this.darkTheme,
    );
  }

  /// Static placeholder data. Phase 4 replaces this with the real logged-in
  /// user's profile loaded from the backend.
  factory UserProfile.dummy() {
    return const UserProfile(
      name: 'Scheeza',
      email: 'scheeza.wellness@email.com',
      heightCm: 175,
      weightKg: 72,
      targetWeightKg: 70,
      age: 28,
      gender: 'female',
      activityLevel: 'light',
      goal: 'maintain_weight',
      useCustomCalorieGoal: false,
      customCalorieGoalKcal: null,
    );
  }
}
