import 'package:flutter/material.dart';

/// Shared brand palette — keep every screen's greens/grays sourced from here
/// instead of inlining hex values, so the whole app stays visually consistent.
class AppColors {
  AppColors._();

  static const Color primary = Color(0xFF12805C); // NutriX brand green
  static const Color primaryDark = Color(0xFF0B6E4F);
  static const Color primaryLight = Color(0xFFE7F5EE);

  // Light-mode constants — kept for call sites that are deliberately
  // brightness-independent (brand-colored buttons/badges, dummy-data
  // fixtures used from non-widget code, etc).
  static const Color background = Color(0xFFFFFFFF);
  static const Color surface = Color(0xFFF7F8FA);

  static const Color textPrimary = Color(0xFF1A1D1F);
  static const Color textSecondary = Color(0xFF6B7280);
  static const Color textMuted = Color(0xFF9CA3AF);

  static const Color border = Color(0xFFE5E7EB);
  static const Color error = Color(0xFFDC2626);
  static const Color warning = Color(0xFFF5A623); // matches home_screen's Fats macro color
  static const Color info = Color(0xFF3B82F6); // matches home_screen's Carbs macro color

  // Dark-mode palette (2026-08-22) — used by AppTheme.dark's ColorScheme,
  // and directly by the brightness-aware helpers below.
  static const Color darkBackground = Color(0xFF121417);
  static const Color darkSurface = Color(0xFF1C1F23);
  static const Color darkCard = Color(0xFF23262B);
  static const Color darkTextPrimary = Color(0xFFF3F4F6);
  static const Color darkTextSecondary = Color(0xFF9CA3AF);
  static const Color darkTextMuted = Color(0xFF6B7280);
  static const Color darkBorder = Color(0xFF2D3136);

  // Brightness-aware helpers (2026-08-22) — screens should call these
  // (passing `context`) instead of the light-only constants above for any
  // structural surface/text/border color, so the whole app genuinely
  // retints in dark mode instead of only ThemeData-level widgets doing so.
  static bool _isDark(BuildContext context) => Theme.of(context).brightness == Brightness.dark;

  static Color scaffoldBg(BuildContext context) => _isDark(context) ? darkBackground : background;
  static Color surfaceOf(BuildContext context) => _isDark(context) ? darkSurface : surface;
  static Color cardOf(BuildContext context) => _isDark(context) ? darkCard : Colors.white;
  static Color textPrimaryOf(BuildContext context) => _isDark(context) ? darkTextPrimary : textPrimary;
  static Color textSecondaryOf(BuildContext context) => _isDark(context) ? darkTextSecondary : textSecondary;
  static Color textMutedOf(BuildContext context) => _isDark(context) ? darkTextMuted : textMuted;
  static Color borderOf(BuildContext context) => _isDark(context) ? darkBorder : border;
}
