import 'package:flutter/material.dart';

import '../data/exercise_data.dart';
import '../theme/app_colors.dart';

/// A single horizontally-scrolled challenge-package card (Section 1 of the
/// Exercise hub) — package name, "N days" duration, tagline, icon, all
/// tinted with the package's own [ChallengePackage.color].
class ChallengePackageCard extends StatelessWidget {
  const ChallengePackageCard({super.key, required this.package, required this.onTap, this.currentDay});

  final ChallengePackage package;
  final VoidCallback onTap;

  /// When the challenge has been started, shows "Day N/total" instead of
  /// the static duration line.
  final int? currentDay;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        width: 170,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: package.color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: package.color.withValues(alpha: 0.3)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(color: package.color, shape: BoxShape.circle),
              child: Icon(package.icon, color: Colors.white, size: 18),
            ),
            const SizedBox(height: 10),
            Text(
              package.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimaryOf(context),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              currentDay != null ? 'Day $currentDay/${package.durationDays}' : '${package.durationDays} days',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: package.color,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              package.tagline,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11.5, color: AppColors.textSecondaryOf(context)),
            ),
          ],
        ),
      ),
    );
  }
}
