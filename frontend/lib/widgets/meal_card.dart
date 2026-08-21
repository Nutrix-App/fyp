import 'package:flutter/material.dart';
import '../models/meal_entry.dart';
import '../theme/app_colors.dart';

/// Displays a meal in either its "logged" state (calories shown) or
/// "not logged yet" state (muted, with a quick-add button). The real photo
/// thumbnails from the Figma mock aren't available as assets, so logged
/// meals get an icon badge instead.
class MealCard extends StatelessWidget {
  const MealCard({super.key, required this.meal, this.onAddPressed});

  final MealEntry meal;
  final VoidCallback? onAddPressed;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (!meal.isLogged) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.cardOf(context),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.borderOf(context)),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: isDark ? AppColors.darkCardElevated : AppColors.background,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(meal.icon, color: AppColors.textMutedOf(context), size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    meal.name,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimaryOf(context),
                    ),
                  ),
                  Text(
                    'Not logged yet',
                    style: TextStyle(fontSize: 12.5, color: AppColors.textMutedOf(context)),
                  ),
                ],
              ),
            ),
            InkWell(
              onTap: onAddPressed,
              borderRadius: BorderRadius.circular(20),
              child: CircleAvatar(
                radius: 16,
                backgroundColor: AppColors.accentOf(context),
                child: const Icon(Icons.add_rounded, color: Colors.white, size: 18),
              ),
            ),
          ],
        ),
      );
    }

    final isOver = meal.loggedKcal! > meal.recommendedKcal;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.cardOf(context),
        borderRadius: BorderRadius.circular(16),
        border: isOver ? Border.all(color: AppColors.error.withValues(alpha: 0.4)) : null,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.05),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: isDark ? AppColors.darkCardElevated : AppColors.primaryLight,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(meal.icon, color: AppColors.accentOf(context), size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  meal.name,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimaryOf(context),
                  ),
                ),
                Text(
                  'Recommended: ${meal.recommendedKcal} kcal',
                  style: TextStyle(fontSize: 12.5, color: AppColors.textSecondaryOf(context)),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${meal.loggedKcal}',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: isOver ? AppColors.error : AppColors.accentOf(context),
                ),
              ),
              Text('kcal', style: TextStyle(fontSize: 11, color: AppColors.textMutedOf(context))),
            ],
          ),
        ],
      ),
    );
  }
}
