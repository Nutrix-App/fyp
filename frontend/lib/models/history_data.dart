import '../utils/health_metrics.dart';
import 'daily_calorie_entry.dart';
import 'log_entry.dart';

class HistoryData {
  const HistoryData({
    required this.weeklyAverageKcal,
    required this.goalKcal,
    required this.proteinGoalG,
    required this.carbsGoalG,
    required this.fatsGoalG,
    required this.days,
    required this.recentLogs,
  });

  final int weeklyAverageKcal;
  final int goalKcal;

  // Daily macro targets — derived from goalKcal via the same 50/20/30
  // calculateMacroGoals() split DashboardProvider uses, so they stay
  // internally consistent (not actually cross-wired to DashboardProvider —
  // History has its own separate dummy goalKcal). Used by the Nutrient
  // Insight card to judge the week's per-day averages.
  final int proteinGoalG;
  final int carbsGoalG;
  final int fatsGoalG;

  final List<DailyCalorieEntry> days;
  final List<LogEntry> recentLogs;

  /// Static placeholder data. Phase 4 replaces this with real values loaded
  /// from the backend and pushed into HistoryProvider.
  factory HistoryData.dummy() {
    const dummyGoalKcal = 2000;
    final macroGoals = calculateMacroGoals(dummyGoalKcal);
    return HistoryData(
      weeklyAverageKcal: 1850,
      goalKcal: dummyGoalKcal,
      proteinGoalG: macroGoals.proteinGoalG,
      carbsGoalG: macroGoals.carbsGoalG,
      fatsGoalG: macroGoals.fatsGoalG,
      days: const [
        // Protein is consistently under target this week (avg 65g vs the
        // 100g goal calculateMacroGoals(2000) derives, ~65%) —
        // deliberately dips below the 80% threshold so the Nutrient
        // Insight card has something real to demonstrate on dummy data.
        // Carbs/fats stay close to their goals (not flagged).
        DailyCalorieEntry(
          dayLabel: 'M',
          calories: 1800,
          exceededGoal: false,
          proteinG: 60,
          carbsG: 240,
          fatsG: 65,
        ),
        DailyCalorieEntry(
          dayLabel: 'T',
          calories: 1950,
          exceededGoal: false,
          proteinG: 70,
          carbsG: 250,
          fatsG: 68,
        ),
        DailyCalorieEntry(
          dayLabel: 'W',
          calories: 1700,
          exceededGoal: false,
          proteinG: 55,
          carbsG: 230,
          fatsG: 60,
        ),
        DailyCalorieEntry(
          dayLabel: 'T',
          calories: 1850,
          exceededGoal: false,
          proteinG: 68,
          carbsG: 245,
          fatsG: 66,
        ),
        DailyCalorieEntry(
          dayLabel: 'F',
          calories: 1650,
          exceededGoal: false,
          proteinG: 62,
          carbsG: 235,
          fatsG: 63,
        ),
        DailyCalorieEntry(
          dayLabel: 'S',
          calories: 1950,
          exceededGoal: false,
          proteinG: 75,
          carbsG: 260,
          fatsG: 70,
        ),
        DailyCalorieEntry(
          dayLabel: 'S',
          calories: 2200,
          exceededGoal: true,
          proteinG: 65,
          carbsG: 250,
          fatsG: 68,
        ),
      ],
      recentLogs: [
        LogEntry(
          dateLabel: 'Monday, May 15',
          kcal: 1800,
          status: LogStatus.withinRange,
          statusText: 'Within target range',
        ),
        LogEntry(
          dateLabel: 'Sunday, May 14',
          kcal: 2200,
          status: LogStatus.limitExceeded,
          statusText: 'Limit Exceeded',
        ),
        LogEntry(
          dateLabel: 'Saturday, May 13',
          kcal: 1950,
          status: LogStatus.withinRange,
          statusText: 'Within target range',
        ),
        LogEntry(
          dateLabel: 'Friday, May 12',
          kcal: 1720,
          status: LogStatus.streak,
          statusText: 'Healthy streak: 4 days',
        ),
      ],
    );
  }
}
