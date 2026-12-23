import 'package:flutter/material.dart';
import '../theme/app_colors.dart';

/// Shared "Step X of N" header + progress bar used across the Setup flow.
/// [overallProgress] (0.0-1.0) is the TRUE proportion of all fields across
/// all steps that are filled in so far (e.g. 3 of 6 total fields = 50%),
/// not just the current step's own fields and not the step number. The bar
/// is drawn as [totalSteps] segments so the 33%/67%/100% step boundaries
/// stay visible even though the fill is one continuous overall value.
class SetupProgressHeader extends StatelessWidget {
  const SetupProgressHeader({
    super.key,
    required this.step,
    required this.totalSteps,
    required this.overallProgress,
    this.onBack,
  });

  final int step; // 1-indexed
  final int totalSteps;
  final double overallProgress; // 0.0-1.0, across ALL steps' fields
  /// Null on the first step: nothing to go back to (Signup is not behind it).
  final VoidCallback? onBack;

  /// How full segment [index] (0-indexed, one per step) should render,
  /// given the overall 0.0-1.0 progress spread evenly across [totalSteps].
  double _segmentFill(int index) {
    final segmentStart = index / totalSteps;
    return ((overallProgress - segmentStart) * totalSteps).clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final percent = (overallProgress * 100).round();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            if (onBack != null)
              IconButton(
                onPressed: onBack,
                icon: const Icon(Icons.arrow_back_rounded, color: AppColors.primary),
              )
            else
              const SizedBox(width: 48), // keeps "Step 1 of 3" in the middle
            Expanded(
              child: Text(
                'Step $step of $totalSteps',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textSecondaryOf(context),
                ),
              ),
            ),
            const SizedBox(width: 48),
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 4, 24, 0),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'STEP $step OF $totalSteps',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primary,
                  letterSpacing: 0.5,
                ),
              ),
              Text(
                '$percent% Complete',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textSecondaryOf(context),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Row(
            children: [
              for (var i = 0; i < totalSteps; i++) ...[
                if (i > 0) const SizedBox(width: 6),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      value: _segmentFill(i),
                      minHeight: 6,
                      backgroundColor: AppColors.borderOf(context),
                      valueColor: const AlwaysStoppedAnimation<Color>(AppColors.primary),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
