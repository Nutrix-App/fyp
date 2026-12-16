import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/exercise_data.dart';
import '../providers/exercise_provider.dart';
import '../providers/profile_provider.dart';
import '../theme/app_colors.dart';
import '../utils/monthly_plan.dart';
import '../widgets/exercise_list_tile.dart';
import 'exercise_detail_screen.dart';
import 'workout_timer_screen.dart';
import '../widgets/plan_exercise_row.dart';
import '../widgets/swap_exercise_sheet.dart';
import '../widgets/workout_actions.dart';

/// One day of the 30-day monthly plan: exactly which exercises to do, how
/// long (sets x time, minutes) and roughly how many calories for this
/// user's weight. Tapping an exercise opens the existing "How to do it"
/// screen; "Start Workout" runs the whole day in the existing guided timer
/// and only marks the day done when the timer actually finishes.
class PlanDayScreen extends StatelessWidget {
  const PlanDayScreen({super.key, required this.day, required this.level});

  final PlanDay day;
  final PlanLevel level;

  @override
  Widget build(BuildContext context) {
    final profile = context.watch<ProfileProvider>().profile;
    final provider = context.watch<ExerciseProvider>();
    // Read from the provider so a swap shows at once.
    final view = provider.planFor(profile);
    final day = view.days[this.day.day - 1];
    final level = view.level;
    final next = nextPlanDay(view.days, provider.monthlyCompleted);
    final isDone = provider.monthlyCompleted.contains(day.day);
    final isLocked = !day.isRest && !isDone && day.day > next;
    final minutes = estimatedMinutes(level, day.exercises.length);
    final kcal = estimatedKcal(level, minutes, profile.weightKg);
    final timing = level.timing;

    WorkoutActions actions() => WorkoutActions.of(
      context,
      title: 'Day ${day.day} · ${day.focus}',
      exerciseCount: day.exercises.length,
      level: level.exerciseLevel,
      planDay: day.day,
    );

    void startWorkout() {
      final workout = actions();
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => WorkoutTimerScreen(
            queue: day.exercises,
            level: level.exerciseLevel,
            onComplete: workout.onComplete,
            onFeedback: workout.onFeedback,
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.scaffoldBg(context),
      appBar: AppBar(
        backgroundColor: AppColors.scaffoldBg(context),
        elevation: 0,
        foregroundColor: AppColors.textPrimaryOf(context),
        title: Text('Day ${day.day}'),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                children: [
                  _DayHero(
                    day: day,
                    level: level,
                    minutes: minutes,
                    kcal: kcal,
                    isDone: isDone,
                  ),
                  const SizedBox(height: 24),
                  if (day.isRest) ...[
                    const _Label('ACTIVE RECOVERY (OPTIONAL)'),
                    const SizedBox(height: 6),
                    Text(
                      'Rest is part of the plan - muscles grow and recover today. '
                      'If you feel like moving, try these gentle stretches.',
                      style: TextStyle(fontSize: 13, height: 1.4, color: AppColors.textSecondaryOf(context)),
                    ),
                    const SizedBox(height: 12),
                    for (final e in recoveryStretches(age: profile.age))
                      ExerciseListTile(
                        exercise: e,
                        onTap: () => _openHowTo(context, e, [e], 'beginner', null),
                      ),
                  ] else ...[
                    Row(
                      children: [
                        const Expanded(child: _Label('TODAY\'S EXERCISES')),
                        Text(
                          '3 sets · ${timing.workSeconds}s / ${timing.restSeconds}s rest',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppColors.accentOf(context),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    for (var i = 0; i < day.exercises.length; i++)
                      PlanExerciseRow(
                        index: i + 1,
                        exercise: day.exercises[i],
                        workSeconds: timing.workSeconds,
                        // An open day runs as a whole, starting from the
                        // tapped exercise; a locked one is only practice.
                        onTap: () => isLocked
                            ? _openHowTo(context, day.exercises[i], [day.exercises[i]], level.exerciseLevel, null)
                            : _openHowTo(context, day.exercises[i], day.exercises, level.exerciseLevel, actions()),
                        onSwap: isDone ? null : () => showSwapExerciseSheet(context, day: day, index: i),
                      ),
                    const SizedBox(height: 4),
                    Text(
                      'Tap an exercise to see how to do it, or swap it for another.',
                      style: TextStyle(fontSize: 12, color: AppColors.textMutedOf(context)),
                    ),
                  ],
                ],
              ),
            ),
            if (!day.isRest)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                child: SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    key: const Key('planDayStartButton'),
                    onPressed: isLocked ? null : startWorkout,
                    icon: Icon(isLocked ? Icons.lock_rounded : Icons.play_arrow_rounded),
                    label: Text(
                      isLocked
                          ? 'Finish Day $next first'
                          : (isDone ? 'Do It Again' : 'Start Workout · $minutes min'),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// [workout] is the plan day being run; without it this is practice.
  void _openHowTo(BuildContext context, Exercise e, List<Exercise> queue, String level, WorkoutActions? workout) {
    final actions =
        workout ?? WorkoutActions.of(context, title: e.name, exerciseCount: queue.length, level: level);
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ExerciseDetailScreen(
          exercise: e,
          queue: queue,
          level: level,
          onComplete: actions.onComplete,
          onFeedback: actions.onFeedback,
        ),
      ),
    );
  }
}

class _DayHero extends StatelessWidget {
  const _DayHero({
    required this.day,
    required this.level,
    required this.minutes,
    required this.kcal,
    required this.isDone,
  });

  final PlanDay day;
  final PlanLevel level;
  final int minutes;
  final int kcal;
  final bool isDone;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: day.isRest
              ? const [Color(0xFF3B82F6), Color(0xFF1E40AF)]
              : const [AppColors.primary, AppColors.primaryDark],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'DAY ${day.day} OF $planLength · ${level.label.toUpperCase()}',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                    color: Colors.white70,
                  ),
                ),
              ),
              if (isDone)
                const _HeroPill(icon: Icons.check_circle_rounded, text: 'Completed'),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            day.isRest ? 'Rest & Recover' : day.focus,
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: Colors.white),
          ),
          if (!day.isRest) ...[
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _HeroPill(icon: Icons.fitness_center_rounded, text: '${day.exercises.length} exercises'),
                _HeroPill(icon: Icons.timer_outlined, text: '$minutes min'),
                _HeroPill(icon: Icons.local_fire_department_rounded, text: '≈ $kcal kcal'),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _HeroPill extends StatelessWidget {
  const _HeroPill({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: Colors.white),
          const SizedBox(width: 5),
          Text(text, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white)),
        ],
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);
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
