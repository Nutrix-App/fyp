import 'package:flutter/foundation.dart';

import '../models/history_data.dart';

/// Holds the History screen's data, loaded via GET /api/meals/history —
/// HistoryScreen fetches it and calls [setData]; this stays a passive
/// data-holder (same pattern as DashboardProvider), with loading/error
/// state kept in HistoryScreen itself.
class HistoryProvider extends ChangeNotifier {
  HistoryData _data = HistoryData.empty();

  HistoryData get data => _data;

  void setData(HistoryData data) {
    _data = data;
    notifyListeners();
  }

  /// Wipes back to placeholder data — called on account deletion so a
  /// stale (deleted) account's data can't linger in memory.
  void reset() {
    _data = HistoryData.empty();
    notifyListeners();
  }
}
