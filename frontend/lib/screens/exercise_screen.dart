import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../navigation/route_names.dart';
import '../providers/exercise_provider.dart';
import '../providers/profile_provider.dart';
import '../services/meal_service.dart';
import '../services/token_storage.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import '../utils/monthly_plan.dart';
import '../utils/today_workout.dart';
import '../widgets/app_bottom_nav.dart';
import '../widgets/brand_motion.dart';
import '../widgets/exercise_save_feedback.dart';
import '../widgets/initials_avatar.dart';
import '../widgets/log_choice_sheet.dart';
import '../widgets/plan_exercise_row.dart';
import '../widgets/swap_exercise_sheet.dart';
import '../widgets/workout_actions.dart';
import 'exercise_detail_screen.dart';
import 'exercise_library_screen.dart';
import 'history_screen.dart';
import 'monthly_plan_screen.dart';
import 'plan_day_screen.dart';
import 'profile_screen.dart';
import 'workout_history_screen.dart';
import 'workout_timer_screen.dart';

/// The Exercise tab: one thing to do — today's workout from the 30-day
/// plan — then the progress, then the library for practice.
class ExerciseScreen extends StatelessWidget {
  const ExerciseScreen({super.key, this.mealService, this.tokenStorage, this.autoStart = false});

  /// Start today's workout as soon as the saved progress has loaded (the
  /// workout reminder's "Start workout" button).
  final bool autoStart;

  /// Forwarded to History/Profile, same DI-chain reasoning as the other
  /// tab screens.
  final MealService? mealService;
  final TokenStorage? tokenStorage;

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

  void _open(BuildContext context, Widget screen) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));

  @override
  Widget build(BuildContext context) {
    final profileProvider = context.watch<ProfileProvider>();
    final profile = profileProvider.profile;
    final exercises = context.watch<ExerciseProvider>();
    final today = todayWorkoutFor(profile, exercises);
    final day = today.day;
    final level = today.view.level;

    WorkoutRun beginRun() => beginWorkout(
      context,
      title: 'Day ${day.day} · ${day.focus}',
      level: level.exerciseLevel,
      planDay: day.day,
    );

    final setsDone = exercises.setsDoneOn(day.day);
    final halfDone = day.exercises.any((e) => (setsDone[e.id] ?? 0) > 0);

    void start() => _open(
      context,
      WorkoutTimerScreen(queue: day.exercises, level: level.exerciseLevel, run: beginRun()),
    );

    return Scaffold(
      backgroundColor: AppColors.scaffoldBg(context),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
      floatingActionButton: const LogChoiceFab(),
      bottomNavigationBar: AppBottomNav(
        current: AppTab.exercise,
        onHomeTap: () => Navigator.of(context).popUntil((route) => route.isFirst),
        onHistoryTap: () => _push(context, HistoryScreen(mealService: mealService, tokenStorage: tokenStorage)),
        onExerciseTap: () {},
        onProfileTap: () => _push(
          context,
          ProfileScreen(mealService: mealService, tokenStorage: tokenStorage),
          name: profileRouteName,
        ),
      ),
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 96),
          children: [
            if (autoStart)
              _AutoStart(ready: exercises.isReady && !exercises.isLoading, onStart: today.complete ? null : start),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Flexible(child: NutrixWordmark()),
                const SizedBox(width: 8),
                InkWell(
                  onTap: () => _push(
                    context,
                    ProfileScreen(mealService: mealService, tokenStorage: tokenStorage),
                    name: profileRouteName,
                  ),
                  customBorder: const CircleBorder(),
                  child: InitialsAvatar(name: profile.name, photoBytes: profileProvider.photoBytes),
                ),
              ],
            ),
            const SizedBox(height: 20),
            if (exercises.loadError != null) ...[
              _LoadErrorBanner(message: exercises.loadError!, loading: exercises.isLoading, onRetry: exercises.load),
              const SizedBox(height: 16),
            ],
            _TodayHero(
              today: today,
              kcal: estimatedKcal(level, today.minutes, profile.weightKg),
            ),
            const SizedBox(height: 14),
            if (today.complete)
              ElevatedButton(
                key: const Key('newMonthButton'),
                onPressed: () => saveOrWarn(context, exercises.restartMonthlyPlan()),
                child: const Text('Start a New Month'),
              )
            else ...[
              ElevatedButton.icon(
                key: const Key('startTodayButton'),
                onPressed: start,
                icon: const Icon(Icons.play_arrow_rounded),
                label: Text(
                  halfDone
                      ? 'Continue Workout'
                      : (today.doneToday ? 'Do the Next Day' : 'Start Workout · ${today.minutes} min'),
                ),
              ),
              if (halfDone)
                TextButton(
                  key: const Key('startOverButton'),
                  onPressed: () => saveOrWarn(context, exercises.startDayOver()),
                  child: const Text('Start this day over'),
                ),
              const SizedBox(height: 14),
              for (var i = 0; i < day.exercises.length; i++)
                PlanExerciseRow(
                  index: i + 1,
                  exercise: day.exercises[i],
                  workSeconds: level.timing.workSeconds,
                  setsDone: setsDone[day.exercises[i].id] ?? 0,
                  onTap: () => _open(
                    context,
                    ExerciseDetailScreen(
                      exercise: day.exercises[i],
                      queue: day.exercises,
                      level: level.exerciseLevel,
                      beginRun: beginRun,
                    ),
                  ),
                  onSwap: () => showSwapExerciseSheet(context, day: day, index: i),
                ),
            ],
            const SizedBox(height: 18),
            const _Heading('Your Progress'),
            const SizedBox(height: 12),
            _Stats(exercises: exercises),
            const SizedBox(height: 14),
            _MonthGrid(
              days: today.view.days,
              completed: exercises.monthlyCompleted,
              next: day.day,
              onTap: (d) => _open(context, PlanDayScreen(day: d, level: level)),
            ),
            const SizedBox(height: 4),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              children: [
                TextButton(
                  key: const Key('fullPlanButton'),
                  onPressed: () => _open(
                    context,
                    MonthlyPlanScreen(
                      mealService: mealService,
                      tokenStorage: tokenStorage,
                      openedFromExerciseHub: true,
                    ),
                  ),
                  child: const Text('Full plan & level'),
                ),
                TextButton(
                  key: const Key('workoutHistoryButton'),
                  onPressed: () => _open(context, const WorkoutHistoryScreen()),
                  child: const Text('Workout history'),
                ),
              ],
            ),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              key: const Key('libraryButton'),
              onPressed: () => _open(context, const ExerciseLibraryScreen()),
              icon: const Icon(Icons.menu_book_rounded),
              label: const Text('Exercise Library'),
              style: OutlinedButton.styleFrom(overlayColor: Colors.transparent, 
                minimumSize: const Size.fromHeight(52),
                foregroundColor: AppColors.accentOf(context),
                side: BorderSide(color: AppColors.accentOf(context)),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);
  final String text;

  @override
  Widget build(BuildContext context) =>
      Text(text, style: AppTextStyles.headingOf(context).copyWith(fontSize: 18));
}

class _TodayHero extends StatelessWidget {
  const _TodayHero({required this.today, required this.kcal});

  final TodayWorkout today;
  final int kcal;

  @override
  Widget build(BuildContext context) {
    final day = today.day;
    final label = today.complete
        ? '30 DAYS COMPLETE'
        : (today.doneToday ? 'DONE FOR TODAY · NEXT UP' : "TODAY'S WORKOUT");
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.primary, AppColors.primaryDark],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
              color: Colors.white70,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            today.complete ? 'Well done!' : day.focus,
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: Colors.white),
          ),
          const SizedBox(height: 4),
          Text(
            today.complete
                ? 'Start a new month whenever you are ready.'
                : 'Day ${day.day} of $planLength · ${today.view.level.label} · '
                      '${day.exercises.length} exercises · ≈ $kcal kcal',
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Colors.white),
          ),
        ],
      ),
    );
  }
}

class _Stats extends StatelessWidget {
  const _Stats({required this.exercises});
  final ExerciseProvider exercises;

  @override
  Widget build(BuildContext context) {
    final streak = exercises.streak();
    return Column(
      children: [
        Row(
          children: [
            _StatTile(key: const Key('stat-streak'), icon: Icons.local_fire_department_rounded, value: '$streak', label: 'Workout streak'),
            const SizedBox(width: 10),
            _StatTile(key: const Key('stat-exercises'), icon: Icons.check_circle_rounded, value: '${exercises.totalExercises}', label: 'Exercises done'),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            _StatTile(key: const Key('stat-minutes'), icon: Icons.timer_outlined, value: '${exercises.totalMinutes}', label: 'Minutes'),
            const SizedBox(width: 10),
            _StatTile(key: const Key('stat-kcal'), icon: Icons.bolt_rounded, value: '≈ ${exercises.totalKcal}', label: 'kcal burned'),
          ],
        ),
      ],
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({super.key, required this.icon, required this.value, required this.label});

  final IconData icon;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(
          color: AppColors.cardOf(context),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.borderOf(context)),
        ),
        child: Row(
          children: [
            Icon(icon, size: 20, color: AppColors.accentOf(context)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.textPrimaryOf(context)),
                  ),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11.5, color: AppColors.textSecondaryOf(context)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The 30 days, a week per row: done, next, rest and still to come.
class _MonthGrid extends StatelessWidget {
  const _MonthGrid({required this.days, required this.completed, required this.next, required this.onTap});

  final List<PlanDay> days;
  final Set<int> completed;
  final int next;
  final ValueChanged<PlanDay> onTap;

  @override
  Widget build(BuildContext context) {
    final accent = AppColors.accentOf(context);
    return Column(
      children: [
        GridView.count(
          crossAxisCount: 7,
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          physics: const NeverScrollableScrollPhysics(),
          children: [
            for (final d in days)
              InkWell(
                key: Key('grid-day-${d.day}'),
                onTap: () => onTap(d),
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: completed.contains(d.day)
                        ? accent
                        : (d.isRest ? AppColors.surfaceOf(context) : AppColors.cardOf(context)),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: d.day == next && !completed.contains(d.day) ? accent : AppColors.borderOf(context),
                      width: d.day == next && !completed.contains(d.day) ? 2 : 1,
                    ),
                  ),
                  child: completed.contains(d.day)
                      ? const Icon(Icons.check_rounded, size: 16, color: Colors.white)
                      : FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            '${d.day}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: d.isRest ? FontWeight.w500 : FontWeight.w800,
                              color: d.isRest ? AppColors.textMutedOf(context) : AppColors.textPrimaryOf(context),
                            ),
                          ),
                        ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'Green = done · outlined = next · faded = rest day',
          style: TextStyle(fontSize: 11.5, color: AppColors.textMutedOf(context)),
        ),
      ],
    );
  }
}

class _LoadErrorBanner extends StatelessWidget {
  const _LoadErrorBanner({required this.message, required this.loading, required this.onRetry});

  final String message;
  final bool loading;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.error.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          const Icon(Icons.cloud_off_rounded, color: AppColors.error, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Saved progress not loaded. $message',
              style: TextStyle(fontSize: 13, color: AppColors.textPrimaryOf(context)),
            ),
          ),
          TextButton(onPressed: loading ? null : onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}

/// Runs [onStart] once, after the first frame where [ready] is true. Null
/// [onStart] (the month is finished): nothing to start.
class _AutoStart extends StatefulWidget {
  const _AutoStart({required this.ready, required this.onStart});

  final bool ready;
  final VoidCallback? onStart;

  @override
  State<_AutoStart> createState() => _AutoStartState();
}

class _AutoStartState extends State<_AutoStart> {
  bool _done = false;

  @override
  Widget build(BuildContext context) {
    if (!_done && widget.ready) {
      _done = true;
      final start = widget.onStart;
      if (start != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) start();
        });
      }
    }
    return const SizedBox.shrink();
  }
}
