import 'package:flutter/material.dart';

/// Swaps a button's label for a small spinner while an API call is in
/// flight — used by the auth screens (Signup/Login/Forgot Password/Google).
class LoadingButtonChild extends StatelessWidget {
  const LoadingButtonChild({
    super.key,
    required this.isLoading,
    required this.child,
    this.color = Colors.white,
  });

  final bool isLoading;
  final Widget child;

  /// Spinner color — defaults to white for [ElevatedButton]'s filled
  /// style; pass a darker color for outlined/light-background buttons
  /// (e.g. the Google button) where white would be invisible.
  final Color color;

  @override
  Widget build(BuildContext context) {
    if (!isLoading) return child;
    return SizedBox(
      height: 20,
      width: 20,
      child: CircularProgressIndicator(strokeWidth: 2.4, color: color),
    );
  }
}
