import 'package:flutter/material.dart';

import '../data/exercise_motion.dart';
import '../data/exercise_data.dart';
import '../providers/workout_session_provider.dart';
import '../theme/app_colors.dart';
import 'exercise_animation.dart';

/// Numbered row of a plan day: what to do and for how long, with a swap
/// button when [onSwap] is given.
class PlanExerciseRow extends StatelessWidget {
  const PlanExerciseRow({
    super.key,
    required this.index,
    required this.exercise,
    required this.workSeconds,
    required this.onTap,
    this.onSwap,
    this.setsDone = 0,
  });

  final int index;
  final Exercise exercise;
  final int workSeconds;
  final VoidCallback onTap;
  final VoidCallback? onSwap;

  /// Sets of this exercise already done.
  final int setsDone;

  @override
  Widget build(BuildContext context) {
    final accent = AppColors.accentOf(context);
    final done = setsDone >= WorkoutSessionProvider.totalSets;
    final amount = done
        ? '✓ Done'
        : setsDone > 0
        ? '$setsDone of ${WorkoutSessionProvider.totalSets} sets done'
        : '${WorkoutSessionProvider.totalSets} × ${workSeconds}s';
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
        decoration: BoxDecoration(
          color: AppColors.cardOf(context),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.borderOf(context)),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: accent.withValues(alpha: 0.12), shape: BoxShape.circle),
              // The picture where there is one, otherwise the number.
              child: motionSlug(exercise.name) != null
                  ? ExerciseThumbnail(slug: motionSlug(exercise.name)!, figure: motionFigureOf(context), size: 44)
                  : Text('$index', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: accent)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    exercise.name,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimaryOf(context),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '$amount · ${bodyPartLabels[exercise.bodyPart] ?? exercise.bodyPart}'
                    '${exercise.lowImpact ? ' · Low impact' : ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: setsDone > 0 ? FontWeight.w700 : FontWeight.w400,
                      color: setsDone > 0 ? accent : AppColors.textSecondaryOf(context),
                    ),
                  ),
                ],
              ),
            ),
            if (onSwap != null && !done)
              InkWell(
                key: Key('swap-$index'),
                onTap: onSwap,
                borderRadius: BorderRadius.circular(10),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.swap_horiz_rounded, color: accent, size: 22),
                      Text('Change', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: accent)),
                    ],
                  ),
                ),
              )
            else
              Icon(Icons.chevron_right_rounded, color: AppColors.textMutedOf(context)),
          ],
        ),
      ),
    );
  }
}
