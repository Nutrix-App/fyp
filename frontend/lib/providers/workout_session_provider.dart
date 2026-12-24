import 'package:flutter/foundation.dart';

import '../data/coach_lines.dart';
import '../data/exercise_data.dart';
import '../services/tts_service.dart';
import '../utils/exercise_personalization.dart';

enum WorkoutPhase { idle, ready, working, resting, complete }

/// The coach's recorded lines (one clip each, see `RecordedWorkoutCoach`).
enum CoachCue { go, rhythm, halfway, lastStretch, five, four, three, two, one, rest }

/// The countdown clip for [secondsLeft] (1-5), else null.
CoachCue? countdownCue(int secondsLeft) => switch (secondsLeft) {
  5 => CoachCue.five,
  4 => CoachCue.four,
  3 => CoachCue.three,
  2 => CoachCue.two,
  1 => CoachCue.one,
  _ => null,
};

/// When the coach speaks inside a set of [workSeconds], by seconds into the
/// set. "Let's go" opens every set, "And rest. Great job." closes it, and the
/// last five seconds are counted down; between them, as the set's length
/// allows without two lines running into each other: "Keep that rhythm
/// going", "Halfway there" (exactly at half), "Last stretch" (8 seconds
/// left), and on long sets "Keep that rhythm going" again.
Map<int, CoachCue> coachCuesForSet(int workSeconds) {
  final w = workSeconds;
  if (w < 12) return const {};
  const goLength = 3; // "All right, let's go. You've got this." is ~3 s.
  const lineLength = 3;
  final half = w - w ~/ 2;
  // A short set has room for nothing between "Let's go" and the countdown.
  if (half + lineLength > w - 5) return const {};
  final cues = <int, CoachCue>{half: CoachCue.halfway};
  final rhythm = (goLength + half) ~/ 2;
  if (rhythm >= 6 && half - rhythm >= lineLength + 1) cues[rhythm] = CoachCue.rhythm;
  final last = w - 8;
  if (last >= half + lineLength + 1) {
    cues[last] = CoachCue.lastStretch;
    final again = (half + lineLength + last) ~/ 2;
    if (last - (half + lineLength) >= 10) cues[again] = CoachCue.rhythm;
  }
  return cues;
}

/// What a session has done so far.
class SessionProgress {
  const SessionProgress({this.sets = const {}, this.newSets = 0, this.newExercises = 0, this.seconds = 0});

  /// Sets done per exercise id, including ones done before this session.
  final Map<String, int> sets;

  /// Sets and whole exercises finished, and seconds run, in this session.
  final int newSets;
  final int newExercises;
  final int seconds;
}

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
  WorkoutSessionProvider({TtsService? tts}) : _tts = tts;

  /// Told each time the recorded coach should say a line (the timer screen
  /// plays the clip). Fired at the exact second, like the spoken cues.
  void Function(CoachCue cue)? onCue;

  void _cue(CoachCue cue) => onCue?.call(cue);

  /// Only tests give one: the real coach is the recorded track.
  final TtsService? _tts;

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
  final Map<String, int> _setsDone = {};
  int _newSets = 0;
  int _newExercises = 0;
  WorkoutPhase _phase = WorkoutPhase.idle;

  List<Exercise> get queue => _queue;
  WorkoutPhase get phase => _phase;
  int get remainingSeconds => _remainingSeconds;

  /// Seconds the session has actually run (pauses not counted).
  int get elapsedSeconds => _elapsedSeconds;

  int get newSets => _newSets;

  SessionProgress get progress => SessionProgress(
    sets: {..._setsDone},
    newSets: _newSets,
    newExercises: _newExercises,
    seconds: _elapsedSeconds,
  );

  /// The first exercise from [start] on that still has sets left.
  int? _unfinishedFrom(int start) {
    for (var i = start; i < _queue.length; i++) {
      if ((_setsDone[_queue[i].id] ?? 0) < totalSets) return i;
    }
    return null;
  }

  /// While resting after an exercise's last set: the one that comes next.
  Exercise? get upNext {
    if (_phase != WorkoutPhase.resting || _setIndex < totalSets - 1) return null;
    final next = _unfinishedFrom(_exerciseIndex + 1);
    return next == null ? null : _queue[next];
  }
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

  /// Starts a session for [exercises], with per-interval timing derived from
  /// [level] (see [workoutTimingForLevel]). [doneSets] (by exercise id) are
  /// sets finished earlier: the session continues after them.
  void start({required List<Exercise> exercises, required String level, Map<String, int> doneSets = const {}}) {
    final timing = workoutTimingForLevel(level);
    _queue = exercises;
    _setsDone
      ..clear()
      ..addAll({
        for (final e in exercises)
          if ((doneSets[e.id] ?? 0) > 0) e.id: doneSets[e.id]!.clamp(0, totalSets),
      });
    _newSets = 0;
    _newExercises = 0;
    final first = _unfinishedFrom(0);
    _exerciseIndex = first ?? 0;
    _setIndex = first == null ? 0 : _setsDone[exercises[first].id] ?? 0;
    _workSeconds = timing.workSeconds;
    _restSeconds = timing.restSeconds;
    _paused = false;
    _elapsedSeconds = 0;
    _phase = first == null ? WorkoutPhase.complete : WorkoutPhase.ready;
    _remainingSeconds = _readySeconds;
    if (first != null) {
      _tts?.speak(CoachLines.start.english);
      if (countdownCue(_remainingSeconds) case final cue?) _cue(cue);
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

  /// Seconds of the current set done so far (0 outside a set).
  int get secondsIntoSet => _phase == WorkoutPhase.working ? _workSeconds - _remainingSeconds : 0;

  /// A set can be ended early ("Done Set") only after half its time, so a
  /// tap two seconds in doesn't count as a whole set.
  int get minSetSeconds => (_workSeconds + 1) ~/ 2;

  /// Seconds left before "Done Set" can be used (0 = it can be used now).
  int get secondsUntilDoneSet =>
      _phase == WorkoutPhase.working ? (minSetSeconds - secondsIntoSet).clamp(0, minSetSeconds) : 0;

  bool get canFinishSet => _phase == WorkoutPhase.working && secondsUntilDoneSet == 0;

  /// Ends the current set early (for rep exercises, once the reps are done).
  /// Does nothing before half the set's time ([canFinishSet]).
  void finishSet() {
    if (!canFinishSet) return;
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
        _tts?.speak(CoachLines.motivation[_newSets % CoachLines.motivation.length].english);
      }
      if (coachCuesForSet(_workSeconds)[_workSeconds - _remainingSeconds] case final cue?) _cue(cue);
    }
    if (_remainingSeconds > 0 && _remainingSeconds <= 5) {
      _tts?.speak(CoachLines.countdown[_remainingSeconds]!.english);
      _cue(countdownCue(_remainingSeconds)!);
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
        _tts?.speak(CoachLines.go.english);
        _cue(CoachCue.go);
      case WorkoutPhase.working:
        final id = currentExercise!.id;
        _setsDone[id] = _setIndex + 1;
        _newSets++;
        final isLastSet = _setIndex >= totalSets - 1;
        if (isLastSet) _newExercises++;
        final isLastExercise = _unfinishedFrom(_exerciseIndex + 1) == null;
        if (isLastSet && isLastExercise) {
          _phase = WorkoutPhase.complete;
          _remainingSeconds = 0;
          _tts?.speak(CoachLines.finish.english);
          _cue(CoachCue.rest); // "And rest. Great job."
        } else {
          _phase = WorkoutPhase.resting;
          _remainingSeconds = _restSeconds;
          _tts?.speak(CoachLines.rest.english);
          _cue(CoachCue.rest);
        }
      case WorkoutPhase.resting:
        if (_setIndex < totalSets - 1) {
          _setIndex++;
        } else {
          final next = _unfinishedFrom(_exerciseIndex + 1);
          if (next != null) {
            _exerciseIndex = next;
            _setIndex = _setsDone[_queue[next].id] ?? 0;
            _tts?.speak('${CoachLines.nextUp.english}: ${_queue[next].name}');
          }
        }
        _phase = WorkoutPhase.working;
        _remainingSeconds = _workSeconds;
        _cue(CoachCue.go);
      case WorkoutPhase.idle:
      case WorkoutPhase.complete:
        break;
    }
  }

  void reset() {
    _queue = const [];
    _setsDone.clear();
    _newSets = 0;
    _newExercises = 0;
    _exerciseIndex = 0;
    _setIndex = 0;
    _paused = false;
    _phase = WorkoutPhase.idle;
    _remainingSeconds = 0;
    _tts?.stop();
    notifyListeners();
  }
}
