import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';

/// Placeholder for the manual meal-entry flow. Reached from the Analyzing
/// screen's "Log Manually" action — either when no food was detected
/// (422) or when the classifier's guess was too low-confidence to show as
/// a result. The full manual-entry form (dish picker + weight + macros)
/// is a separate, not-yet-designed screen; this is just the navigation
/// target so the button has somewhere real to go.
class LogManuallyScreen extends StatelessWidget {
  const LogManuallyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.scaffoldBg(context),
      appBar: AppBar(
        title: const Text('Log Manually'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.edit_note_rounded, size: 56, color: AppColors.accentOf(context)),
              const SizedBox(height: 16),
              Text(
                'Manual logging coming soon',
                style: AppTextStyles.heading.copyWith(color: AppColors.textPrimaryOf(context)),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 10),
              Text(
                "Yahan aap dish, weight aur calories khud enter kar payenge. "
                "Yeh screen abhi design ho rahi hai.",
                style: AppTextStyles.body.copyWith(color: AppColors.textSecondaryOf(context)),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
