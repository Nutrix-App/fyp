import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/exercise_provider.dart';
import '../providers/profile_provider.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import '../utils/monthly_plan.dart';
import 'exercise_detail_screen.dart';

/// 30-day plan: the app suggests Light / Moderate / Heavy from the user's
/// weight, height, age and activity level; the user can pick any level.
class MonthlyPlanScreen extends StatelessWidget {
  const MonthlyPlanScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final profile = context.watch<ProfileProvider>().profile;
    final provider = context.watch<ExerciseProvider>();
    final view = monthlyPlanFor(profile, provider.chosenLevel);
    final level = view.level;
    final isAuto = provider.chosenLevel == null;
    final completed = provider.monthlyCompleted;
    final today = nextPlanDay(view.days, completed);
    final done = isPlanComplete(view.days, completed);
    final accent = AppColors.accentOf(context);
    final workoutDays = view.days.where((d) => !d.isRest).length;
    final timing = level.timing;

    return Scaffold(
      backgroundColor: AppColors.scaffoldBg(context),
      appBar: AppBar(
        backgroundColor: AppColors.scaffoldBg(context),
        elevation: 0,
        foregroundColor: AppColors.textPrimaryOf(context),
        title: const Text('30-Day Plan'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          children: [
            // --- Suggestion --------------------------------------------
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.cardOf(context),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.borderOf(context)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.auto_awesome_rounded, size: 18, color: accent),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Suggested for you: ${view.suggestion.level.label}',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimaryOf(context),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  for (final r in view.suggestion.reasons)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 2),
                      child: Text('• $r', style: AppTextStyles.body),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // --- Level picker ------------------------------------------
            Row(
              children: [
                for (final l in PlanLevel.values) ...[
                  Expanded(
                    child: _LevelChip(
                      level: l,
                      selected: l == level,
                      suggested: l == view.suggestion.level,
                      onTap: () => provider.chooseMonthlyLevel(
                        l == view.suggestion.level ? null : l,
                      ),
                    ),
                  ),
                  if (l != PlanLevel.values.last) const SizedBox(width: 8),
                ],
              ],
            ),
            const SizedBox(height: 8),
            Text(
              isAuto
                  ? '${level.blurb}. Tap another level to switch.'
                  : '${level.blurb}. You chose this level - tap "${view.suggestion.level.label}" to go back to the suggestion.',
              style: AppTextStyles.body,
            ),
            const SizedBox(height: 12),
            Text(
              '$workoutDays workout days · ${level.baseExercisesPerDay}-${level.baseExercisesPerDay + 1} exercises/day · '
              '${timing.workSeconds}s work / ${timing.restSeconds}s rest',
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: accent),
            ),
            const SizedBox(height: 16),

            if (!provider.monthlyStarted)
              ElevatedButton(
                onPressed: provider.startMonthlyPlan,
                child: const Text('Start 30-Day Plan'),
              )
            else
              Row(
                children: [
                  Expanded(
                    child: Text(
                      done
                          ? 'Plan complete - great work!'
                          : 'Day $today/$planLength · ${completed.length}/$workoutDays workouts done',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: accent),
                    ),
                  ),
                  TextButton(onPressed: provider.restartMonthlyPlan, child: const Text('Restart')),
                ],
              ),
            const SizedBox(height: 12),

            // --- Days ----------------------------------------------------
            for (final d in view.days)
              _DayTile(
                day: d,
                isDone: completed.contains(d.day) || (d.isRest && provider.monthlyStarted && d.day < today),
                canStart: provider.monthlyStarted && !d.isRest && d.day <= today,
                isToday: provider.monthlyStarted && d.day == today && !done,
                onStart: () async {
                  await Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => ExerciseDetailScreen(
                        exercise: d.exercises.first,
                        queue: d.exercises,
                        level: level.exerciseLevel,
                      ),
                    ),
                  );
                  if (context.mounted) provider.completeMonthlyDay(d.day);
                },
              ),
          ],
        ),
      ),
    );
  }
}

class _LevelChip extends StatelessWidget {
  const _LevelChip({
    required this.level,
    required this.selected,
    required this.suggested,
    required this.onTap,
  });

  final PlanLevel level;
  final bool selected;
  final bool suggested;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = AppColors.accentOf(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: selected ? accent.withValues(alpha: 0.14) : AppColors.cardOf(context),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: selected ? accent : AppColors.borderOf(context), width: selected ? 1.6 : 1),
        ),
        child: Column(
          children: [
            Text(
              level.label,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: selected ? accent : AppColors.textPrimaryOf(context),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              suggested ? 'Suggested' : '${level.weekPattern.length} days/wk',
              style: TextStyle(fontSize: 11, color: AppColors.textMutedOf(context)),
            ),
          ],
        ),
      ),
    );
  }
}

class _DayTile extends StatelessWidget {
  const _DayTile({
    required this.day,
    required this.isDone,
    required this.canStart,
    required this.isToday,
    required this.onStart,
  });

  final PlanDay day;
  final bool isDone;
  final bool canStart;
  final bool isToday;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final accent = AppColors.accentOf(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.cardOf(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isToday || isDone ? accent : AppColors.borderOf(context),
          width: isToday ? 1.6 : 1,
        ),
      ),
      child: Row(
        children: [
          Icon(
            isDone
                ? Icons.check_circle_rounded
                : (day.isRest ? Icons.bedtime_rounded : Icons.circle_outlined),
            color: isDone ? accent : AppColors.textMutedOf(context),
            size: 20,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isToday ? 'Day ${day.day} · Today' : 'Day ${day.day}',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimaryOf(context),
                  ),
                ),
                Text(
                  day.isRest
                      ? 'Rest day - recover'
                      : '${day.focus} · ${day.exercises.length} exercises',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: AppColors.textSecondaryOf(context)),
                ),
              ],
            ),
          ),
          if (canStart)
            TextButton(onPressed: onStart, child: Text(isDone ? 'Redo' : 'Go')),
        ],
      ),
    );
  }
}
