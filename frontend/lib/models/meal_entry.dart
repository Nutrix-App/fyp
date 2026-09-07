import 'package:flutter/material.dart';

class MealEntry {
  const MealEntry({
    required this.name,
    required this.mealType,
    required this.icon,
    required this.recommendedKcal,
    this.loggedKcal,
  });

  final String name;

  /// Lowercase meal-type key ('breakfast' | 'lunch' | 'dinner' | 'snack'),
  /// matching backend/models/MealLog.js's `mealType` enum. Carried so the
  /// card's "+" quick-add can pre-select the right Meal Type on Confirm &
  /// Log.
  final String mealType;
  final IconData icon;
  final int recommendedKcal;
  final int? loggedKcal;

  bool get isLogged => loggedKcal != null;
}
