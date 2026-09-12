import 'package:flutter/material.dart';

import '../data/exercise_data.dart';
import '../theme/app_colors.dart';

/// A "Train by Goal" card (Section 5) — emoji + goal name, per the task
/// spec's literal 🔥/💪/🏃 emoji choice for this section (unlike the body-
/// part grid, which uses Material icons).
class GoalCard extends StatelessWidget {
  const GoalCard({super.key, required this.goal, required this.onTap});

  final String goal; // 'burn_fat' | 'build_muscle' | 'keep_fit'
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        width: 140,
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
        decoration: BoxDecoration(
          color: AppColors.cardOf(context),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.borderOf(context)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(goalEmoji[goal] ?? '🏃', style: const TextStyle(fontSize: 26)),
            const SizedBox(height: 8),
            Text(
              goalLabels[goal] ?? goal,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimaryOf(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
