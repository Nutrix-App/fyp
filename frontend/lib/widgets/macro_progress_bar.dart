import 'package:flutter/material.dart';
import '../theme/app_colors.dart';

class MacroProgressBar extends StatelessWidget {
  const MacroProgressBar({
    super.key,
    required this.label,
    required this.consumedG,
    required this.goalG,
    required this.color,
  });

  final String label;
  final int consumedG;
  final int goalG;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final progress = goalG <= 0 ? 0.0 : (consumedG / goalG).clamp(0.0, 1.0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimaryOf(context),
              ),
            ),
            Text(
              '$consumedG / ${goalG}g',
              style: TextStyle(fontSize: 13, color: AppColors.textSecondaryOf(context)),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: progress,
            minHeight: 8,
            backgroundColor: AppColors.borderOf(context),
            valueColor: AlwaysStoppedAnimation<Color>(color),
          ),
        ),
      ],
    );
  }
}
