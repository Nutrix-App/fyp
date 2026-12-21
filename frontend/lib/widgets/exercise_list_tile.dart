import 'package:flutter/material.dart';

import '../data/exercise_motion.dart';
import '../data/exercise_data.dart';
import 'exercise_animation.dart';
import '../theme/app_colors.dart';

/// A single exercise row (name, duration and level) — used by the Exercise
/// Library and the swap sheet.
class ExerciseListTile extends StatelessWidget {
  const ExerciseListTile({super.key, required this.exercise, required this.onTap});

  final Exercise exercise;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: AppColors.cardOf(context),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.borderOf(context)),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: AppColors.accentOf(context).withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: motionSlug(exercise.name) != null
                  ? ExerciseThumbnail(slug: motionSlug(exercise.name)!, figure: motionFigureOf(context), size: 40)
                  : Icon(bodyPartIcons[exercise.bodyPart], color: AppColors.accentOf(context), size: 18),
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
                    '${exercise.duration.contains('reps') ? exercise.duration : 'Timed'} · ${levelLabels[exercise.level]}',
                    style: TextStyle(fontSize: 12, color: AppColors.textSecondaryOf(context)),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: AppColors.textMutedOf(context)),
          ],
        ),
      ),
    );
  }
}
