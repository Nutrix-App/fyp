import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/exercise_motion.dart' show pickedMotionFigure;
import '../models/saved_exercise_progress.dart';
import '../models/user_profile.dart';
import '../services/auth_service.dart' show AuthException;
import '../services/exercise_service.dart';
import '../services/token_storage.dart';
import '../utils/monthly_plan.dart';
import '../utils/pkt_date.dart';

/// Holds the Exercise tab's progress: the 30-day plan (done days, level,
/// swapped exercises, how hard it should be, a half-done day) and the
/// workouts, finished or not.
///
/// With an [ExerciseService] (main.dart), progress is saved to the user's
/// account (`/api/exercise`): [load] fetches it, and every change shows
/// at once and is then sent to the backend — one request at a time, in
/// order. If saving fails the change is undone and the method returns
/// `false`, so the screen can say so. Without a service (most widget tests),
/// progress lives in memory only and every change returns `true`.
///
/// [reset] is called on sign-out/account-deletion so one user's progress
/// never shows for the next user on the same phone.
class ExerciseProvider extends ChangeNotifier {
  ExerciseProvider({ExerciseService? service, TokenStorage? tokenStorage})
    : _service = service,
      _tokenStorage = tokenStorage ?? (service == null ? null : SecureTokenStorage());

  final ExerciseService? _service;
  final TokenStorage? _tokenStorage;

  // --- Loading -----------------------------------------------------------
  bool _loaded = false;
  bool _isLoading = false;
  String? _loadError;
  bool get isLoading => _isLoading;
  String? get loadError => _loadError;

  /// The saved progress is known (not just the empty starting state).
  bool get isReady => _service == null || _loaded;

  // Bumped by every change, so a load that started before a change can
  // tell its answer may be stale and fetch again.
  int _revision = 0;

  // The last write sent; the next one waits for it.
  Future<void> _writes = Future<void>.value();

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
      _applyPlan(saved.monthlyPlan);
      _workouts
        ..clear()
        ..addAll(saved.workouts);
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

  /// Sends one change after the ones before it. [undo] reverts the local
  /// change if saving fails.
  Future<bool> _save(
    Future<SavedExerciseProgress> Function(ExerciseService service, String token) send,
    VoidCallback undo,
  ) {
    _revision += 1;
    notifyListeners();
    final service = _service;
    if (service == null) return Future.value(true);
    final result = _writes.then((_) async {
      try {
        await send(service, await _token());
        return true;
      } catch (_) {
        undo();
        notifyListeners();
        return false;
      }
    });
    _writes = result;
    return result;
  }

  // --- 30-day plan -------------------------------------------------------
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

  int _effort = 0;
  int get effort => _effort;

  final Map<String, String> _swaps = {};
  Map<String, String> get swaps => Map.unmodifiable(_swaps);

  int? _partialDay;
  final Map<String, int> _partialSets = {};

  /// Sets already done per exercise on plan [day], if it was left half way.
  Map<String, int> setsDoneOn(int day) => _partialDay == day ? Map.unmodifiable(_partialSets) : const {};

  /// Level actually used: user's choice, else the suggestion.
  PlanLevel effectiveLevel(PlanLevel suggested) => _chosenLevel ?? suggested;

  /// The user's plan, with their level, effort and swaps applied. Every
  /// screen reads it from here so they always agree.
  MonthlyPlanView planFor(UserProfile profile) =>
      monthlyPlanFor(profile, _chosenLevel, effort: _effort, swaps: _swaps);

  SavedMonthlyPlan get _monthlySnapshot => SavedMonthlyPlan(
    level: _chosenLevel?.name,
    startedAt: _monthlyStartedAt,
    completedDays: {..._monthlyCompleted},
    effort: _effort,
    swaps: {..._swaps},
    partialDay: _partialDay,
    partialSets: {..._partialSets},
  );

  void _applyPlan(SavedMonthlyPlan plan) {
    _chosenLevel = PlanLevel.values.where((l) => l.name == plan.level).firstOrNull;
    _monthlyStartedAt = plan.startedAt;
    _effort = plan.effort.clamp(minEffort, maxEffort);
    _monthlyCompleted
      ..clear()
      ..addAll(plan.completedDays);
    _swaps
      ..clear()
      ..addAll(plan.swaps);
    _partialDay = plan.partialDay;
    _partialSets
      ..clear()
      ..addAll(plan.partialSets);
  }

  Future<bool> _changeMonthly(void Function() change) {
    final before = _monthlySnapshot;
    change();
    final after = _monthlySnapshot;
    return _save((service, token) => service.saveMonthlyPlan(token: token, plan: after), () => _applyPlan(before));
  }

  void _clearProgress() {
    _monthlyStartedAt = null;
    _monthlyCompleted.clear();
    _swaps.clear();
    _effort = 0;
    _clearPartial();
  }

  void _clearPartial() {
    _partialDay = null;
    _partialSets.clear();
  }

  /// Changing the level restarts progress (different plan = different days).
  Future<bool> chooseMonthlyLevel(PlanLevel? level) {
    if (level == _chosenLevel) return Future.value(true);
    return _changeMonthly(() {
      _chosenLevel = level;
      _clearProgress();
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
    if (_partialDay == day) _clearPartial();
  });

  /// Remembers where plan [day] was left, so it can be continued.
  Future<bool> savePartialDay(int day, Map<String, int> sets) => _changeMonthly(() {
    _monthlyStartedAt ??= DateTime.now();
    _partialDay = day;
    _partialSets
      ..clear()
      ..addAll(sets);
  });

  /// "Start over": forget the sets done on the half-done day.
  Future<bool> startDayOver() => _partialDay == null ? Future.value(true) : _changeMonthly(_clearPartial);

  Future<bool> restartMonthlyPlan() => _changeMonthly(_clearProgress);

  /// Uses exercise [toId] instead of the plan's [originalId] on [day].
  Future<bool> swapExercise({required int day, required String originalId, required String toId}) =>
      _changeMonthly(() {
        final key = SavedMonthlyPlan.swapKey(day, originalId);
        if (toId == originalId) {
          _swaps.remove(key);
        } else {
          _swaps[key] = toId;
        }
      });

  /// "Too easy" / "Too hard": the coming days get more / fewer exercises.
  Future<bool> giveFeedback(WorkoutFeedback feedback) {
    final next = (_effort + feedback.effortChange).clamp(minEffort, maxEffort);
    if (next == _effort) return Future.value(true);
    return _changeMonthly(() => _effort = next);
  }

  // --- Workouts ----------------------------------------------------------
  final List<SavedWorkout> _workouts = [];

  List<SavedWorkout> get workouts => List.unmodifiable(_workouts);

  /// Adds a workout, or replaces the one with the same id (it grows as sets
  /// are done).
  Future<bool> saveWorkout(SavedWorkout workout) {
    final index = _workouts.indexWhere((w) => w.workoutId == workout.workoutId);
    final before = index < 0 ? null : _workouts[index];
    if (before == null) {
      _workouts.add(workout);
    } else {
      _workouts[index] = workout;
    }
    return _save((service, token) => service.addWorkout(token: token, workout: workout), () {
      final at = _workouts.indexOf(workout);
      if (at < 0) return;
      if (before == null) {
        _workouts.removeAt(at);
      } else {
        _workouts[at] = before;
      }
    });
  }

  /// A whole plan workout was finished on [now]'s Pakistani date.
  bool planWorkoutDoneToday({DateTime? now}) {
    final today = pktDayKey(now ?? DateTime.now());
    return _workouts.any((w) => w.planDay != null && w.complete && pktDayKey(w.completedAt) == today);
  }

  /// Days with a workout in a row, newest backwards. Up to 2 days off between
  /// two of them don't break it (the plan has rest days).
  int streak({DateTime? now}) {
    final days = _workouts.map((w) => pktDayKey(w.completedAt)).toSet().toList()..sort((a, b) => b.compareTo(a));
    var previous = pktDayKey(now ?? DateTime.now());
    var count = 0;
    for (final day in days) {
      if (previous.difference(day).inDays > 3) break;
      count++;
      previous = day;
    }
    return count;
  }

  int get totalExercises => _workouts.fold(0, (sum, w) => sum + w.exerciseCount);
  int get totalMinutes => _workouts.fold(0, (sum, w) => sum + w.minutes);
  int get totalKcal => _workouts.fold(0, (sum, w) => sum + w.kcal);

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

  void reset() {
    _clearProgress();
    _chosenLevel = null;
    _workouts.clear();
    _loaded = false;
    _loadError = null;
    _revision += 1;
    pickedMotionFigure.value = null; // the next user starts from their own profile
    notifyListeners();
    _clearLegacyMonthly(); // sign-out / account deletion must not leak to the next user
  }
}
