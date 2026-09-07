import 'package:flutter/foundation.dart';

import '../models/insight.dart';
import '../services/auth_service.dart' show AuthException;
import '../services/insights_service.dart';
import '../services/token_storage.dart';

enum InsightsStatus { initial, loading, ready, error }

/// Owns the "nutrition insights" state — the rule-based suggestion cards
/// from `GET /api/insights`, shown both on the Insights tab and (top few)
/// in a Home-dashboard section.
///
/// Unlike [DashboardProvider]/[HistoryProvider] (populated by their
/// screens), this one does its own fetch — [InsightsService] and
/// [TokenStorage] are injectable so widget tests can supply fakes.
class InsightsProvider extends ChangeNotifier {
  InsightsProvider({InsightsService? service, TokenStorage? tokenStorage})
      : _service = service ?? InsightsService(),
        _tokenStorage = tokenStorage ?? SecureTokenStorage();

  final InsightsService _service;
  final TokenStorage _tokenStorage;

  InsightsStatus _status = InsightsStatus.initial;
  InsightsResult? _result;
  String? _errorMessage;

  InsightsStatus get status => _status;
  InsightsResult? get result => _result;
  List<Insight> get insights => _result?.insights ?? const [];
  String? get errorMessage => _errorMessage;
  bool get isLoading => _status == InsightsStatus.loading;
  bool get hasData => _result != null;

  /// The first [count] cards — for the Home-dashboard summary section.
  List<Insight> topInsights([int count = 2]) => insights.take(count).toList();

  /// (Re)fetch. Insights are time- and data-sensitive (they change as the
  /// day's meals get logged), so callers refetch on every visit rather
  /// than caching — [ensureLoaded] is the exception, for the Home
  /// section which piggybacks on the dashboard's own load.
  Future<void> load() async {
    _status = InsightsStatus.loading;
    _errorMessage = null;
    notifyListeners();

    try {
      final token = await _tokenStorage.readToken();
      if (token == null) {
        throw const AuthException('Please log in again.');
      }
      _result = await _service.getInsights(token: token);
      _status = InsightsStatus.ready;
    } on AuthException catch (e) {
      _errorMessage = e.message;
      _status = InsightsStatus.error;
    } finally {
      notifyListeners();
    }
  }

  /// Fetch only if nothing has been loaded yet this session.
  Future<void> ensureLoaded() {
    if (_status == InsightsStatus.initial) return load();
    return Future<void>.value();
  }
}
