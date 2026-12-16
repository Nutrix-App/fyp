import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/exercise_data.dart';
import '../providers/workout_session_provider.dart';
import '../theme/app_colors.dart';
import '../utils/monthly_plan.dart';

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
    this.onComplete,
    this.onFeedback,
  });

  final List<Exercise> queue;
  final String level;
  final WorkoutSessionProvider? sessionProvider;

  /// Called once, only when the whole session finishes (not when the user
  /// closes the timer early), with the seconds it ran — the workout is saved
  /// and a plan day marked done here.
  final ValueChanged<int>? onComplete;

  /// Set for a plan workout: the finish screen then asks how it was.
  final ValueChanged<WorkoutFeedback>? onFeedback;

  @override
  State<WorkoutTimerScreen> createState() => _WorkoutTimerScreenState();
}

class _WorkoutTimerScreenState extends State<WorkoutTimerScreen> {
  late final WorkoutSessionProvider _session = widget.sessionProvider ?? WorkoutSessionProvider();
  Timer? _timer;
  bool _completionReported = false;

  void _reportCompletion() {
    if (_completionReported || _session.phase != WorkoutPhase.complete) return;
    _completionReported = true;
    _timer?.cancel();
    widget.onComplete?.call(_session.elapsedSeconds);
  }

  @override
  void initState() {
    super.initState();
    _session.addListener(_reportCompletion);
    _session.start(exercises: widget.queue, level: widget.level);
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _session.tick());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _session.removeListener(_reportCompletion);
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
            return _CompleteScreen(onFeedback: widget.onFeedback, onDone: () => Navigator.of(context).pop());
          }
          return _ActiveTimer(session: session);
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
            const Spacer(),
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
            if (isWorking && repsTarget != null) ...[
              const SizedBox(height: 10),
              Text(
                'Target: $repsTarget',
                style: const TextStyle(color: AppColors.primaryOnDark, fontSize: 18, fontWeight: FontWeight.w800),
              ),
            ],
            const SizedBox(height: 32),
            SizedBox(
              width: 220,
              height: 220,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox(
                    width: 220,
                    height: 220,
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
            const SizedBox(height: 32),
            if (!isReady && !isResting)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: Text(
                  motivationalMessages[messageIndex],
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70, fontSize: 14, fontWeight: FontWeight.w600),
                ),
              ),
            const Spacer(),
            if (isWorking && repsTarget != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 10),
                child: SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(onPressed: session.finishSet, child: const Text('Done Set')),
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
