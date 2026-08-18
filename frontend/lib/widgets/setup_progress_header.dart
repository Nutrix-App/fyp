import 'package:flutter/material.dart';
import '../theme/app_colors.dart';

/// Shared "Step X of N" header + progress bar used across the Setup flow.
/// The bar/percent reflect how many of the CURRENT step's own fields are
/// filled in (e.g. 1 of 2 Identity fields = 50%), not the step number.
class SetupProgressHeader extends StatelessWidget {
  const SetupProgressHeader({
    super.key,
    required this.step,
    required this.totalSteps,
    required this.stepProgress,
    required this.onBack,
  });

  final int step; // 1-indexed
  final int totalSteps;
  final double stepProgress; // 0.0-1.0, this step's own field-completion
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final percent = (stepProgress * 100).round();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            IconButton(
              onPressed: onBack,
              icon: const Icon(Icons.arrow_back_rounded, color: AppColors.primary),
            ),
            Expanded(
              child: Text(
                'Step $step of $totalSteps',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textSecondary,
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
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: stepProgress,
              minHeight: 6,
              backgroundColor: AppColors.border,
              valueColor: const AlwaysStoppedAnimation<Color>(AppColors.primary),
            ),
          ),
        ),
      ],
    );
  }
}
