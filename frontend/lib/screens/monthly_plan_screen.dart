import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/user_profile.dart';
import '../navigation/route_names.dart';
import '../providers/exercise_provider.dart';
import '../providers/profile_provider.dart';
import '../services/meal_service.dart';
import '../services/token_storage.dart';
import '../theme/app_colors.dart';
import '../utils/monthly_plan.dart';
import '../widgets/app_bottom_nav.dart';
import '../widgets/log_choice_sheet.dart';
import 'exercise_screen.dart';
import 'history_screen.dart';
import 'plan_day_screen.dart';
import 'profile_screen.dart';
import '../widgets/exercise_save_feedback.dart';

/// The 30-day monthly plan. The app suggests Light / Moderate / Heavy from
/// the user's weight, height, age and activity level, and the user can pick
/// any level. Each day opens [PlanDayScreen] with the exact exercises.
class MonthlyPlanScreen extends StatelessWidget {
  const MonthlyPlanScreen({
    super.key,
    this.mealService,
    this.tokenStorage,
    this.openedFromExerciseHub = false,
  });

  /// Forwarded to History/Profile (same DI chain as the other tab screens).
  final MealService? mealService;
  final TokenStorage? tokenStorage;

  /// When opened from the Exercise tab, the "Exercise" nav item just goes
  /// back to it; from Home it replaces this screen with the Exercise tab.
  final bool openedFromExerciseHub;

  void _push(BuildContext context, Widget screen, {String? name}) {
    Navigator.of(context).push(
      PageRouteBuilder(
        settings: name != null ? RouteSettings(name: name) : null,
        transitionDuration: const Duration(milliseconds: 300),
        pageBuilder: (_, animation, __) => screen,
        transitionsBuilder: (_, animation, __, child) => FadeTransition(opacity: animation, child: child),
      ),
    );
  }

  void _openDay(BuildContext context, PlanDay day, PlanLevel level) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => PlanDayScreen(day: day, level: level)),
    );
  }

  Future<void> _changeLevel(
    BuildContext context,
    ExerciseProvider provider,
    PlanLevel tapped,
    MonthlyPlanView view,
  ) async {
    if (tapped == view.level) return;
    final newChoice = tapped == view.suggestion.level ? null : tapped;
    if (provider.monthlyStarted && provider.monthlyCompleted.isNotEmpty) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Switch to ${tapped.label}?'),
          content: const Text('Your current plan progress will reset and a new 30-day plan will start.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Switch')),
          ],
        ),
      );
      if (ok != true) return;
    }
    if (!context.mounted) return;
    await saveOrWarn(context, provider.chooseMonthlyLevel(newChoice));
  }

  @override
  Widget build(BuildContext context) {
    final profile = context.watch<ProfileProvider>().profile;
    final provider = context.watch<ExerciseProvider>();
    final view = monthlyPlanFor(profile, provider.chosenLevel);
    final completed = provider.monthlyCompleted;
    final next = nextPlanDay(view.days, completed);
    final done = isPlanComplete(view.days, completed);

    return Scaffold(
      backgroundColor: AppColors.scaffoldBg(context),
      appBar: AppBar(
        backgroundColor: AppColors.scaffoldBg(context),
        elevation: 0,
        foregroundColor: AppColors.textPrimaryOf(context),
        title: const Text('Monthly Plan'),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
      floatingActionButton: const LogChoiceFab(),
      bottomNavigationBar: AppBottomNav(
        current: AppTab.exercise,
        onHomeTap: () => Navigator.of(context).popUntil((route) => route.isFirst),
        onHistoryTap: () => _push(context, HistoryScreen(mealService: mealService, tokenStorage: tokenStorage)),
        onExerciseTap: () {
          if (openedFromExerciseHub) {
            Navigator.of(context).pop();
          } else {
            Navigator.of(context).pushReplacement(
              MaterialPageRoute(
                builder: (_) => ExerciseScreen(mealService: mealService, tokenStorage: tokenStorage),
              ),
            );
          }
        },
        onProfileTap: () => _push(
          context,
          ProfileScreen(mealService: mealService, tokenStorage: tokenStorage),
          name: profileRouteName,
        ),
      ),
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 96),
          children: [
            _PlanHero(
              view: view,
              profile: profile,
              started: provider.monthlyStarted,
              completed: completed,
              next: next,
              done: done,
              onPrimary: () {
                if (done) {
                  saveOrWarn(context, provider.restartMonthlyPlan());
                  return;
                }
                if (!provider.monthlyStarted) saveOrWarn(context, provider.startMonthlyPlan());
                _openDay(context, view.days[next - 1], view.level);
              },
            ),
            const SizedBox(height: 20),
            _WhyThisLevel(view: view, isAuto: provider.chosenLevel == null),
            const SizedBox(height: 12),
            Row(
              children: [
                for (final l in PlanLevel.values) ...[
                  Expanded(
                    child: _LevelChip(
                      level: l,
                      selected: l == view.level,
                      suggested: l == view.suggestion.level,
                      onTap: () => _changeLevel(context, provider, l, view),
                    ),
                  ),
                  if (l != PlanLevel.values.last) const SizedBox(width: 8),
                ],
              ],
            ),
            const SizedBox(height: 8),
            Text(
              view.level.blurb,
              style: TextStyle(fontSize: 12.5, color: AppColors.textSecondaryOf(context)),
            ),
            for (var w = 0; w * 7 < planLength; w++) ...[
              const SizedBox(height: 22),
              _WeekHeader(
                week: w + 1,
                days: view.days.skip(w * 7).take(7).toList(),
                completed: completed,
              ),
              const SizedBox(height: 10),
              for (final d in view.days.skip(w * 7).take(7))
                _DayTile(
                  day: d,
                  level: view.level,
                  isDone: completed.contains(d.day),
                  isNext: !done && d.day == next,
                  isLocked: !d.isRest && !completed.contains(d.day) && d.day > next,
                  onTap: () => _openDay(context, d, view.level),
                ),
            ],
            if (provider.monthlyStarted) ...[
              const SizedBox(height: 8),
              Center(
                child: TextButton.icon(
                  onPressed: () async {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: const Text('Restart plan?'),
                        content: const Text('All progress for this month will be cleared.'),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Restart')),
                        ],
                      ),
                    );
                    if (ok == true && context.mounted) await saveOrWarn(context, provider.restartMonthlyPlan());
                  },
                  icon: const Icon(Icons.restart_alt_rounded, size: 18),
                  label: const Text('Restart plan'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Top banner: level, progress ring and the next workout with one button.
class _PlanHero extends StatelessWidget {
  const _PlanHero({
    required this.view,
    required this.profile,
    required this.started,
    required this.completed,
    required this.next,
    required this.done,
    required this.onPrimary,
  });

  final MonthlyPlanView view;
  final UserProfile profile;
  final bool started;
  final Set<int> completed;
  final int next;
  final bool done;
  final VoidCallback onPrimary;

  @override
  Widget build(BuildContext context) {
    final workoutDays = view.days.where((d) => !d.isRest).length;
    final doneCount = view.days.where((d) => !d.isRest && completed.contains(d.day)).length;
    final progress = workoutDays == 0 ? 0.0 : doneCount / workoutDays;
    final nextDay = view.days[next - 1];
    final minutes = estimatedMinutes(view.level, nextDay.exercises.length);
    final kcal = estimatedKcal(view.level, minutes, profile.weightKg);

    final String headline;
    final String detail;
    final String button;
    if (done) {
      headline = 'Plan complete!';
      detail = 'You finished all $workoutDays workouts. Start a new month to keep the streak going.';
      button = 'Start New Month';
    } else if (!started) {
      headline = 'Ready when you are';
      detail = 'Day 1 · ${nextDay.focus} · ${nextDay.exercises.length} exercises · $minutes min';
      button = 'Start Plan';
    } else {
      headline = 'Next: Day $next';
      detail = '${nextDay.focus} · ${nextDay.exercises.length} exercises · $minutes min · ≈ $kcal kcal';
      button = "Start Today's Workout";
    }

    return Container(
      key: const Key('monthlyPlanHero'),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.primary, AppColors.primaryDark],
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.25),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'YOUR 30-DAY PLAN',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.9,
                        color: Colors.white70,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${view.level.label} Plan',
                      style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: Colors.white),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${view.level.weekPattern.length} days a week · $workoutDays workouts',
                      style: const TextStyle(fontSize: 12.5, color: Colors.white70),
                    ),
                  ],
                ),
              ),
              SizedBox(
                width: 76,
                height: 76,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox(
                      width: 76,
                      height: 76,
                      child: CircularProgressIndicator(
                        value: progress,
                        strokeWidth: 7,
                        backgroundColor: Colors.white24,
                        valueColor: const AlwaysStoppedAnimation(Colors.white),
                      ),
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '$doneCount/$workoutDays',
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Colors.white),
                        ),
                        const Text('done', style: TextStyle(fontSize: 10.5, color: Colors.white70)),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  headline,
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Colors.white),
                ),
                const SizedBox(height: 4),
                Text(detail, style: const TextStyle(fontSize: 12.5, height: 1.35, color: Colors.white)),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    key: const Key('monthlyPlanPrimaryButton'),
                    onPressed: onPrimary,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: AppColors.primaryDark,
                    ),
                    child: Text(button),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _WhyThisLevel extends StatelessWidget {
  const _WhyThisLevel({required this.view, required this.isAuto});

  final MonthlyPlanView view;
  final bool isAuto;

  @override
  Widget build(BuildContext context) {
    final accent = AppColors.accentOf(context);
    return Container(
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
          const SizedBox(height: 4),
          Text(
            isAuto
                ? 'Based on your profile. You can switch level anytime.'
                : 'You picked ${view.level.label}. Tap ${view.suggestion.level.label} to go back to the suggestion.',
            style: TextStyle(fontSize: 12.5, color: AppColors.textSecondaryOf(context)),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final r in view.suggestion.reasons)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    r,
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: accent),
                  ),
                ),
            ],
          ),
        ],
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
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: selected ? accent.withValues(alpha: 0.14) : AppColors.cardOf(context),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? accent : AppColors.borderOf(context),
            width: selected ? 1.6 : 1,
          ),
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
              style: TextStyle(
                fontSize: 11,
                fontWeight: suggested ? FontWeight.w700 : FontWeight.w400,
                color: suggested ? accent : AppColors.textMutedOf(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WeekHeader extends StatelessWidget {
  const _WeekHeader({required this.week, required this.days, required this.completed});

  final int week;
  final List<PlanDay> days;
  final Set<int> completed;

  @override
  Widget build(BuildContext context) {
    final workouts = days.where((d) => !d.isRest).toList();
    final doneCount = workouts.where((d) => completed.contains(d.day)).length;
    return Row(
      children: [
        Text(
          'Week $week',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.textPrimaryOf(context)),
        ),
        const Spacer(),
        Text(
          '$doneCount/${workouts.length} workouts',
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.textMutedOf(context)),
        ),
      ],
    );
  }
}

/// One day in the list — shows the actual exercise names, not just a count.
class _DayTile extends StatelessWidget {
  const _DayTile({
    required this.day,
    required this.level,
    required this.isDone,
    required this.isNext,
    required this.isLocked,
    required this.onTap,
  });

  final PlanDay day;
  final PlanLevel level;
  final bool isDone;
  final bool isNext;
  final bool isLocked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = AppColors.accentOf(context);
    final names = day.exercises.map((e) => e.name).toList();
    final preview = names.length <= 3 ? names.join(', ') : '${names.take(3).join(', ')} +${names.length - 3} more';

    final Widget badge;
    if (isDone) {
      badge = Icon(Icons.check_circle_rounded, color: accent, size: 30);
    } else if (day.isRest) {
      badge = Icon(Icons.bedtime_rounded, color: AppColors.info, size: 26);
    } else {
      badge = Container(
        width: 30,
        height: 30,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isNext ? accent : accent.withValues(alpha: 0.1),
          shape: BoxShape.circle,
        ),
        child: Text(
          '${day.day}',
          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: isNext ? Colors.white : accent),
        ),
      );
    }

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.cardOf(context),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isNext ? accent : AppColors.borderOf(context),
            width: isNext ? 1.6 : 1,
          ),
        ),
        child: Row(
          children: [
            SizedBox(width: 32, child: Center(child: badge)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          day.isRest ? 'Day ${day.day} · Rest' : 'Day ${day.day} · ${day.focus}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimaryOf(context),
                          ),
                        ),
                      ),
                      if (isNext) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(color: accent, borderRadius: BorderRadius.circular(8)),
                          child: const Text(
                            'NEXT',
                            style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: Colors.white),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    day.isRest ? 'Recovery day · optional light stretching' : preview,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, height: 1.35, color: AppColors.textSecondaryOf(context)),
                  ),
                  if (!day.isRest) ...[
                    const SizedBox(height: 3),
                    Text(
                      '${day.exercises.length} exercises · ${estimatedMinutes(level, day.exercises.length)} min',
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: AppColors.textMutedOf(context)),
                    ),
                  ],
                ],
              ),
            ),
            Icon(
              isLocked ? Icons.lock_outline_rounded : Icons.chevron_right_rounded,
              size: isLocked ? 18 : 22,
              color: AppColors.textMutedOf(context),
            ),
          ],
        ),
      ),
    );
  }
}
