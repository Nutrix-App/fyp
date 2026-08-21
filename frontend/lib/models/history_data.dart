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

  /// Placeholder used only before the first real GET /api/meals/history
  /// resolves (HistoryScreen shows its own loading spinner over this, so
  /// it's never actually rendered) — no dummy/demo data, unlike the old
  /// HistoryData.dummy().
  factory HistoryData.empty() => const HistoryData(
    weeklyAverageKcal: 0,
    goalKcal: 0,
    proteinGoalG: 0,
    carbsGoalG: 0,
    fatsGoalG: 0,
    days: [],
    recentLogs: [],
  );
}
