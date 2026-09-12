import 'package:flutter/material.dart';

import '../data/exercise_data.dart';
import '../theme/app_colors.dart';

/// One cell of the "Train by Body Part" 2-column grid (Section 3).
class BodyPartCard extends StatelessWidget {
  const BodyPartCard({super.key, required this.bodyPart, required this.onTap});

  final String bodyPart; // one of [kBodyParts]
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 12),
        decoration: BoxDecoration(
          color: AppColors.cardOf(context),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.borderOf(context)),
        ),
        child: Column(
          children: [
            Icon(bodyPartIcons[bodyPart], color: AppColors.accentOf(context), size: 26),
            const SizedBox(height: 8),
            Text(
              bodyPartLabels[bodyPart] ?? bodyPart,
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
