import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/exercise_data.dart';
import '../data/exercise_motion.dart';
import '../providers/workout_session_provider.dart';
import '../services/keep_screen_on.dart';
import '../services/workout_audio.dart';
import '../theme/app_colors.dart';
import '../utils/monthly_plan.dart';
import '../widgets/workout_actions.dart';
import '../widgets/brand_motion.dart' show kSaffron;
import '../widgets/exercise_animation.dart';

/// Section 4, part 2 — the active-workout timer screen: circular countdown,
/// current set/exercise, rotating motivational text, and rest/pause
/// controls. Voice cues are driven entirely by [WorkoutSessionProvider]
/// (via its injected [TtsService]) as the countdown ticks.
///
/// Owns its own [WorkoutSessionProvider] instance (scoped to this screen,
/// not the app-wide provider tree) so every workout session starts from a
/// clean state — [sessionProvider] is injectable for tests.
class WorkoutTimerScreen extends StatefulWidget {
  const WorkoutTimerScreen({
    super.key,
    required this.queue,
    required this.level,
    this.sessionProvider,
    this.run,
    this.music,
  });

  final List<Exercise> queue;
  final String level;
  final WorkoutSessionProvider? sessionProvider;

  /// Saves what gets done; without it the timer only times.
  final WorkoutRun? run;

  /// The music and the coach's voice (tests pass a fake).
  final WorkoutMusic? music;

  @override
  State<WorkoutTimerScreen> createState() => _WorkoutTimerScreenState();
}

class _WorkoutTimerScreenState extends State<WorkoutTimerScreen> {
  late final WorkoutSessionProvider _session = widget.sessionProvider ?? WorkoutSessionProvider();
  Timer? _timer;
  bool _completionReported = false;
  int _reportedSets = 0;

  /// Music plus the coach for the picked figure (male figure -> male coach).
  late final WorkoutMusic _music =
      widget.music ?? RecordedWorkoutCoach(figure: motionFigureOf(context, listen: false));
  bool _musicOn = true;
  bool _musicPaused = false;

  bool _musicFinished = false;

  /// Music follows the workout: paused with it, ended when it ends (the
  /// coach's last "Great job" still plays out).
  void _syncMusic() {
    if (!_musicOn) return;
    if (_session.phase == WorkoutPhase.complete) {
      if (!_musicFinished) {
        _musicFinished = true;
        _music.finish();
      }
      return;
    }
    if (_session.isPaused != _musicPaused) {
      _musicPaused = _session.isPaused;
      _musicPaused ? _music.pause() : _music.resume();
    }
  }

  void _toggleMusic() {
    setState(() => _musicOn = !_musicOn);
    if (_musicOn) {
      _musicPaused = false;
      _music.start();
      if (_session.isPaused) {
        _musicPaused = true;
        _music.pause();
      }
    } else {
      _music.stop();
    }
  }

  /// Saves after every set, and once when everything is done.
  void _onSessionChanged() {
    _syncMusic();
    if (_completionReported) return;
    if (_session.phase == WorkoutPhase.complete) {
      _completionReported = true;
      _timer?.cancel();
      widget.run?.onComplete(_session.progress);
    } else if (_session.newSets != _reportedSets) {
      _reportedSets = _session.newSets;
      widget.run?.onProgress(_session.progress);
    }
  }

  @override
  void initState() {
    super.initState();
    // A workout runs for minutes with no tapping: keep the screen on.
    keepScreenOn(true);
    _session.addListener(_onSessionChanged);
    // The coach speaks on the timer's own seconds: each line is played when
    // the session says so, so it always matches the countdown on screen.
    _session.onCue = (cue) {
      if (_musicOn) _music.cue(cue);
    };
    _session.start(exercises: widget.queue, level: widget.level, doneSets: widget.run?.doneSets ?? const {});
    if (_session.phase != WorkoutPhase.complete) _music.start();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _session.tick());
  }

  @override
  void dispose() {
    keepScreenOn(false);
    _timer?.cancel();
    _session.onCue = null;
    _music.stop();
    _music.dispose();
    _session.removeListener(_onSessionChanged);
    if (widget.sessionProvider == null) _session.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider.value(
      value: _session,
      child: Consumer<WorkoutSessionProvider>(
        builder: (context, session, _) {
          if (session.phase == WorkoutPhase.complete) {
            return _CompleteScreen(onFeedback: widget.run?.onFeedback, onDone: () => Navigator.of(context).pop());
          }
          return PopScope(
            // Closing early: keep the time spent on the sets done.
            onPopInvokedWithResult: (didPop, _) {
              if (didPop && !_completionReported && session.newSets > 0) widget.run?.onProgress(session.progress);
            },
            child: _ActiveTimer(session: session, musicOn: _musicOn, onToggleMusic: _toggleMusic),
          );
        },
      ),
    );
  }
}

/// The timer, approved design C ("Big animation"): the exercise animation
/// fills the top of the screen, and a white panel below holds the name, the
/// set dots, a big countdown, a progress line and the buttons.
class _ActiveTimer extends StatelessWidget {
  const _ActiveTimer({required this.session, required this.musicOn, required this.onToggleMusic});

  final WorkoutSessionProvider session;
  final bool musicOn;
  final VoidCallback onToggleMusic;

  /// The animations are drawn on this pale grey, so the screen behind them
  /// (and around the panel's round corners) uses it too.
  static const Color _stage = Color(0xFFEEF0F4);

  static String _clock(int seconds) => '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final exercise = session.currentExercise;
    final isResting = session.phase == WorkoutPhase.resting;
    final isReady = session.phase == WorkoutPhase.ready;
    final isWorking = session.phase == WorkoutPhase.working;
    final total = session.currentIntervalSeconds;
    final progress = total > 0 ? (1 - (session.remainingSeconds / total)).clamp(0.0, 1.0) : 0.0;
    // While resting, the animation is of what comes next.
    final shown = session.upNext ?? exercise;
    final repsTarget = exercise != null && exercise.duration.contains('reps') ? exercise.duration : null;
    final messageIndex = total > 0 ? ((total - session.remainingSeconds) ~/ 4) % motivationalMessages.length : 0;
    final insets = MediaQuery.paddingOf(context);
    final accent = isResting ? kSaffron : AppColors.accentOf(context);

    final title = isReady ? 'Get Ready' : (isResting ? 'Rest' : (exercise?.name ?? ''));
    final String subtitle;
    if (isReady) {
      subtitle = exercise?.name ?? '';
    } else if (isResting) {
      subtitle = session.upNext != null
          ? 'Up next: ${session.upNext!.name}'
          : 'Next: set ${session.currentSet + 1} of ${session.totalSetsCount}';
    } else {
      subtitle = repsTarget != null ? 'Target: $repsTarget' : 'Keep going until the timer ends';
    }
    // Sets finished so far for this exercise; the one in progress is marked.
    final setsDone = isResting ? session.currentSet : session.currentSet - 1;

    return Scaffold(
      backgroundColor: _stage,
      body: Column(
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (motionSlug(shown?.name ?? '') case final slug?)
                  LayoutBuilder(
                    builder: (context, box) => Center(
                      child: ExerciseAnimation(
                        slug: slug,
                        figure: motionFigureOf(context),
                        // Square animation, as big as the space allows.
                        size: box.biggest.shortestSide.clamp(120.0, 560.0),
                        radius: 0,
                      ),
                    ),
                  ),
                Positioned(
                  left: 16,
                  right: 16,
                  top: insets.top + 12,
                  child: Row(
                    children: [
                      _RoundGlassButton(
                        icon: Icons.close_rounded,
                        tooltip: 'End workout',
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.88),
                              borderRadius: BorderRadius.circular(18),
                            ),
                            child: Text(
                              isReady
                                  ? 'Exercise ${session.exerciseIndex + 1} of ${session.queue.length}'
                                  : 'Exercise ${session.exerciseIndex + 1} of ${session.queue.length} · '
                                        'Set ${session.currentSet} of ${session.totalSetsCount}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Color(0xFF3E4C46),
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      _RoundGlassButton(
                        key: const Key('workout-music'),
                        icon: musicOn ? Icons.music_note_rounded : Icons.music_off_rounded,
                        tooltip: musicOn ? 'Turn coach and music off' : 'Turn coach and music on',
                        iconColor: AppColors.primary,
                        onPressed: onToggleMusic,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Container(
            key: const Key('timer-panel'),
            width: double.infinity,
            padding: EdgeInsets.fromLTRB(20, 24, 20, 20 + insets.bottom),
            decoration: BoxDecoration(
              color: AppColors.cardOf(context),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
              boxShadow: const [BoxShadow(color: Color(0x1A0E3C28), blurRadius: 30, offset: Offset(0, -10))],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: AppColors.textPrimaryOf(context),
                              fontSize: 24,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.3,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            subtitle,
                            style: TextStyle(
                              color: isWorking ? accent : AppColors.textSecondaryOf(context),
                              fontSize: 14,
                              fontWeight: isWorking ? FontWeight.w700 : FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (!isReady) ...[
                      const SizedBox(width: 12),
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Semantics(
                          label: '$setsDone of ${session.totalSetsCount} sets done',
                          child: Row(
                            children: [
                              for (var i = 0; i < session.totalSetsCount; i++)
                                Container(
                                  key: Key('set-dot-$i'),
                                  width: 22,
                                  height: 6,
                                  margin: EdgeInsets.only(left: i == 0 ? 0 : 6),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(3),
                                    color: i < setsDone
                                        ? AppColors.accentOf(context)
                                        : (i == setsDone && isWorking
                                              ? kSaffron
                                              : AppColors.textMutedOf(context).withValues(alpha: 0.3)),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  _clock(session.remainingSeconds),
                  key: const Key('timer-clock'),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppColors.textPrimaryOf(context),
                    fontSize: 72,
                    height: 1,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -2,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 8,
                    backgroundColor: AppColors.textMutedOf(context).withValues(alpha: 0.18),
                    valueColor: AlwaysStoppedAnimation(accent),
                  ),
                ),
                if (isWorking) ...[
                  const SizedBox(height: 10),
                  Text(
                    motivationalMessages[messageIndex],
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.textSecondaryOf(context), fontSize: 14),
                  ),
                ],
                const SizedBox(height: 20),
                Row(
                  children: [
                    Tooltip(
                      message: session.isPaused ? 'Resume' : 'Pause',
                      child: Material(
                        color: accent.withValues(alpha: 0.14),
                        shape: const CircleBorder(),
                        child: InkWell(
                          key: const Key('workout-pause'),
                          customBorder: const CircleBorder(),
                          onTap: session.isPaused ? session.resume : session.pause,
                          child: SizedBox(
                            width: 60,
                            height: 60,
                            child: Icon(
                              session.isPaused ? Icons.play_arrow_rounded : Icons.pause_rounded,
                              color: isResting ? const Color(0xFF8A5A0E) : accent,
                              size: 28,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(child: _mainButton(context, isWorking: isWorking, isResting: isResting)),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _mainButton(BuildContext context, {required bool isWorking, required bool isResting}) {
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(30));
    if (isResting) {
      return ElevatedButton(
        onPressed: session.skipRest,
        style: ElevatedButton.styleFrom(overlayColor: Colors.transparent, 
          minimumSize: const Size.fromHeight(60),
          shape: shape,
          backgroundColor: kSaffron,
          foregroundColor: const Color(0xFF1E1604),
        ),
        child: const Text('Skip Rest'),
      );
    }
    final accent = AppColors.accentOf(context);
    return ElevatedButton(
      key: isWorking ? const Key('done-set') : null,
      // Locked for the first half of the set: a tap two seconds in must not
      // count as a whole set. Nothing to finish while getting ready.
      onPressed: isWorking && session.canFinishSet ? session.finishSet : null,
      style: ElevatedButton.styleFrom(overlayColor: Colors.transparent, 
        minimumSize: const Size.fromHeight(60),
        shape: shape,
        disabledBackgroundColor: accent.withValues(alpha: 0.18),
        disabledForegroundColor: AppColors.textPrimaryOf(context).withValues(alpha: 0.75),
      ),
      child: Text(
        !isWorking
            ? 'Starting soon'
            : (session.canFinishSet ? 'Done Set' : 'Done Set in ${session.secondsUntilDoneSet}s'),
      ),
    );
  }
}

/// A round, slightly see-through white button that sits on the animation.
class _RoundGlassButton extends StatelessWidget {
  const _RoundGlassButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.iconColor = const Color(0xFF16201C),
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.white.withValues(alpha: 0.88),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onPressed,
          child: SizedBox(
            width: 44,
            height: 44,
            child: Icon(icon, color: iconColor, size: 22),
          ),
        ),
      ),
    );
  }
}

class _CompleteScreen extends StatefulWidget {
  const _CompleteScreen({required this.onDone, this.onFeedback});

  final VoidCallback onDone;
  final ValueChanged<WorkoutFeedback>? onFeedback;

  @override
  State<_CompleteScreen> createState() => _CompleteScreenState();
}

class _CompleteScreenState extends State<_CompleteScreen> {
  WorkoutFeedback? _answer;

  String _reply(WorkoutFeedback answer) => switch (answer) {
    WorkoutFeedback.easy => 'Noted. Your next days get a bit more.',
    WorkoutFeedback.good => 'Great, the plan stays as it is.',
    WorkoutFeedback.hard => 'Noted. Your next days get a bit lighter.',
  };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.emoji_events_rounded, color: AppColors.primaryOnDark, size: 64),
                const SizedBox(height: 16),
                const Text(
                  'Workout Complete!',
                  style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Great job pushing through — see you next session.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white70, fontSize: 14),
                ),
                if (widget.onFeedback != null) ...[
                  const SizedBox(height: 24),
                  Text(
                    _answer == null ? 'How was it?' : _reply(_answer!),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w700),
                  ),
                  if (_answer == null) ...[
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      alignment: WrapAlignment.center,
                      children: [
                        for (final feedback in WorkoutFeedback.values)
                          OutlinedButton(
                            key: Key('feedback-${feedback.name}'),
                            onPressed: () {
                              setState(() => _answer = feedback);
                              widget.onFeedback!(feedback);
                            },
                            style: OutlinedButton.styleFrom(overlayColor: Colors.transparent, 
                              foregroundColor: Colors.white,
                              minimumSize: const Size(64, 44),
                            ),
                            child: Text(feedback.label),
                          ),
                      ],
                    ),
                  ],
                ],
                const SizedBox(height: 28),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(onPressed: widget.onDone, child: const Text('Done')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
