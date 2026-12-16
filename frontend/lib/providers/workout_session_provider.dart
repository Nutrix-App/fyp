import 'package:flutter/foundation.dart';

import '../data/exercise_data.dart';
import '../services/tts_service.dart';
import '../utils/exercise_personalization.dart';

enum WorkoutPhase { idle, ready, working, resting, complete }

/// A pure, testable countdown-timer state machine for an active workout
/// session (one or more exercises, each done for [totalSets] sets). The
/// screen is responsible for calling [tick] once a second via a real
/// `Timer.periodic` — [tick] itself has no dependency on real time, which
/// is what makes the state machine unit-testable (tests call [tick]
/// directly instead of waiting on real timers).
///
/// Voice cues (via the injected [TtsService]) fire from inside the state
/// machine at the exact moments they're triggered, so the cue timing is
/// covered by the same tests as the visual state.
class WorkoutSessionProvider extends ChangeNotifier {
  WorkoutSessionProvider({TtsService? tts}) : _tts = tts ?? RealTtsService();

  final TtsService _tts;

  static const int totalSets = 3;
  static const int _readySeconds = 3;

  List<Exercise> _queue = const [];
  int _exerciseIndex = 0;
  int _setIndex = 0;
  int _workSeconds = 0;
  int _restSeconds = 0;
  int _remainingSeconds = 0;
  bool _paused = false;
  int _elapsedSeconds = 0;
  WorkoutPhase _phase = WorkoutPhase.idle;

  List<Exercise> get queue => _queue;
  WorkoutPhase get phase => _phase;
  int get remainingSeconds => _remainingSeconds;

  /// Seconds the session has actually run (pauses not counted).
  int get elapsedSeconds => _elapsedSeconds;
  bool get isPaused => _paused;
  int get currentSet => _setIndex + 1; // 1-based, for display
  int get totalSetsCount => totalSets;
  int get exerciseIndex => _exerciseIndex;

  Exercise? get currentExercise =>
      _exerciseIndex >= 0 && _exerciseIndex < _queue.length ? _queue[_exerciseIndex] : null;

  /// The interval's own duration — [workSeconds] while working, otherwise
  /// [restSeconds] while resting/[_readySeconds] while getting ready. Used
  /// by the UI to compute the circular timer's progress fraction.
  int get currentIntervalSeconds => switch (_phase) {
    WorkoutPhase.working => _workSeconds,
    WorkoutPhase.resting => _restSeconds,
    WorkoutPhase.ready => _readySeconds,
    _ => 0,
  };

  /// Starts a new session for [exercises], with per-interval timing derived
  /// from [level] (see [workoutTimingForLevel]).
  void start({required List<Exercise> exercises, required String level}) {
    final timing = workoutTimingForLevel(level);
    _queue = exercises;
    _exerciseIndex = 0;
    _setIndex = 0;
    _workSeconds = timing.workSeconds;
    _restSeconds = timing.restSeconds;
    _paused = false;
    _elapsedSeconds = 0;
    _phase = exercises.isEmpty ? WorkoutPhase.complete : WorkoutPhase.ready;
    _remainingSeconds = _readySeconds;
    if (exercises.isNotEmpty) {
      _tts.speak('Get ready!');
    }
    notifyListeners();
  }

  void pause() {
    if (_phase == WorkoutPhase.complete) return;
    _paused = true;
    notifyListeners();
  }

  void resume() {
    if (_phase == WorkoutPhase.complete) return;
    _paused = false;
    notifyListeners();
  }

  /// Jumps straight to the next work interval, skipping the remainder of a
  /// rest period.
  void skipRest() {
    if (_phase != WorkoutPhase.resting) return;
    _remainingSeconds = 0;
    _advance();
    notifyListeners();
  }

  /// Ends the current set early (for rep exercises, once the reps are done).
  void finishSet() {
    if (_phase != WorkoutPhase.working) return;
    _paused = false;
    _remainingSeconds = 0;
    _advance();
    notifyListeners();
  }

  /// Advances the countdown by one second — call every second from a real
  /// `Timer.periodic` while the session is active.
  void tick() {
    if (_paused || _phase == WorkoutPhase.complete || _phase == WorkoutPhase.idle) return;
    if (_remainingSeconds <= 0) return;

    _remainingSeconds--;
    _elapsedSeconds++;

    if (_phase == WorkoutPhase.working) {
      final half = _workSeconds ~/ 2;
      if (half > 0 && _remainingSeconds == half) {
        _tts.speak('Halfway there, keep pushing!');
      }
    }
    if (_remainingSeconds > 0 && _remainingSeconds <= 5) {
      _tts.speak('$_remainingSeconds');
    }

    if (_remainingSeconds == 0) {
      _advance();
    }
    notifyListeners();
  }

  void _advance() {
    switch (_phase) {
      case WorkoutPhase.ready:
        _phase = WorkoutPhase.working;
        _remainingSeconds = _workSeconds;
        _tts.speak('Go!');
      case WorkoutPhase.working:
        final isLastSet = _setIndex >= totalSets - 1;
        final isLastExercise = _exerciseIndex >= _queue.length - 1;
        if (isLastSet && isLastExercise) {
          _phase = WorkoutPhase.complete;
          _remainingSeconds = 0;
          _tts.speak('Great job! Workout complete.');
        } else {
          _phase = WorkoutPhase.resting;
          _remainingSeconds = _restSeconds;
          _tts.speak('Great job! Rest now.');
        }
      case WorkoutPhase.resting:
        if (_setIndex < totalSets - 1) {
          _setIndex++;
        } else {
          _setIndex = 0;
          _exerciseIndex++;
          final next = currentExercise;
          if (next != null) {
            _tts.speak('Next up: ${next.name}');
          }
        }
        _phase = WorkoutPhase.working;
        _remainingSeconds = _workSeconds;
      case WorkoutPhase.idle:
      case WorkoutPhase.complete:
        break;
    }
  }

  void reset() {
    _queue = const [];
    _exerciseIndex = 0;
    _setIndex = 0;
    _paused = false;
    _phase = WorkoutPhase.idle;
    _remainingSeconds = 0;
    _tts.stop();
    notifyListeners();
  }
}
