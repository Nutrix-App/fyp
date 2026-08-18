enum LogStatus { withinRange, limitExceeded, streak }

class LogEntry {
  const LogEntry({
    required this.dateLabel,
    required this.kcal,
    required this.status,
    required this.statusText,
  });

  final String dateLabel;
  final int kcal;
  final LogStatus status;
  final String statusText;
}
