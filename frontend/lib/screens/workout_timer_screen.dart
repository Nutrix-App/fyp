import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/exercise_data.dart';
import '../data/exercise_motion.dart';
import '../providers/workout_session_provider.dart';
import '../theme/app_colors.dart';
import '../utils/monthly_plan.dart';
import '../widgets/workout_actions.dart';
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
  });

  final List<Exercise> queue;
  final String level;
  final WorkoutSessionProvider? sessionProvider;

  /// Saves what gets done; without it the timer only times.
  final WorkoutRun? run;

  @override
  State<WorkoutTimerScreen> createState() => _WorkoutTimerScreenState();
}

class _WorkoutTimerScreenState extends State<WorkoutTimerScreen> {
  late final WorkoutSessionProvider _session = widget.sessionProvider ?? WorkoutSessionProvider();
  Timer? _timer;
  bool _completionReported = false;
  int _reportedSets = 0;

  /// Saves after every set, and once when everything is done.
  void _onSessionChanged() {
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
    _session.addListener(_onSessionChanged);
    _session.start(exercises: widget.queue, level: widget.level, doneSets: widget.run?.doneSets ?? const {});
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _session.tick());
  }

  @override
  void dispose() {
    _timer?.cancel();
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
            child: _ActiveTimer(session: session),
          );
        },
      ),
    );
  }
}

class _ActiveTimer extends StatelessWidget {
  const _ActiveTimer({required this.session});

  final WorkoutSessionProvider session;

  @override
  Widget build(BuildContext context) {
    final exercise = session.currentExercise;
    final isResting = session.phase == WorkoutPhase.resting;
    final isReady = session.phase == WorkoutPhase.ready;
    final total = session.currentIntervalSeconds;
    final progress = total > 0 ? 1 - (session.remainingSeconds / total) : 0.0;
    final isWorking = session.phase == WorkoutPhase.working;
    final shown = session.upNext ?? exercise;
    final repsTarget = exercise != null && exercise.duration.contains('reps') ? exercise.duration : null;
    final messageIndex = total > 0
        ? ((total - session.remainingSeconds) ~/ 4) % motivationalMessages.length
        : 0;

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(
          children: [
            Align(
              alignment: Alignment.topLeft,
              child: IconButton(
                icon: const Icon(Icons.close_rounded, color: Colors.white),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
            // Shrinks on small phones instead of overflowing.
            Expanded(
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: SizedBox(
                    width: 360,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                    Text(
                      isReady ? 'Get Ready' : (isResting ? 'Rest' : (exercise?.name ?? '')),
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 6),
                    if (!isReady)
                      Text(
                        'Set ${session.currentSet}/${session.totalSetsCount} · Exercise ${session.exerciseIndex + 1}/${session.queue.length}',
                        style: const TextStyle(color: Colors.white70, fontSize: 13),
                      ),
                    if (isWorking) ...[
                      const SizedBox(height: 10),
                      Text(
                        repsTarget != null ? 'Target: $repsTarget' : 'Keep going until the timer ends',
                        style: const TextStyle(color: AppColors.primaryOnDark, fontSize: 18, fontWeight: FontWeight.w800),
                      ),
                    ],
                    // While resting, the animation is of what comes next.
                    if (motionSlug(shown?.name ?? '') case final slug?) ...[
                      const SizedBox(height: 14),
                      ExerciseAnimation(slug: slug, figure: motionFigureOf(context), size: 170),
                    ],
                    const SizedBox(height: 18),
                    SizedBox(
                      width: 190,
                      height: 190,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          SizedBox(
                            width: 190,
                            height: 190,
                            child: CircularProgressIndicator(
                              value: progress.clamp(0, 1),
                              strokeWidth: 10,
                              backgroundColor: Colors.white12,
                              valueColor: AlwaysStoppedAnimation(
                                isResting ? AppColors.info : AppColors.primaryOnDark,
                              ),
                            ),
                          ),
                          Text(
                            '${session.remainingSeconds}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 56,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    if (!isReady && !isResting)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 32),
                        child: Text(
                          motivationalMessages[messageIndex],
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.white70, fontSize: 14, fontWeight: FontWeight.w600),
                        ),
                      ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (isWorking)
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 10),
                child: SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    key: const Key('done-set'),
                    // Locked for the first half of the set: a tap two
                    // seconds in must not count as a whole set.
                    onPressed: session.canFinishSet ? session.finishSet : null,
                    // The screen is black: keep the locked button readable.
                    style: ElevatedButton.styleFrom(
                      disabledBackgroundColor: Colors.white12,
                      disabledForegroundColor: Colors.white70,
                    ),
                    child: Text(
                      session.canFinishSet ? 'Done Set' : 'Done Set in ${session.secondsUntilDoneSet}s',
                    ),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Row(
                children: [
                  if (isResting)
                    Expanded(
                      child: OutlinedButton(
                        onPressed: session.skipRest,
                        style: OutlinedButton.styleFrom(foregroundColor: Colors.white),
                        child: const Text('Skip Rest'),
                      ),
                    ),
                  if (isResting) const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: session.isPaused ? session.resume : session.pause,
                      style: OutlinedButton.styleFrom(foregroundColor: Colors.white),
                      child: Text(session.isPaused ? 'Resume' : 'Pause'),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
          ],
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
                            style: OutlinedButton.styleFrom(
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
