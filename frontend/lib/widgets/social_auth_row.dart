import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import 'loading_button_child.dart';

/// "OR" divider + Google button, shared between Signup and Login, the same on
/// every platform (Android, iOS and web). No Apple button — Sign in with Apple
/// requires a paid ($99/year) Apple Developer account, out of scope for this
/// FYP.
class SocialAuthRow extends StatelessWidget {
  const SocialAuthRow({
    super.key,
    required this.onGooglePressed,
    this.label = 'Continue with Google',
    this.isLoading = false,
    this.isDisabled = false,
  });

  /// "Sign in with Google" on Login, "Sign up with Google" on Signup.
  final String label;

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
          children: [
            Expanded(child: Divider(color: AppColors.borderOf(context))),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                'OR',
                style: TextStyle(color: AppColors.textMutedOf(context), fontSize: 13),
              ),
            ),
            Expanded(child: Divider(color: AppColors.borderOf(context))),
          ],
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: _SocialButton(
            label: label,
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
      style: OutlinedButton.styleFrom(overlayColor: Colors.transparent, 
        backgroundColor: AppColors.surfaceOf(context),
        foregroundColor: AppColors.textPrimaryOf(context),
        side: BorderSide(color: AppColors.borderOf(context)),
        minimumSize: const Size.fromHeight(50),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      ),
      child: LoadingButtonChild(
        isLoading: isLoading,
        color: AppColors.textPrimaryOf(context),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Google's blue "G" (the brand's multi-colour logo is an image).
            const Text(
              'G',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Color(0xFF4285F4)),
            ),
            const SizedBox(width: 10),
            Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
          ],
        ),
      ),
    );
  }
}
