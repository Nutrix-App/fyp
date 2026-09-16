import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../utils/weekly_consistency.dart';

/// Home Dashboard card: a 7-day calorie-consistency heat-strip
/// (green = within range, amber = a little over, red = well over,
/// grey = nothing logged), the "X% (Y/7 din target ke andar)" summary,
/// and the current within-range streak.
class WeeklyConsistencyCard extends StatelessWidget {
  const WeeklyConsistencyCard({super.key, required this.consistency});

  final WeeklyConsistency consistency;

  Color _colorFor(ConsistencyLevel level, BuildContext context) {
    switch (level) {
      case ConsistencyLevel.withinRange:
        return AppColors.accentOf(context);
      case ConsistencyLevel.slightlyOver:
        return AppColors.warning;
      case ConsistencyLevel.muchOver:
        return AppColors.error;
      case ConsistencyLevel.noLog:
        return AppColors.borderOf(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final within = consistency.withinRangeDays;
    final total = consistency.totalDays;
    final streak = consistency.streak;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.cardOf(context),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'Weekly Consistency',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimaryOf(context),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // A real Icon rather than the 🔥 emoji glyph — the emoji
                  // doesn't render on every system/font (showed as a blank
                  // tofu box in live testing), an Icon always does.
                  if (streak > 0) ...[
                    Icon(
                      Icons.local_fire_department_rounded,
                      size: 15,
                      color: AppColors.accentOf(context),
                    ),
                    const SizedBox(width: 4),
                  ],
                  Text(
                    streak > 0 ? '$streak-Day Streak' : 'No streak yet',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: streak > 0
                          ? AppColors.accentOf(context)
                          : AppColors.textMutedOf(context),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              for (var i = 0; i < consistency.levels.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                  child: AspectRatio(
                    aspectRatio: 1,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: _colorFor(consistency.levels[i], context),
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 14),
          Text(
            '${consistency.percentWithinRange}% ($within/$total din target ke andar)',
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: AppColors.textSecondaryOf(context),
            ),
          ),
        ],
      ),
    );
  }
}
