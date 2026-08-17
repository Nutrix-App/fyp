import 'package:flutter/material.dart';
import '../theme/app_colors.dart';

/// Placeholder brand mark — a leaf badge standing in for the real NutriX
/// logo asset. Once the exported PNG/SVG from Figma is added under
/// assets/images/, swap the child Icon here for an Image.asset.
class NutrixLogo extends StatelessWidget {
  const NutrixLogo({super.key, this.size = 110});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.primary, AppColors.primaryDark],
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.25),
            blurRadius: 24,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Icon(Icons.eco_rounded, color: Colors.white, size: size * 0.5),
    );
  }
}
