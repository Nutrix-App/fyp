import 'package:flutter/material.dart';

import 'meal_reminder.dart';

class UserProfile {
  const UserProfile({
    required this.name,
    required this.email,
    required this.heightCm,
    required this.weightKg,
    required this.targetWeightKg,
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
  final bool darkTheme;
  final bool twoFactorEnabled;
  final bool biometricsEnabled;
  final List<MealReminder> reminders;

  UserProfile copyWith({
    String? email,
    double? heightCm,
    double? weightKg,
    double? targetWeightKg,
    bool? darkTheme,
    bool? twoFactorEnabled,
    bool? biometricsEnabled,
    List<MealReminder>? reminders,
  }) {
    return UserProfile(
      name: name,
      email: email ?? this.email,
      heightCm: heightCm ?? this.heightCm,
      weightKg: weightKg ?? this.weightKg,
      targetWeightKg: targetWeightKg ?? this.targetWeightKg,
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
      darkTheme: false,
      twoFactorEnabled: true,
      biometricsEnabled: true,
      reminders: [
        MealReminder(name: 'Breakfast', time: '08:30 AM', icon: Icons.wb_sunny_rounded, enabled: true),
        MealReminder(name: 'Lunch', time: '01:00 PM', icon: Icons.lunch_dining_rounded, enabled: true),
        MealReminder(name: 'Dinner', time: '07:30 PM', icon: Icons.dinner_dining_rounded, enabled: true),
        MealReminder(name: 'Snacks', time: '04:00 PM', icon: Icons.icecream_rounded, enabled: false),
      ],
    );
  }
}
