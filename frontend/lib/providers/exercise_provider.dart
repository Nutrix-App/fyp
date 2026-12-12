import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/exercise_data.dart';
import '../utils/monthly_plan.dart';

/// Progress within a single 30-day [ChallengePackage] — local/in-memory
/// only (no backend), same pattern as every other Provider's dummy/local
/// state in this app (Reminders, Insights history, etc.).
class ChallengeProgress {
  const ChallengeProgress({required this.startedAt, this.completedDays = const {}});

  final DateTime startedAt;
  final Set<int> completedDays; // 1-based day numbers marked complete

  /// The next day the user should do — one past the highest completed day,
  /// clamped to the challenge's day range.
  int currentDay(int totalDays) {
    if (completedDays.isEmpty) return 1;
    final next = completedDays.reduce((a, b) => a > b ? a : b) + 1;
    return next > totalDays ? totalDays : next;
  }

  ChallengeProgress copyWith({Set<int>? completedDays}) =>
      ChallengeProgress(startedAt: startedAt, completedDays: completedDays ?? this.completedDays);
}

/// A user-built plan from the "Build Your Own Plan" custom-plan builder.
class CustomPlan {
  CustomPlan({
    required this.id,
    required this.title,
    required this.bodyParts,
    required this.level,
    required this.durationMinutes,
    required this.exercises,
    required this.createdAt,
  });

  final String id;
  final String title;
  final List<String> bodyParts;
  final String level;
  final int durationMinutes;
  final List<Exercise> exercises;
  final DateTime createdAt;
}

/// Holds Exercise-tab state that needs to survive navigating away and back:
/// active challenge progress and saved custom plans. In-memory only (no
/// exercise data comes from a backend, per task spec) — [reset] is called
/// on sign-out/account-deletion so it can't leak into a different signed-in
/// session on the same app instance, same as [ChatProvider].
class ExerciseProvider extends ChangeNotifier {
  final Map<String, ChallengeProgress> _challengeProgress = {};
  Map<String, ChallengeProgress> get challengeProgress => Map.unmodifiable(_challengeProgress);

  final List<CustomPlan> _customPlans = [];
  List<CustomPlan> get customPlans => List.unmodifiable(_customPlans);

  // --- Monthly plan (30 days) ------------------------------------------
  // Unlike challenges/custom plans, this survives an app restart
  // (shared_preferences, same fire-and-forget pattern as the dark-theme
  // setting) because it's a month-long commitment. Cleared by [reset].
  static const _kLevelKey = 'nutrix_monthly_plan_level';
  static const _kStartedKey = 'nutrix_monthly_plan_started_at';
  static const _kDoneKey = 'nutrix_monthly_plan_done';

  // [chosenLevel] null = follow the app's suggestion (auto). Set = user override.
  PlanLevel? _chosenLevel;
  PlanLevel? get chosenLevel => _chosenLevel;

  DateTime? _monthlyStartedAt;
  DateTime? get monthlyStartedAt => _monthlyStartedAt;
  bool get monthlyStarted => _monthlyStartedAt != null;

  final Set<int> _monthlyCompleted = {};
  Set<int> get monthlyCompleted => Set.unmodifiable(_monthlyCompleted);

  /// Level actually used: user's choice, else the suggestion.
  PlanLevel effectiveLevel(PlanLevel suggested) => _chosenLevel ?? suggested;

  /// Changing the level restarts progress (different plan = different days).
  void chooseMonthlyLevel(PlanLevel? level) {
    if (level == _chosenLevel) return;
    _chosenLevel = level;
    _monthlyStartedAt = null;
    _monthlyCompleted.clear();
    _changedMonthly();
  }

  void startMonthlyPlan() {
    if (_monthlyStartedAt != null) return;
    _monthlyStartedAt = DateTime.now();
    _changedMonthly();
  }

  /// Marks [day] done. Starting a workout from a not-yet-started plan
  /// starts the plan too.
  void completeMonthlyDay(int day) {
    _monthlyStartedAt ??= DateTime.now();
    _monthlyCompleted.add(day);
    _changedMonthly();
  }

  void restartMonthlyPlan() {
    _monthlyStartedAt = null;
    _monthlyCompleted.clear();
    _changedMonthly();
  }

  void _changedMonthly() {
    notifyListeners();
    _saveMonthly();
  }

  Future<void> _saveMonthly() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_chosenLevel == null) {
        await prefs.remove(_kLevelKey);
      } else {
        await prefs.setString(_kLevelKey, _chosenLevel!.name);
      }
      if (_monthlyStartedAt == null) {
        await prefs.remove(_kStartedKey);
      } else {
        await prefs.setInt(_kStartedKey, _monthlyStartedAt!.millisecondsSinceEpoch);
      }
      await prefs.setStringList(_kDoneKey, _monthlyCompleted.map((d) => '$d').toList());
    } catch (_) {
      // shared_preferences unavailable (some test environments) — keep in-memory state.
    }
  }

  /// Restores the saved monthly plan — call once at startup (main.dart).
  Future<void> loadPersistedMonthlyPlan() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final levelName = prefs.getString(_kLevelKey);
      final started = prefs.getInt(_kStartedKey);
      final done = prefs.getStringList(_kDoneKey) ?? const [];
      _chosenLevel = PlanLevel.values.where((l) => l.name == levelName).firstOrNull;
      _monthlyStartedAt = started == null ? null : DateTime.fromMillisecondsSinceEpoch(started);
      _monthlyCompleted
        ..clear()
        ..addAll(done.map(int.tryParse).whereType<int>());
      notifyListeners();
    } catch (_) {
      // Nothing saved / unavailable — start fresh.
    }
  }

  bool isStarted(String challengeId) => _challengeProgress.containsKey(challengeId);

  int currentDayFor(String challengeId, int totalDays) =>
      _challengeProgress[challengeId]?.currentDay(totalDays) ?? 1;

  bool isDayCompleted(String challengeId, int day) =>
      _challengeProgress[challengeId]?.completedDays.contains(day) ?? false;

  void startChallenge(String challengeId) {
    _challengeProgress.putIfAbsent(
      challengeId,
      () => ChallengeProgress(startedAt: DateTime.now()),
    );
    notifyListeners();
  }

  void completeDay(String challengeId, int day) {
    final existing = _challengeProgress[challengeId] ?? ChallengeProgress(startedAt: DateTime.now());
    _challengeProgress[challengeId] = existing.copyWith(
      completedDays: {...existing.completedDays, day},
    );
    notifyListeners();
  }

  void saveCustomPlan(CustomPlan plan) {
    _customPlans.add(plan);
    notifyListeners();
  }

  void deleteCustomPlan(String id) {
    _customPlans.removeWhere((p) => p.id == id);
    notifyListeners();
  }

  void reset() {
    _challengeProgress.clear();
    _customPlans.clear();
    _chosenLevel = null;
    _monthlyStartedAt = null;
    _monthlyCompleted.clear();
    notifyListeners();
    _saveMonthly(); // sign-out / account deletion must not leak to the next user
  }
}
