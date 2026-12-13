import 'package:flutter/material.dart';
import 'app_colors.dart';

class AppTextStyles {
  AppTextStyles._();

  static const TextStyle logo = TextStyle(
    fontSize: 32,
    fontWeight: FontWeight.w800,
    color: AppColors.primary,
    letterSpacing: 0.2,
  );

  static const TextStyle tagline = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w600,
    color: AppColors.textSecondary,
    letterSpacing: 3,
  );

  static const TextStyle body = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w400,
    color: AppColors.textSecondary,
    height: 1.4,
  );

  static const TextStyle heading = TextStyle(
    fontSize: 26,
    fontWeight: FontWeight.w800,
    color: AppColors.textPrimary,
    height: 1.2,
  );

  // Theme-aware versions — the const styles above carry light-mode text
  // colors, which turn into dark-on-dark text in dark mode.
  static TextStyle taglineOf(BuildContext context) =>
      tagline.copyWith(color: AppColors.textSecondaryOf(context));

  static TextStyle bodyOf(BuildContext context) =>
      body.copyWith(color: AppColors.textSecondaryOf(context));

  static TextStyle headingOf(BuildContext context) =>
      heading.copyWith(color: AppColors.textPrimaryOf(context));
}
