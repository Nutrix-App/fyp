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
}
