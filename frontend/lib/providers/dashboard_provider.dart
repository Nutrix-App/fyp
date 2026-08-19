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

  void setUserName(String name) {
    _data = _data.copyWith(userName: name);
    notifyListeners();
  }

  /// Called after User Setup completes (auto-calculated) or whenever the
  /// user changes their calorie-goal preference in Profile -> Edit Stats
  /// (auto or custom).
  void setCalorieGoal(int kcal) {
    _data = _data.copyWith(calorieGoal: kcal);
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
