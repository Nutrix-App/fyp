import 'package:flutter/material.dart';
import '../models/daily_calorie_entry.dart';
import '../theme/app_colors.dart';

class WeeklyProgressChart extends StatelessWidget {
  const WeeklyProgressChart({
    super.key,
    required this.days,
    required this.goalKcal,
    this.height = 150,
  });

  final List<DailyCalorieEntry> days;
  final int goalKcal;
  final double height;

  @override
  Widget build(BuildContext context) {
    final maxValue = [
      goalKcal,
      ...days.map((d) => d.calories),
    ].reduce((a, b) => a > b ? a : b) * 1.15;

    final goalLineFromTop = height * (1 - goalKcal / maxValue);

    return SizedBox(
      height: height + 22,
      child: Stack(
        children: [
          Positioned(
            top: goalLineFromTop,
            left: 0,
            right: 0,
            child: CustomPaint(
              size: const Size(double.infinity, 1),
              painter: _DashedLinePainter(color: AppColors.textMutedOf(context)),
            ),
          ),
          SizedBox(
            height: height,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final day in days)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Container(
                        height: (day.calories / maxValue) * height,
                        decoration: BoxDecoration(
                          color: day.exceededGoal ? AppColors.error : AppColors.accentOf(context),
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(6),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: Row(
              children: [
                for (final day in days)
                  Expanded(
                    child: Text(
                      day.dayLabel,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12, color: AppColors.textSecondaryOf(context)),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DashedLinePainter extends CustomPainter {
  _DashedLinePainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color.withValues(alpha: 0.5)
      ..strokeWidth = 1;
    const dashWidth = 4.0;
    const dashGap = 4.0;
    var x = 0.0;
    while (x < size.width) {
      canvas.drawLine(Offset(x, 0), Offset(x + dashWidth, 0), paint);
      x += dashWidth + dashGap;
    }
  }

  @override
  bool shouldRepaint(covariant _DashedLinePainter oldDelegate) => oldDelegate.color != color;
}
