import '../models/user_profile.dart';
import '../providers/exercise_provider.dart';
import 'monthly_plan.dart';

/// "What do I do today?": the next workout day of the user's plan. Used by
/// the Exercise tab and sent to NutriBot.
class TodayWorkout {
  const TodayWorkout({required this.view, required this.day, required this.complete, required this.doneToday});

  final MonthlyPlanView view;

  /// The next workout day not done yet.
  final PlanDay day;

  /// The whole 30-day plan is finished.
  final bool complete;

  /// A plan workout was already finished today.
  final bool doneToday;

  int get minutes => estimatedMinutes(view.level, day.exercises.length);

  Map<String, dynamic> toJson() => {
    'day': day.day,
    'focus': day.focus,
    'minutes': minutes,
    'exercises': [for (final e in day.exercises) e.name],
    'doneToday': doneToday,
    'complete': complete,
  };
}

TodayWorkout todayWorkoutFor(UserProfile profile, ExerciseProvider exercises, {DateTime? now}) {
  final view = exercises.planFor(profile);
  return TodayWorkout(
    view: view,
    day: view.days[nextPlanDay(view.days, exercises.monthlyCompleted) - 1],
    complete: isPlanComplete(view.days, exercises.monthlyCompleted),
    doneToday: exercises.planWorkoutDoneToday(now: now),
  );
}
