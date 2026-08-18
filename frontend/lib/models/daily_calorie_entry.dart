class DailyCalorieEntry {
  const DailyCalorieEntry({
    required this.dayLabel,
    required this.calories,
    required this.exceededGoal,
  });

  final String dayLabel; // M, T, W, T, F, S, S
  final int calories;
  final bool exceededGoal;
}
