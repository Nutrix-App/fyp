import 'package:flutter/foundation.dart';

import '../models/history_data.dart';

/// Holds the History screen's data. Seeded with dummy values for now —
/// Phase 4 replaces the source with a real API call and calls [setData]
/// with the response instead.
class HistoryProvider extends ChangeNotifier {
  HistoryData _data = HistoryData.dummy();

  HistoryData get data => _data;

  void setData(HistoryData data) {
    _data = data;
    notifyListeners();
  }
}
