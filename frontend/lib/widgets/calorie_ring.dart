import 'package:flutter/material.dart';
import '../theme/app_colors.dart';

class CalorieRing extends StatelessWidget {
  const CalorieRing({super.key, required this.goal, required this.consumed, this.size = 190});

  final int goal;
  final int consumed;
  final double size;

  @override
  Widget build(BuildContext context) {
    final remaining = goal - consumed;
    final isOver = remaining < 0;
    final progress = goal <= 0 ? 0.0 : (consumed / goal).clamp(0.0, 1.0);
    final ringColor = isOver ? AppColors.error : AppColors.accentOf(context);

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox(
            width: size,
            height: size,
            child: CircularProgressIndicator(
              value: progress,
              strokeWidth: 14,
              backgroundColor: AppColors.borderOf(context),
              valueColor: AlwaysStoppedAnimation<Color>(ringColor),
              strokeCap: StrokeCap.round,
            ),
          ),
          // Shrinks to fit inside a smaller ring (narrow phones).
          Padding(
            padding: const EdgeInsets.all(22),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${remaining.abs()}',
                    style: TextStyle(
                      fontSize: 34,
                      fontWeight: FontWeight.w800,
                      color: isOver ? AppColors.error : AppColors.textPrimaryOf(context),
                    ),
                  ),
                  Text(
                    isOver ? 'kcal Over' : 'Remaining',
                    style: TextStyle(
                      fontSize: 13,
                      color: isOver ? AppColors.error : AppColors.textSecondaryOf(context),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
