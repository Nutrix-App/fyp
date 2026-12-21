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
    this.webButton,
  });

  /// Web only: Google's own sign-in button, shown instead of ours (on web
  /// only Google's button can give the backend an ID token). While the
  /// Google request is in flight a spinner takes its place.
  final Widget? webButton;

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
        const SizedBox(height: 20),
        if (webButton != null)
          SizedBox(
            width: double.infinity,
            height: 48,
            child: isLoading
                ? Center(
                    child: SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: AppColors.accentOf(context),
                      ),
                    ),
                  )
                : Center(child: webButton),
          )
        else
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
        backgroundColor: AppColors.surfaceOf(context),
        foregroundColor: AppColors.textPrimaryOf(context),
        side: BorderSide.none,
        minimumSize: const Size.fromHeight(48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      ),
      child: LoadingButtonChild(
        isLoading: isLoading,
        color: AppColors.textPrimaryOf(context),
        child: Text(label),
      ),
    );
  }
}
