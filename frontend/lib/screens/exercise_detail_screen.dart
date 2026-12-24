import 'package:flutter/material.dart';

import '../data/exercise_data.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import '../providers/workout_session_provider.dart';
import '../utils/exercise_personalization.dart';
import '../widgets/workout_actions.dart';
import '../data/exercise_motion.dart';
import '../widgets/exercise_animation.dart';
import 'workout_timer_screen.dart';

/// "How to do it" screen (Section 4, part 1) — shown before a workout
/// starts: instructions, common mistakes, muscles worked, then a "Start
/// Exercise" button into [WorkoutTimerScreen].
///
/// [queue] is the full session this exercise belongs to (a single exercise,
/// or a plan day's full list) — [WorkoutTimerScreen]
/// needs the whole queue so it can move through every exercise in one
/// continuous session; [exercise] is just which one's instructions to show
/// here (normally `queue.first`).
class ExerciseDetailScreen extends StatelessWidget {
  const ExerciseDetailScreen({
    super.key,
    required this.exercise,
    required this.queue,
    required this.level,
    this.beginRun,
  });

  final Exercise exercise;
  final List<Exercise> queue;
  final String level;

  /// Called when Start is tapped; what it returns saves the workout.
  final WorkoutRun Function()? beginRun;

  bool get _isReps => exercise.duration.contains('reps');

  /// The whole queue, beginning with the exercise on screen and wrapping
  /// round, so opening the third one does not start the first.
  List<Exercise> get _queueFromHere {
    final start = queue.indexWhere((e) => e.id == exercise.id);
    if (start <= 0) return queue;
    return [...queue.sublist(start), ...queue.sublist(0, start)];
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.scaffoldBg(context),
      appBar: AppBar(
        backgroundColor: AppColors.scaffoldBg(context),
        elevation: 0,
        foregroundColor: AppColors.textPrimaryOf(context),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                children: [
                  Text(exercise.name, style: AppTextStyles.headingOf(context).copyWith(fontSize: 24)),
                  const SizedBox(height: 4),
                  Text(
                    _isReps
                        ? '${WorkoutSessionProvider.totalSets} sets of ${exercise.duration} · ${levelLabels[exercise.level]}'
                        : '${WorkoutSessionProvider.totalSets} sets × ${workoutTimingForLevel(level).workSeconds}s · ${levelLabels[exercise.level]}',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.accentOf(context)),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _isReps ? 'Count your reps, then tap Done Set.' : 'A timed exercise: keep going until the timer ends.',
                    style: TextStyle(fontSize: 12, color: AppColors.textSecondaryOf(context)),
                  ),
                  if (motionSlug(exercise.name) case final slug?) ...[
                    const SizedBox(height: 16),
                    _MotionCard(slug: slug),
                  ],
                  const SizedBox(height: 20),
                  _SectionLabel('HOW TO DO IT'),
                  const SizedBox(height: 10),
                  ...exercise.instructions.asMap().entries.map(
                    (entry) => _NumberedStep(number: entry.key + 1, text: entry.value),
                  ),
                  const SizedBox(height: 20),
                  _SectionLabel('COMMON MISTAKES TO AVOID'),
                  const SizedBox(height: 10),
                  ...exercise.commonMistakes.map((m) => _BulletLine(text: m)),
                  const SizedBox(height: 20),
                  _SectionLabel('MUSCLES WORKED'),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: exercise.musclesWorked
                        .map(
                          (m) => Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            decoration: BoxDecoration(
                              color: AppColors.accentOf(context).withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              m,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.accentOf(context),
                              ),
                            ),
                          ),
                        )
                        .toList(),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              child: SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => WorkoutTimerScreen(
                        queue: _queueFromHere,
                        level: level,
                        run: beginRun?.call(),
                      ),
                    ),
                  ),
                  child: const Text('Start Exercise'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w800,
        letterSpacing: 0.6,
        color: AppColors.textMutedOf(context),
      ),
    );
  }
}

class _NumberedStep extends StatelessWidget {
  const _NumberedStep({required this.number, required this.text});
  final int number;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 22,
            height: 22,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: AppColors.accentOf(context), shape: BoxShape.circle),
            child: Text(
              '$number',
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Colors.white),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: 14, height: 1.4, color: AppColors.textPrimaryOf(context)),
            ),
          ),
        ],
      ),
    );
  }
}

class _BulletLine extends StatelessWidget {
  const _BulletLine({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.close_rounded, size: 16, color: AppColors.error),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: 13.5, height: 1.4, color: AppColors.textSecondaryOf(context)),
            ),
          ),
        ],
      ),
    );
  }
}

/// The moving picture, what differs from the instructions, and the credit.
class _MotionCard extends StatefulWidget {
  const _MotionCard({required this.slug});

  final String slug;

  @override
  State<_MotionCard> createState() => _MotionCardState();
}

class _MotionCardState extends State<_MotionCard> {
  MotionView _view = MotionView.side;

  /// Set when the user picks a figure; until then the one for their profile.
  MotionFigure? _pickedFigure;

  @override
  Widget build(BuildContext context) {
    final figure = _pickedFigure ?? motionFigureOf(context);
    return Container(
      key: const Key('exercise-motion'),
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
      decoration: BoxDecoration(
        color: AppColors.cardOf(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.borderOf(context)),
      ),
      child: Column(
        children: [
          ExerciseAnimation(slug: widget.slug, figure: figure, view: _view, size: 260),
          const SizedBox(height: 10),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final v in MotionView.values)
                ChoiceChip(
                  key: Key('motion-view-${v.name}'),
                  label: Text(v == MotionView.side ? 'Side view' : 'Front view'),
                  selected: _view == v,
                  onSelected: (_) => setState(() => _view = v),
                ),
              for (final f in MotionFigure.values)
                ChoiceChip(
                  key: Key('motion-figure-${f.name}'),
                  label: Text(f == MotionFigure.female ? 'Female' : 'Male'),
                  selected: figure == f,
                  onSelected: (_) {
                    pickedMotionFigure.value = f; // the timer and the coach's voice follow it
                    setState(() => _pickedFigure = f);
                  },
                ),
            ],
          ),
        ],
      ),
    );
  }
}
