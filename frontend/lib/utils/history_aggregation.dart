import '../models/daily_calorie_entry.dart';
import '../models/history_data.dart';
import '../models/log_entry.dart';
import '../services/meal_service.dart';
import 'pkt_date.dart';

/// A day within a "streak" needs at least this many consecutive
/// within-goal days (including itself) before its Recent Logs entries
/// get relabelled from "Within target range" to "Healthy streak: Ng".
const _minStreakDays = 3;

/// Builds the History screen's [HistoryData] from a flat list of logged
/// meals (GET /api/meals/history) plus the user's real calorie/macro
/// goals (already loaded into DashboardProvider) — the dish-level
/// equivalent of utils/meal_aggregation.dart's aggregateMealCards() for
/// Home. [days] must match how many days [meals] was actually fetched
/// for, so every day in the window gets a chart bar even if nothing was
/// logged that day.
HistoryData buildHistoryData({
  required List<MealLogEntry> meals,
  required int calorieGoal,
  required int proteinGoalG,
  required int carbsGoalG,
  required int fatsGoalG,
  int days = 7,
}) {
  final today = todayPktDayKey();
  final dayKeys = [
    for (var i = days - 1; i >= 0; i--) today.subtract(Duration(days: i)),
  ];

  final mealsByDay = <DateTime, List<MealLogEntry>>{
    for (final day in dayKeys) day: [],
  };
  for (final meal in meals) {
    final day = pktDayKey(meal.loggedAt);
    mealsByDay.putIfAbsent(day, () => []).add(meal);
  }

  final dailyEntryByDay = <DateTime, DailyCalorieEntry>{
    for (final day in dayKeys) day: _dailyEntryFor(day, mealsByDay[day] ?? const [], calorieGoal),
  };
  final dailyEntries = [for (final day in dayKeys) dailyEntryByDay[day]!];

  // Per-meal "over the limit" set. Walk each day's meals in the order they
  // were logged (chronological), keeping a running total. The meal that
  // pushes the running total past the day's calorie goal is flagged, and
  // so is every meal logged after it that day — those were all logged
  // while already over the limit. Meals before the crossing stay normal.
  final overLimitMealIds = <String>{};
  for (final day in dayKeys) {
    final ordered = [...?mealsByDay[day]].asMap().entries.toList()
      ..sort((a, b) {
        final byTime = a.value.loggedAt.compareTo(b.value.loggedAt);
        return byTime != 0 ? byTime : a.key.compareTo(b.key); // stable tiebreak
      });
    var running = 0.0;
    var crossed = false;
    for (final entry in ordered) {
      running += entry.value.calories;
      if (running > calorieGoal) crossed = true;
      if (crossed) overLimitMealIds.add(entry.value.id);
    }
  }

  final weeklyAverageKcal = dailyEntries.isEmpty
      ? 0
      : (dailyEntries.map((d) => d.calories).reduce((a, b) => a + b) / dailyEntries.length).round();

  // Consecutive within-goal run length ending on each day, for the
  // Recent Logs "Healthy streak" label — a day with nothing logged
  // breaks the streak rather than extending it (0 kcal is technically
  // "under goal", but doesn't reflect the user actually tracking that
  // day).
  final streakLengthByDay = <DateTime, int>{};
  var running = 0;
  for (final day in dayKeys) {
    final hasMeals = (mealsByDay[day] ?? const []).isNotEmpty;
    running = (hasMeals && !dailyEntryByDay[day]!.exceededGoal) ? running + 1 : 0;
    streakLengthByDay[day] = running;
  }

  final recentLogs = [
    for (final meal in meals.reversed)
      _logEntryFor(meal, overLimitMealIds, streakLengthByDay),
  ];

  final loggedDaysCount = dayKeys.where((day) => (mealsByDay[day] ?? const []).isNotEmpty).length;

  return HistoryData(
    weeklyAverageKcal: weeklyAverageKcal,
    goalKcal: calorieGoal,
    proteinGoalG: proteinGoalG,
    carbsGoalG: carbsGoalG,
    loggedDaysCount: loggedDaysCount,
    fatsGoalG: fatsGoalG,
    days: dailyEntries,
    recentLogs: recentLogs,
  );
}

DailyCalorieEntry _dailyEntryFor(DateTime day, List<MealLogEntry> dayMeals, int calorieGoal) {
  double sum(double Function(MealLogEntry) selector) =>
      dayMeals.fold(0, (total, meal) => total + selector(meal));

  final calories = sum((m) => m.calories).round();

  return DailyCalorieEntry(
    dayLabel: pktDayLabel(day),
    calories: calories,
    exceededGoal: calories > calorieGoal,
    proteinG: sum((m) => m.protein).round(),
    carbsG: sum((m) => m.carbs).round(),
    fatsG: sum((m) => m.fats).round(),
  );
}

LogEntry _logEntryFor(
  MealLogEntry meal,
  Set<String> overLimitMealIds,
  Map<DateTime, int> streakLengthByDay,
) {
  final day = pktDayKey(meal.loggedAt);
  // "Limit Exceeded" is now per-meal, not per-day: only the meal that
  // crossed the day's goal and everything logged after it that day.
  final exceeded = overLimitMealIds.contains(meal.id);
  final streakLength = streakLengthByDay[day] ?? 0;

  final LogStatus status;
  final String statusText;
  if (exceeded) {
    status = LogStatus.limitExceeded;
    statusText = 'Limit Exceeded';
  } else if (streakLength >= _minStreakDays) {
    status = LogStatus.streak;
    statusText = 'Healthy streak: $streakLength days';
  } else {
    status = LogStatus.withinRange;
    statusText = 'Within target range';
  }

  return LogEntry(
    dishName: meal.dishName,
    dateLabel: pktFullDateLabel(day),
    kcal: meal.calories.round(),
    status: status,
    statusText: statusText,
    mealType: meal.mealType,
    timeLabel: pktTimeLabel(meal.loggedAt),
  );
}
