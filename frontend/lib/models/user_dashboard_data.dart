import 'package:flutter/material.dart';

import 'meal_entry.dart';

class UserDashboardData {
  const UserDashboardData({
    required this.userName,
    required this.dateLabel,
    required this.calorieGoal,
    required this.caloriesConsumed,
    required this.carbsConsumedG,
    required this.carbsGoalG,
    required this.proteinConsumedG,
    required this.proteinGoalG,
    required this.fatsConsumedG,
    required this.fatsGoalG,
    required this.meals,
    this.achievementMessage,
  });

  final String userName;
  final String dateLabel;

  final int calorieGoal;
  final int caloriesConsumed;
  int get caloriesRemaining => calorieGoal - caloriesConsumed;

  final int carbsConsumedG;
  final int carbsGoalG;
  final int proteinConsumedG;
  final int proteinGoalG;
  final int fatsConsumedG;
  final int fatsGoalG;

  final String? achievementMessage;
  final List<MealEntry> meals;

  /// Static placeholder data. Phase 4 replaces this with real values loaded
  /// from the backend and pushed into DashboardProvider.
  factory UserDashboardData.dummy() {
    return const UserDashboardData(
      userName: 'Scheeza',
      dateLabel: 'Thursday, Jun 11',
      calorieGoal: 2000,
      caloriesConsumed: 760,
      carbsConsumedG: 145,
      carbsGoalG: 250,
      proteinConsumedG: 120,
      proteinGoalG: 120,
      fatsConsumedG: 42,
      fatsGoalG: 70,
      achievementMessage: 'Great job! You hit your protein goal today.',
      meals: [
        MealEntry(
          name: 'Breakfast',
          icon: Icons.free_breakfast_rounded,
          recommendedKcal: 400,
          loggedKcal: 350,
        ),
        MealEntry(
          name: 'Lunch',
          icon: Icons.lunch_dining_rounded,
          recommendedKcal: 600,
          loggedKcal: 600,
        ),
        MealEntry(
          name: 'Dinner',
          icon: Icons.dinner_dining_rounded,
          recommendedKcal: 700,
        ),
        MealEntry(
          name: 'Snack',
          icon: Icons.icecream_rounded,
          recommendedKcal: 300,
        ),
      ],
    );
  }
}
