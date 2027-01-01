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

  // Dark-mode palette — "rich charcoal + warm green accent" (2026-08-22,
  // revised same day after user feedback that the first pass "didn't look
  // good"). Warmer/deeper charcoal than the original flat near-black,
  // cards get a distinctly lighter elevated tone (not just +2 shades) so
  // depth actually reads, and the accent green is brightened specifically
  // for dark backgrounds — the light-mode `primary` green looks muddy on
  // dark surfaces, so dark UI uses `primaryOnDark` instead wherever accent
  // color is needed (buttons/switches/icons), never the plain `primary`.
  static const Color darkBackground = Color(0xFF15171A); // warm-charcoal, not flat black
  static const Color darkSurface = Color(0xFF1A1D21);
  static const Color darkCard = Color(0xFF22262B); // visibly elevated vs. background
  static const Color darkCardElevated = Color(0xFF2A2F35); // for cards-on-cards (dialogs, sheets)
  static const Color primaryOnDark = Color(0xFF34C685); // brighter green, pops on dark bg
  static const Color darkTextPrimary = Color(0xFFF2F4F3);
  static const Color darkTextSecondary = Color(0xFFA8AFB8);
  static const Color darkTextMuted = Color(0xFF767E88);
  static const Color darkBorder = Color(0xFF32373D);

  // Brightness-aware helpers (2026-08-22) — screens should call these
  // (passing `context`) instead of the light-only constants above for any
  // structural surface/text/border color, so the whole app genuinely
  // retints in dark mode instead of only ThemeData-level widgets doing so.
  static bool _isDark(BuildContext context) => Theme.of(context).brightness == Brightness.dark;

  static Color scaffoldBg(BuildContext context) => _isDark(context) ? darkBackground : background;
  static Color surfaceOf(BuildContext context) => _isDark(context) ? darkSurface : surface;
  static Color cardOf(BuildContext context) => _isDark(context) ? darkCard : Colors.white;
  /// The calories + macros box on Confirm & Log and Log Manually.
  static Color totalsCardOf(BuildContext context) => _isDark(context) ? darkCardElevated : primaryLight;
  static Color accentOf(BuildContext context) => _isDark(context) ? primaryOnDark : primary;
  static Color textPrimaryOf(BuildContext context) => _isDark(context) ? darkTextPrimary : textPrimary;
  static Color textSecondaryOf(BuildContext context) => _isDark(context) ? darkTextSecondary : textSecondary;
  static Color textMutedOf(BuildContext context) => _isDark(context) ? darkTextMuted : textMuted;
  static Color borderOf(BuildContext context) => _isDark(context) ? darkBorder : border;
}
