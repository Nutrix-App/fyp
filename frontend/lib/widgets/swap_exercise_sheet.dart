import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/exercise_data.dart';
import '../providers/exercise_provider.dart';
import '../providers/profile_provider.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import '../utils/monthly_plan.dart';
import 'exercise_list_tile.dart';
import 'exercise_save_feedback.dart';

/// "Swap this exercise": lists safe replacements for number [index] of plan
/// day [day] and saves the pick.
Future<void> showSwapExerciseSheet(BuildContext context, {required PlanDay day, required int index}) async {
  final profile = context.read<ProfileProvider>().profile;
  final provider = context.read<ExerciseProvider>();
  final view = provider.planFor(profile);
  final options = swapOptions(day: day, index: index, level: view.level, age: profile.age, bmi: view.suggestion.bmi);
  final current = day.exercises[index];

  final picked = await showModalBottomSheet<Exercise>(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (sheetContext) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(sheetContext).size.height * 0.7),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
          children: [
            Text('Swap ${current.name}', style: AppTextStyles.headingOf(sheetContext).copyWith(fontSize: 18)),
            const SizedBox(height: 4),
            Text(
              options.isEmpty
                  ? 'There is no other safe exercise at your level.'
                  : options.first.bodyPart == current.bodyPart
                  ? 'Same body part, suited to you.'
                  : 'No other one for this body part, so here are other safe exercises.',
              style: TextStyle(fontSize: 13, color: AppColors.textSecondaryOf(sheetContext)),
            ),
            const SizedBox(height: 14),
            for (final option in options)
              ExerciseListTile(exercise: option, onTap: () => Navigator.of(sheetContext).pop(option)),
          ],
        ),
      ),
    ),
  );
  if (picked == null || !context.mounted) return;
  await saveOrWarn(
    context,
    provider.swapExercise(day: day.day, originalId: day.originalIds[index], toId: picked.id),
  );
}
