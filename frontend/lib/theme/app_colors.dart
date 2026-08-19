import 'package:flutter/material.dart';

/// Shared brand palette — keep every screen's greens/grays sourced from here
/// instead of inlining hex values, so the whole app stays visually consistent.
class AppColors {
  AppColors._();

  static const Color primary = Color(0xFF12805C); // NutriX brand green
  static const Color primaryDark = Color(0xFF0B6E4F);
  static const Color primaryLight = Color(0xFFE7F5EE);

  static const Color background = Color(0xFFFFFFFF);
  static const Color surface = Color(0xFFF7F8FA);

  static const Color textPrimary = Color(0xFF1A1D1F);
  static const Color textSecondary = Color(0xFF6B7280);
  static const Color textMuted = Color(0xFF9CA3AF);

  static const Color border = Color(0xFFE5E7EB);
  static const Color error = Color(0xFFDC2626);
  static const Color warning = Color(0xFFF5A623); // matches home_screen's Fats macro color
  static const Color info = Color(0xFF3B82F6); // matches home_screen's Carbs macro color
}
