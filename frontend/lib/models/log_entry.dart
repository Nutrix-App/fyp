enum LogStatus { withinRange, limitExceeded, streak }

class LogEntry {
  const LogEntry({
    required this.dishName,
    required this.dateLabel,
    required this.kcal,
    required this.status,
    required this.statusText,
    this.mealType = '',
    this.timeLabel = '',
  });

  final String dishName;
  final String dateLabel;
  final int kcal;
  final LogStatus status;
  final String statusText;

  /// "breakfast" | "lunch" | "dinner" | "snack" (MealLog's enum); '' if unknown.
  final String mealType;

  /// When it was eaten (logged), PKT clock time like "1:45 PM"; '' if unknown.
  final String timeLabel;
}
