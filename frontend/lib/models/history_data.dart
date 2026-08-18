import 'daily_calorie_entry.dart';
import 'log_entry.dart';

class HistoryData {
  const HistoryData({
    required this.weeklyAverageKcal,
    required this.goalKcal,
    required this.days,
    required this.recentLogs,
  });

  final int weeklyAverageKcal;
  final int goalKcal;
  final List<DailyCalorieEntry> days;
  final List<LogEntry> recentLogs;

  /// Static placeholder data. Phase 4 replaces this with real values loaded
  /// from the backend and pushed into HistoryProvider.
  factory HistoryData.dummy() {
    return const HistoryData(
      weeklyAverageKcal: 1850,
      goalKcal: 2000,
      days: [
        DailyCalorieEntry(dayLabel: 'M', calories: 1800, exceededGoal: false),
        DailyCalorieEntry(dayLabel: 'T', calories: 1950, exceededGoal: false),
        DailyCalorieEntry(dayLabel: 'W', calories: 1700, exceededGoal: false),
        DailyCalorieEntry(dayLabel: 'T', calories: 1850, exceededGoal: false),
        DailyCalorieEntry(dayLabel: 'F', calories: 1650, exceededGoal: false),
        DailyCalorieEntry(dayLabel: 'S', calories: 1950, exceededGoal: false),
        DailyCalorieEntry(dayLabel: 'S', calories: 2200, exceededGoal: true),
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
