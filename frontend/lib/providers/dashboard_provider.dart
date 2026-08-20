import 'package:flutter/foundation.dart';

import '../models/meal_entry.dart';
import '../models/user_dashboard_data.dart';
import '../utils/health_metrics.dart';

/// Holds the Home Dashboard's data. Seeded with dummy values for now —
/// Phase 4 replaces the source with a real API call and calls [setData]
/// with the response instead.
class DashboardProvider extends ChangeNotifier {
  UserDashboardData _data = UserDashboardData.dummy();

  UserDashboardData get data => _data;

  void setData(UserDashboardData data) {
    _data = data;
    notifyListeners();
  }

  void setUserName(String name) {
    _data = _data.copyWith(userName: name);
    notifyListeners();
  }

  /// Called after GET /api/meals resolves (Home Dashboard load, or a
  /// refresh triggered by returning from Confirm & Log) — [mealCards] is
  /// the already-aggregated per-meal-type list (see
  /// utils/meal_aggregation.dart's aggregateMealCards()). No real
  /// achievement-system exists yet, so the old static "Great job..."
  /// message is cleared rather than left showing a claim real data can't
  /// back up.
  void applyMealsForToday({
    required int caloriesConsumed,
    required int carbsConsumedG,
    required int proteinConsumedG,
    required int fatsConsumedG,
    required List<MealEntry> mealCards,
  }) {
    _data = _data.copyWith(
      caloriesConsumed: caloriesConsumed,
      carbsConsumedG: carbsConsumedG,
      proteinConsumedG: proteinConsumedG,
      fatsConsumedG: fatsConsumedG,
      meals: mealCards,
      clearAchievementMessage: true,
    );
    notifyListeners();
  }

  /// Called after User Setup completes (auto-calculated) or whenever the
  /// user changes their calorie-goal preference in Profile -> Edit Stats
  /// (auto or custom). Macro-gram targets are recomputed alongside it (see
  /// utils/health_metrics.dart's calculateMacroGoals) so they always stay
  /// proportional to whatever the current calorie goal actually is.
  void setCalorieGoal(int kcal) {
    final macroGoals = calculateMacroGoals(kcal);
    _data = _data.copyWith(
      calorieGoal: kcal,
      carbsGoalG: macroGoals.carbsGoalG,
      proteinGoalG: macroGoals.proteinGoalG,
      fatsGoalG: macroGoals.fatsGoalG,
    );
    notifyListeners();
  }

  /// Wipes back to placeholder data — called on account deletion so a
  /// stale (deleted) account's data can't linger in memory if the same
  /// app instance goes on to sign up/log in as someone else.
  void reset() {
    _data = UserDashboardData.dummy();
    notifyListeners();
  }
}
