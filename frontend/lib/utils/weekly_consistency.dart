import '../models/daily_calorie_entry.dart';

/// One day's standing in the Home "Weekly Consistency" heat-strip.
enum ConsistencyLevel {
  /// Nothing logged that day.
  noLog,

  /// Total calories at or under the goal (reuses [DailyCalorieEntry.exceededGoal]).
  withinRange,

  /// Over the goal, but by no more than [_slightOverFactor].
  slightlyOver,

  /// Over the goal by more than that.
  muchOver,
}

/// Slight-vs-much overshoot boundary: up to +10% over the goal counts as
/// "a little over" (amber), beyond that is "well over" (red). Heuristic —
/// same pending-tuning spirit as the project's other thresholds.
const _slightOverFactor = 1.10;

class WeeklyConsistency {
  const WeeklyConsistency({
    required this.levels,
    required this.withinRangeDays,
    required this.totalDays,
    required this.streak,
  });

  /// One entry per day in the window, oldest first (last entry = today) —
  /// same ordering as [HistoryData.days].
  final List<ConsistencyLevel> levels;

  /// How many days landed [ConsistencyLevel.withinRange].
  final int withinRangeDays;

  /// Size of the window the strip covers (normally 7).
  final int totalDays;

  /// Consecutive [ConsistencyLevel.withinRange] days counting back from
  /// today, stopping at the first day that isn't within range — a no-log
  /// day or an over-goal day both break it.
  final int streak;

  /// [withinRangeDays] / [totalDays] as a whole percent (0 for an empty
  /// window).
  int get percentWithinRange =>
      totalDays == 0 ? 0 : ((withinRangeDays / totalDays) * 100).round();
}

/// Classifies the last-N-days [DailyCalorieEntry] list (as produced by
/// utils/history_aggregation.dart's [buildHistoryData]) into the Weekly
/// Consistency strip: a per-day colour level, the within-range day count,
/// and the current within-range streak.
WeeklyConsistency buildWeeklyConsistency({
  required List<DailyCalorieEntry> days,
  required int calorieGoal,
}) {
  final levels = [for (final day in days) _levelFor(day, calorieGoal)];

  final withinRangeDays =
      levels.where((l) => l == ConsistencyLevel.withinRange).length;

  var streak = 0;
  for (final level in levels.reversed) {
    if (level != ConsistencyLevel.withinRange) break;
    streak++;
  }

  return WeeklyConsistency(
    levels: levels,
    withinRangeDays: withinRangeDays,
    totalDays: levels.length,
    streak: streak,
  );
}

ConsistencyLevel _levelFor(DailyCalorieEntry day, int calorieGoal) {
  // Nothing logged — a 0-kcal day is "not tracked", not "under goal"
  // (mirrors how buildHistoryData treats a no-meal day for streaks).
  if (day.calories <= 0) return ConsistencyLevel.noLog;

  // Within range vs over is exactly the existing per-day flag.
  if (!day.exceededGoal) return ConsistencyLevel.withinRange;

  // Over the goal — split "a little" from "a lot". If there's no usable
  // goal to scale against, call any overshoot the harsher level.
  if (calorieGoal > 0 && day.calories <= calorieGoal * _slightOverFactor) {
    return ConsistencyLevel.slightlyOver;
  }
  return ConsistencyLevel.muchOver;
}
