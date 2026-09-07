import 'package:flutter/material.dart';

import '../utils/health_metrics.dart';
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

  UserDashboardData copyWith({
    String? userName,
    int? calorieGoal,
    int? caloriesConsumed,
    int? carbsConsumedG,
    int? carbsGoalG,
    int? proteinConsumedG,
    int? proteinGoalG,
    int? fatsConsumedG,
    int? fatsGoalG,
    List<MealEntry>? meals,
    String? achievementMessage,
    bool clearAchievementMessage = false,
  }) {
    return UserDashboardData(
      userName: userName ?? this.userName,
      dateLabel: dateLabel,
      calorieGoal: calorieGoal ?? this.calorieGoal,
      caloriesConsumed: caloriesConsumed ?? this.caloriesConsumed,
      carbsConsumedG: carbsConsumedG ?? this.carbsConsumedG,
      carbsGoalG: carbsGoalG ?? this.carbsGoalG,
      proteinConsumedG: proteinConsumedG ?? this.proteinConsumedG,
      proteinGoalG: proteinGoalG ?? this.proteinGoalG,
      fatsConsumedG: fatsConsumedG ?? this.fatsConsumedG,
      fatsGoalG: fatsGoalG ?? this.fatsGoalG,
      meals: meals ?? this.meals,
      achievementMessage: clearAchievementMessage
          ? null
          : (achievementMessage ?? this.achievementMessage),
    );
  }

  static const _weekdayNames = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];
  static const _monthAbbreviations = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  /// e.g. "Thursday, Jun 11" for whatever today actually is.
  static String _todayLabel() {
    final now = DateTime.now();
    return '${_weekdayNames[now.weekday - 1]}, ${_monthAbbreviations[now.month - 1]} ${now.day}';
  }

  /// Static placeholder data (everything except the date, which is real) —
  /// Phase 4 replaces the rest with real values loaded from the backend and
  /// pushed into DashboardProvider.
  factory UserDashboardData.dummy() {
    const dummyCalorieGoal = 2000;
    final macroGoals = calculateMacroGoals(dummyCalorieGoal);
    return UserDashboardData(
      userName: 'Scheeza',
      dateLabel: _todayLabel(),
      calorieGoal: dummyCalorieGoal,
      caloriesConsumed: 760,
      carbsConsumedG: 145,
      carbsGoalG: macroGoals.carbsGoalG,
      proteinConsumedG: 120,
      proteinGoalG: macroGoals.proteinGoalG,
      fatsConsumedG: 42,
      fatsGoalG: macroGoals.fatsGoalG,
      achievementMessage: 'Great job! You hit your protein goal today.',
      meals: [
        MealEntry(
          name: 'Breakfast',
          mealType: 'breakfast',
          icon: Icons.free_breakfast_rounded,
          recommendedKcal: 400,
          loggedKcal: 350,
        ),
        MealEntry(
          name: 'Lunch',
          mealType: 'lunch',
          icon: Icons.lunch_dining_rounded,
          recommendedKcal: 600,
          loggedKcal: 600,
        ),
        MealEntry(
          name: 'Dinner',
          mealType: 'dinner',
          icon: Icons.dinner_dining_rounded,
          recommendedKcal: 700,
        ),
        MealEntry(
          name: 'Snack',
          mealType: 'snack',
          icon: Icons.icecream_rounded,
          recommendedKcal: 300,
        ),
      ],
    );
  }
}
