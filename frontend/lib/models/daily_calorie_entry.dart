class DailyCalorieEntry {
  const DailyCalorieEntry({
    required this.dayLabel,
    required this.calories,
    required this.exceededGoal,
    required this.proteinG,
    required this.carbsG,
    required this.fatsG,
  });

  final String dayLabel; // M, T, W, T, F, S, S
  final int calories;
  final bool exceededGoal;

  // Per-day macro totals — feeds the History screen's Nutrient Insight
  // (weekly average vs goal). Phase 4: populated from real logged meals.
  final int proteinG;
  final int carbsG;
  final int fatsG;
}
