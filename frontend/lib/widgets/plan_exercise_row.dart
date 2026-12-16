import 'package:flutter/material.dart';

import '../data/exercise_data.dart';
import '../providers/workout_session_provider.dart';
import '../theme/app_colors.dart';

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
  });

  final int index;
  final Exercise exercise;
  final int workSeconds;
  final VoidCallback onTap;
  final VoidCallback? onSwap;

  @override
  Widget build(BuildContext context) {
    final accent = AppColors.accentOf(context);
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
              width: 32,
              height: 32,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: accent.withValues(alpha: 0.12), shape: BoxShape.circle),
              child: Text('$index', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: accent)),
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
                    '${WorkoutSessionProvider.totalSets} × ${workSeconds}s · ${bodyPartLabels[exercise.bodyPart] ?? exercise.bodyPart}'
                    '${exercise.lowImpact ? ' · Low impact' : ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: AppColors.textSecondaryOf(context)),
                  ),
                ],
              ),
            ),
            if (onSwap != null)
              IconButton(
                key: Key('swap-$index'),
                tooltip: 'Swap this exercise',
                visualDensity: VisualDensity.compact,
                icon: Icon(Icons.swap_horiz_rounded, color: accent),
                onPressed: onSwap,
              )
            else
              Icon(Icons.chevron_right_rounded, color: AppColors.textMutedOf(context)),
          ],
        ),
      ),
    );
  }
}
