import 'package:flutter/material.dart';
import '../theme/app_colors.dart';

/// "OR" divider + Google/Apple buttons, shared between Signup and Login.
/// Not wired to real OAuth yet — taps just surface a "coming soon" notice.
class SocialAuthRow extends StatelessWidget {
  const SocialAuthRow({super.key});

  void _notAvailableYet(BuildContext context, String provider) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$provider sign-in coming soon')),
    );
  }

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
        Row(
          children: [
            Expanded(
              child: _SocialButton(
                label: 'Google',
                onPressed: () => _notAvailableYet(context, 'Google'),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: _SocialButton(
                label: 'Apple',
                onPressed: () => _notAvailableYet(context, 'Apple'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _SocialButton extends StatelessWidget {
  const _SocialButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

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
      child: Text(label),
    );
  }
}
