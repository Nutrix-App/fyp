import 'package:flutter/foundation.dart';

import '../models/user_dashboard_data.dart';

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

  /// Called after User Setup completes (auto-calculated) or whenever the
  /// user changes their calorie-goal preference in Profile -> Edit Stats
  /// (auto or custom).
  void setCalorieGoal(int kcal) {
    _data = _data.copyWith(calorieGoal: kcal);
    notifyListeners();
  }
}
