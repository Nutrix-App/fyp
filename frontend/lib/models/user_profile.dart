import 'package:flutter/material.dart';

import 'meal_reminder.dart';

class UserProfile {
  const UserProfile({
    required this.name,
    required this.email,
    required this.heightCm,
    required this.weightKg,
    required this.targetWeightKg,
    required this.age,
    required this.gender,
    required this.activityLevel,
    required this.goal,
    required this.useCustomCalorieGoal,
    this.customCalorieGoalKcal,
    required this.darkTheme,
    required this.twoFactorEnabled,
    required this.biometricsEnabled,
    required this.reminders,
  });

  final String name;
  final String email;
  final double heightCm;
  final double weightKg;
  final double targetWeightKg;

  // Collected during User Setup — needed for BMI/BMR calorie-goal math.
  final int age;
  final String gender; // 'male' | 'female' | 'other', matches User.js
  final String activityLevel; // 'sedentary' | 'light' | 'moderate' | 'active'
  final String goal; // 'lose_weight' | 'maintain_weight' | 'gain_weight'

  // Manual calorie-goal override (Profile -> Edit Stats). When false, the
  // Home Dashboard's goal is the Mifflin-St Jeor auto-calculated value.
  final bool useCustomCalorieGoal;
  final double? customCalorieGoalKcal;

  final bool darkTheme;
  final bool twoFactorEnabled;
  final bool biometricsEnabled;
  final List<MealReminder> reminders;

  UserProfile copyWith({
    String? name,
    String? email,
    double? heightCm,
    double? weightKg,
    double? targetWeightKg,
    int? age,
    String? gender,
    String? activityLevel,
    String? goal,
    bool? useCustomCalorieGoal,
    double? customCalorieGoalKcal,
    bool clearCustomCalorieGoal = false,
    bool? darkTheme,
    bool? twoFactorEnabled,
    bool? biometricsEnabled,
    List<MealReminder>? reminders,
  }) {
    return UserProfile(
      name: name ?? this.name,
      email: email ?? this.email,
      heightCm: heightCm ?? this.heightCm,
      weightKg: weightKg ?? this.weightKg,
      targetWeightKg: targetWeightKg ?? this.targetWeightKg,
      age: age ?? this.age,
      gender: gender ?? this.gender,
      activityLevel: activityLevel ?? this.activityLevel,
      goal: goal ?? this.goal,
      useCustomCalorieGoal: useCustomCalorieGoal ?? this.useCustomCalorieGoal,
      customCalorieGoalKcal: clearCustomCalorieGoal
          ? null
          : (customCalorieGoalKcal ?? this.customCalorieGoalKcal),
      darkTheme: darkTheme ?? this.darkTheme,
      twoFactorEnabled: twoFactorEnabled ?? this.twoFactorEnabled,
      biometricsEnabled: biometricsEnabled ?? this.biometricsEnabled,
      reminders: reminders ?? this.reminders,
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
      darkTheme: false,
      twoFactorEnabled: true,
      biometricsEnabled: true,
      reminders: [
        MealReminder(id: 'breakfast', name: 'Breakfast', time: '08:30 AM', icon: Icons.wb_sunny_rounded, enabled: true),
        MealReminder(id: 'lunch', name: 'Lunch', time: '01:00 PM', icon: Icons.lunch_dining_rounded, enabled: true),
        MealReminder(id: 'dinner', name: 'Dinner', time: '07:30 PM', icon: Icons.dinner_dining_rounded, enabled: true),
        MealReminder(id: 'snacks', name: 'Snacks', time: '04:00 PM', icon: Icons.icecream_rounded, enabled: false),
      ],
    );
  }
}
