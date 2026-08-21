import '../models/daily_calorie_entry.dart';

/// Below this fraction of the daily goal, a nutrient's weekly average
/// counts as "consistently low" — simple rule-based comparison, no ML.
const lowNutrientThreshold = 0.8;

/// Minimum number of days with at least one meal logged before a
/// "consistently low" verdict means anything — early in a fresh week
/// (or right after account creation), most days are still 0g by
/// default, which would otherwise always average out "low".
const minLoggedDaysForInsight = 3;

class NutrientAverage {
  const NutrientAverage({required this.label, required this.averageG, required this.goalG});

  final String label; // 'Protein' | 'Carbs' | 'Fats'
  final double averageG;
  final int goalG;

  /// Fraction of the daily goal actually hit on average, e.g. 0.54 means
  /// only 54% of the target was met on a typical day this week.
  double get ratioOfGoal => goalG == 0 ? 1.0 : averageG / goalG;

  bool get isLow => ratioOfGoal < lowNutrientThreshold;
}

/// Averages each day's protein/carbs/fats across [days] and pairs each
/// with its daily goal. Empty [days] averages to 0g for every nutrient.
List<NutrientAverage> calculateWeeklyNutrientAverages({
  required List<DailyCalorieEntry> days,
  required int proteinGoalG,
  required int carbsGoalG,
  required int fatsGoalG,
}) {
  double average(int Function(DailyCalorieEntry) selector) {
    if (days.isEmpty) return 0;
    return days.map(selector).reduce((a, b) => a + b) / days.length;
  }

  return [
    NutrientAverage(
      label: 'Protein',
      averageG: average((d) => d.proteinG),
      goalG: proteinGoalG,
    ),
    NutrientAverage(label: 'Carbs', averageG: average((d) => d.carbsG), goalG: carbsGoalG),
    NutrientAverage(label: 'Fats', averageG: average((d) => d.fatsG), goalG: fatsGoalG),
  ];
}

/// A short, human-readable summary of whichever nutrients were
/// consistently low this week — null when nothing is low, or when fewer
/// than [minLoggedDaysForInsight] days have any logged meals yet (no
/// card shown either way).
String? nutrientInsightMessage(List<NutrientAverage> averages, {required int loggedDaysCount}) {
  if (loggedDaysCount < minLoggedDaysForInsight) return null;

  final low = averages.where((a) => a.isLow).toList();
  if (low.isEmpty) return null;

  if (low.length == 1) {
    final a = low.first;
    return '${a.label} intake was a bit low this week — '
        '${a.averageG.round()}g average vs ${a.goalG}g target.';
  }

  final names = low.map((a) => a.label).join(' and ');
  final details = low.map((a) => '${a.averageG.round()}g vs ${a.goalG}g').join(', ');
  return '$names intake was a bit low this week ($details).';
}
