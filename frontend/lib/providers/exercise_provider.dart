import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/exercise_data.dart';
import '../models/saved_exercise_progress.dart';
import '../services/auth_service.dart' show AuthException;
import '../services/exercise_service.dart';
import '../services/token_storage.dart';
import '../utils/monthly_plan.dart';

/// Progress within a single 30-day [ChallengePackage].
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

/// Holds the Exercise tab's progress: challenge progress, saved custom
/// plans and the 30-day monthly plan.
///
/// With an [ExerciseService] (main.dart), progress is saved to the user's
/// account (`/api/exercise`): [load] fetches it, and every change shows
/// at once and is then sent to the backend — if that fails the change is
/// undone and the method returns `false`, so the screen can say so.
/// Without a service (most widget tests), progress lives in memory only and
/// every change returns `true`.
///
/// [reset] is called on sign-out/account-deletion so one user's progress
/// never shows for the next user on the same phone.
class ExerciseProvider extends ChangeNotifier {
  ExerciseProvider({ExerciseService? service, TokenStorage? tokenStorage})
    : _service = service,
      _tokenStorage = tokenStorage ?? (service == null ? null : SecureTokenStorage());

  final ExerciseService? _service;
  final TokenStorage? _tokenStorage;

  final Map<String, ChallengeProgress> _challengeProgress = {};
  Map<String, ChallengeProgress> get challengeProgress => Map.unmodifiable(_challengeProgress);

  final List<CustomPlan> _customPlans = [];
  List<CustomPlan> get customPlans => List.unmodifiable(_customPlans);

  // --- Loading -----------------------------------------------------------
  bool _loaded = false;
  bool _isLoading = false;
  String? _loadError;
  bool get isLoading => _isLoading;
  String? get loadError => _loadError;

  // Bumped by every change, so a load that started before a change can
  // tell its answer may be stale and fetch again.
  int _revision = 0;

  Future<String> _token() async {
    final token = await _tokenStorage!.readToken();
    if (token == null) throw const AuthException('Please log in again.');
    return token;
  }

  /// Fetches the saved progress. The first time, a monthly plan that an
  /// older app version saved on this phone is moved to the account.
  Future<void> load() async {
    final service = _service;
    if (service == null) return;
    _isLoading = true;
    _loadError = null;
    notifyListeners();
    try {
      final token = await _token();
      SavedExerciseProgress saved;
      var attempts = 0;
      do {
        final revisionAtStart = _revision;
        saved = await service.getProgress(token: token);
        if (saved.monthlyPlan.isEmpty) {
          final legacy = await _readLegacyMonthly();
          if (legacy != null) saved = await service.saveMonthlyPlan(token: token, plan: legacy);
        }
        await _clearLegacyMonthly();
        attempts += 1;
        if (revisionAtStart == _revision) break;
      } while (attempts < 2);
      _apply(saved);
      _loaded = true;
    } on AuthException catch (e) {
      _loadError = e.message;
    } catch (_) {
      _loadError = 'Could not load your exercise progress. Please try again.';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Fetch only if nothing has been loaded yet this session.
  Future<void> ensureLoaded() {
    if (_loaded || _isLoading || _service == null) return Future<void>.value();
    return load();
  }

  void _apply(SavedExerciseProgress saved) {
    _challengeProgress
      ..clear()
      ..addEntries(
        saved.challenges.map(
          (c) => MapEntry(c.challengeId, ChallengeProgress(startedAt: c.startedAt, completedDays: c.completedDays)),
        ),
      );
    final byId = {for (final e in allExercises) e.id: e};
    _customPlans
      ..clear()
      ..addAll(
        saved.customPlans.map(
          (p) => CustomPlan(
            id: p.planId,
            title: p.title,
            bodyParts: p.bodyParts,
            level: p.level,
            durationMinutes: p.durationMinutes,
            // An exercise later removed from the library is skipped.
            exercises: p.exerciseIds.map((id) => byId[id]).whereType<Exercise>().toList(),
            createdAt: p.createdAt,
          ),
        ),
      );
    _chosenLevel = PlanLevel.values.where((l) => l.name == saved.monthlyPlan.level).firstOrNull;
    _monthlyStartedAt = saved.monthlyPlan.startedAt;
    _monthlyCompleted
      ..clear()
      ..addAll(saved.monthlyPlan.completedDays);
  }

  /// Sends one change. [undo] reverts the local change if saving fails.
  Future<bool> _save(
    Future<SavedExerciseProgress> Function(ExerciseService service, String token) send,
    VoidCallback undo,
  ) async {
    _revision += 1;
    notifyListeners();
    final service = _service;
    if (service == null) return true;
    try {
      await send(service, await _token());
      return true;
    } catch (_) {
      undo();
      notifyListeners();
      return false;
    }
  }

  // --- Monthly plan (30 days) ------------------------------------------
  // Older app versions kept the monthly plan on the phone under these
  // keys; [load] moves it to the account once, then removes it.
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

  SavedMonthlyPlan get _monthlySnapshot => SavedMonthlyPlan(
    level: _chosenLevel?.name,
    startedAt: _monthlyStartedAt,
    completedDays: {..._monthlyCompleted},
  );

  Future<bool> _changeMonthly(void Function() change) {
    final before = _monthlySnapshot;
    change();
    final after = _monthlySnapshot;
    return _save(
      (service, token) => service.saveMonthlyPlan(token: token, plan: after),
      () {
        _chosenLevel = PlanLevel.values.where((l) => l.name == before.level).firstOrNull;
        _monthlyStartedAt = before.startedAt;
        _monthlyCompleted
          ..clear()
          ..addAll(before.completedDays);
      },
    );
  }

  /// Changing the level restarts progress (different plan = different days).
  Future<bool> chooseMonthlyLevel(PlanLevel? level) {
    if (level == _chosenLevel) return Future.value(true);
    return _changeMonthly(() {
      _chosenLevel = level;
      _monthlyStartedAt = null;
      _monthlyCompleted.clear();
    });
  }

  Future<bool> startMonthlyPlan() {
    if (_monthlyStartedAt != null) return Future.value(true);
    return _changeMonthly(() => _monthlyStartedAt = DateTime.now());
  }

  /// Marks [day] done. Starting a workout from a not-yet-started plan
  /// starts the plan too.
  Future<bool> completeMonthlyDay(int day) => _changeMonthly(() {
    _monthlyStartedAt ??= DateTime.now();
    _monthlyCompleted.add(day);
  });

  Future<bool> restartMonthlyPlan() => _changeMonthly(() {
    _monthlyStartedAt = null;
    _monthlyCompleted.clear();
  });

  Future<SavedMonthlyPlan?> _readLegacyMonthly() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final levelName = prefs.getString(_kLevelKey);
      final started = prefs.getInt(_kStartedKey);
      final done = prefs.getStringList(_kDoneKey) ?? const [];
      final plan = SavedMonthlyPlan(
        level: PlanLevel.values.where((l) => l.name == levelName).firstOrNull?.name,
        startedAt: started == null ? null : DateTime.fromMillisecondsSinceEpoch(started),
        completedDays: done.map(int.tryParse).whereType<int>().where((d) => d >= 1 && d <= planLength).toSet(),
      );
      return plan.isEmpty ? null : plan;
    } catch (_) {
      return null; // shared_preferences unavailable
    }
  }

  Future<void> _clearLegacyMonthly() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_kLevelKey);
      await prefs.remove(_kStartedKey);
      await prefs.remove(_kDoneKey);
    } catch (_) {
      // shared_preferences unavailable — nothing to clear.
    }
  }

  // --- Challenges ---------------------------------------------------------

  bool isStarted(String challengeId) => _challengeProgress.containsKey(challengeId);

  int currentDayFor(String challengeId, int totalDays) =>
      _challengeProgress[challengeId]?.currentDay(totalDays) ?? 1;

  bool isDayCompleted(String challengeId, int day) =>
      _challengeProgress[challengeId]?.completedDays.contains(day) ?? false;

  Future<bool> startChallenge(String challengeId) {
    if (_challengeProgress.containsKey(challengeId)) return Future.value(true);
    _challengeProgress[challengeId] = ChallengeProgress(startedAt: DateTime.now());
    return _save(
      (service, token) => service.startChallenge(token: token, challengeId: challengeId),
      () => _challengeProgress.remove(challengeId),
    );
  }

  Future<bool> completeDay(String challengeId, int day) {
    final existing = _challengeProgress[challengeId];
    if (existing != null && existing.completedDays.contains(day)) return Future.value(true);
    _challengeProgress[challengeId] = (existing ?? ChallengeProgress(startedAt: DateTime.now())).copyWith(
      completedDays: {...?existing?.completedDays, day},
    );
    return _save(
      (service, token) => service.completeChallengeDay(token: token, challengeId: challengeId, day: day),
      () {
        if (existing == null) {
          _challengeProgress.remove(challengeId);
        } else {
          _challengeProgress[challengeId] = existing;
        }
      },
    );
  }

  // --- Custom plans ---------------------------------------------------------

  Future<bool> saveCustomPlan(CustomPlan plan) {
    _customPlans.add(plan);
    return _save(
      (service, token) => service.saveCustomPlan(
        token: token,
        plan: SavedCustomPlan(
          planId: plan.id,
          title: plan.title,
          bodyParts: plan.bodyParts,
          level: plan.level,
          durationMinutes: plan.durationMinutes,
          exerciseIds: plan.exercises.map((e) => e.id).toList(),
          createdAt: plan.createdAt,
        ),
      ),
      () => _customPlans.remove(plan),
    );
  }

  Future<bool> deleteCustomPlan(String id) {
    final index = _customPlans.indexWhere((p) => p.id == id);
    if (index < 0) return Future.value(true);
    final removed = _customPlans.removeAt(index);
    return _save(
      (service, token) => service.deleteCustomPlan(token: token, planId: id),
      () => _customPlans.insert(index.clamp(0, _customPlans.length), removed),
    );
  }

  void reset() {
    _challengeProgress.clear();
    _customPlans.clear();
    _chosenLevel = null;
    _monthlyStartedAt = null;
    _monthlyCompleted.clear();
    _loaded = false;
    _loadError = null;
    _revision += 1;
    notifyListeners();
    _clearLegacyMonthly(); // sign-out / account deletion must not leak to the next user
  }
}
