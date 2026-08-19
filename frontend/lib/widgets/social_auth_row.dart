import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import 'loading_button_child.dart';

/// "OR" divider + Google button, shared between Signup and Login. No Apple
/// button — Sign in with Apple requires a paid ($99/year) Apple Developer
/// account, out of scope for this FYP.
class SocialAuthRow extends StatelessWidget {
  const SocialAuthRow({
    super.key,
    required this.onGooglePressed,
    this.isLoading = false,
    this.isDisabled = false,
  });

  /// Owned by the parent screen — it already has the AuthService/
  /// TokenStorage/navigation logic for the email+password flow, so Google
  /// sign-in reuses that instead of duplicating it here.
  final VoidCallback onGooglePressed;

  /// The Google request itself is in flight — shows this button's own
  /// spinner (and disables it).
  final bool isLoading;

  /// A *different* action on the screen (e.g. email/password submit) is in
  /// flight — disables this button without making it spin, since it isn't
  /// the one doing the work.
  final bool isDisabled;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          children: const [
            Expanded(child: Divider(color: AppColors.border)),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                'OR',
                style: TextStyle(color: AppColors.textMuted, fontSize: 13),
              ),
            ),
            Expanded(child: Divider(color: AppColors.border)),
          ],
        ),
        const SizedBox(height: 20),
        SizedBox(
          width: double.infinity,
          child: _SocialButton(
            label: 'Google',
            onPressed: (isLoading || isDisabled) ? null : onGooglePressed,
            isLoading: isLoading,
          ),
        ),
      ],
    );
  }
}

class _SocialButton extends StatelessWidget {
  const _SocialButton({required this.label, required this.onPressed, this.isLoading = false});

  final String label;
  final VoidCallback? onPressed;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        backgroundColor: AppColors.surface,
        foregroundColor: AppColors.textPrimary,
        side: BorderSide.none,
        minimumSize: const Size.fromHeight(48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      ),
      child: LoadingButtonChild(
        isLoading: isLoading,
        color: AppColors.textPrimary,
        child: Text(label),
      ),
    );
  }
}
