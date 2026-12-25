import 'package:flutter/material.dart';
import '../models/log_entry.dart';
import '../theme/app_colors.dart';
import 'meal_type_chip.dart' show kMealTypeLabels;

class LogEntryCard extends StatelessWidget {
  const LogEntryCard({super.key, required this.entry});

  final LogEntry entry;

  @override
  Widget build(BuildContext context) {
    final accentColor = AppColors.accentOf(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final _LogStyle style = switch (entry.status) {
      LogStatus.withinRange => _LogStyle(
        accent: accentColor,
        icon: Icons.calendar_today_rounded,
        statusColor: AppColors.textSecondaryOf(context),
        statusWeight: FontWeight.w400,
        muted: false,
      ),
      LogStatus.limitExceeded => _LogStyle(
        accent: AppColors.error,
        icon: Icons.warning_rounded,
        statusColor: AppColors.error,
        statusWeight: FontWeight.w700,
        muted: false,
      ),
      LogStatus.streak => _LogStyle(
        accent: accentColor.withValues(alpha: 0.4),
        icon: Icons.calendar_today_rounded,
        statusColor: AppColors.textMutedOf(context),
        statusWeight: FontWeight.w400,
        muted: true,
      ),
    };

    final kcalColor = entry.status == LogStatus.limitExceeded
        ? AppColors.error
        : (style.muted ? AppColors.textMutedOf(context) : accentColor);

    return Container(
      decoration: BoxDecoration(
        color: AppColors.cardOf(context),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.05),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: IntrinsicHeight(
        child: Row(
          children: [
            Container(
              width: 4,
              decoration: BoxDecoration(
                color: style.accent,
                borderRadius: const BorderRadius.horizontal(left: Radius.circular(16)),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 18,
                      backgroundColor: style.accent.withValues(alpha: 0.12),
                      child: Icon(style.icon, color: style.accent, size: 18),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            entry.dishName,
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                              color: style.muted
                                  ? AppColors.textMutedOf(context)
                                  : AppColors.textPrimaryOf(context),
                            ),
                          ),
                          const SizedBox(height: 3),
                          Row(
                            children: [
                              if (kMealTypeLabels.containsKey(entry.mealType)) ...[
                                _MealTypePill(mealType: entry.mealType, muted: style.muted),
                                const SizedBox(width: 6),
                              ],
                              Flexible(
                                child: Text(
                                  [
                                    if (entry.timeLabel.isNotEmpty) entry.timeLabel,
                                    entry.dateLabel,
                                  ].join(' · '),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 12, color: AppColors.textMutedOf(context)),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 3),
                          Text(
                            entry.statusText,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: style.statusWeight,
                              color: style.statusColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          '${entry.kcal}',
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                            color: kcalColor,
                          ),
                        ),
                        Text(
                          'kcal',
                          style: TextStyle(fontSize: 11, color: AppColors.textMutedOf(context)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Small tinted tag: "Lunch" with its icon.
class _MealTypePill extends StatelessWidget {
  const _MealTypePill({required this.mealType, required this.muted});

  final String mealType;
  final bool muted;

  static const _icons = <String, IconData>{
    'breakfast': Icons.free_breakfast_rounded,
    'lunch': Icons.lunch_dining_rounded,
    'dinner': Icons.dinner_dining_rounded,
    'snack': Icons.cookie_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final color = muted ? AppColors.textMutedOf(context) : AppColors.accentOf(context);
    return Container(
      key: Key('log-meal-type-$mealType'),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(_icons[mealType], size: 12, color: color),
          const SizedBox(width: 3),
          Text(
            kMealTypeLabels[mealType]!,
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color),
          ),
        ],
      ),
    );
  }
}

class _LogStyle {
  const _LogStyle({
    required this.accent,
    required this.icon,
    required this.statusColor,
    required this.statusWeight,
    required this.muted,
  });

  final Color accent;
  final IconData icon;
  final Color statusColor;
  final FontWeight statusWeight;
  final bool muted;
}
