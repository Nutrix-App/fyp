import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// backend/models/MealLog.js's `mealType` enum key -> display label.
/// Shared by Confirm & Log and Log Manually so the four chips stay
/// identical everywhere.
const kMealTypeLabels = <String, String>{
  'breakfast': 'Breakfast',
  'lunch': 'Lunch',
  'dinner': 'Dinner',
  'snack': 'Snack',
};

/// A single selectable meal-type pill. Same look the Confirm & Log screen
/// has always used (pulled out of it so Log Manually can reuse it).
class MealTypeChip extends StatelessWidget {
  const MealTypeChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : AppColors.surfaceOf(context),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
            color: selected ? Colors.white : AppColors.textPrimaryOf(context),
          ),
        ),
      ),
    );
  }
}
