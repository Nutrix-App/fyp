import 'package:flutter/material.dart';
import '../theme/app_colors.dart';

/// Plain gradient circle mark used above auth-screen headings.
class BrandAvatar extends StatelessWidget {
  const BrandAvatar({super.key, this.size = 64});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF4ADE9A), AppColors.primary],
        ),
      ),
    );
  }
}
