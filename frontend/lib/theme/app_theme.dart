import 'package:flutter/material.dart';
import 'app_colors.dart';

class AppTheme {
  AppTheme._();

  // No touch effect: the ripple that spread over a button or row when it was
  // tapped, and the tint while it was held, felt distracting (user's choice,
  // 2027-01-01). The tap still works; it just isn't painted.
  static const _noOverlay = WidgetStatePropertyAll<Color>(Colors.transparent);
  static const _noTouchStyle = ButtonStyle(
    overlayColor: _noOverlay,
    splashFactory: NoSplash.splashFactory,
  );

  static ThemeData get light {
    return ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: AppColors.background,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.primary,
        primary: AppColors.primary,
        surface: AppColors.background,
      ),
      fontFamily: 'Roboto',
      splashFactory: NoSplash.splashFactory,
      splashColor: Colors.transparent,
      highlightColor: Colors.transparent,
      textButtonTheme: const TextButtonThemeData(style: _noTouchStyle),
      outlinedButtonTheme: const OutlinedButtonThemeData(style: _noTouchStyle),
      filledButtonTheme: const FilledButtonThemeData(style: _noTouchStyle),
      iconButtonTheme: const IconButtonThemeData(style: _noTouchStyle),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.background,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        centerTitle: true,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          overlayColor: Colors.transparent,
          splashFactory: NoSplash.splashFactory,
          backgroundColor: AppColors.primaryDark,
          foregroundColor: Colors.white,
          minimumSize: const Size.fromHeight(52),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }

  /// Dark counterpart of [light] — added 2026-08-22 to make the Profile
  /// screen's "Theme (Dark/Light)" toggle (previously visual-only, see
  /// CLAUDE.md) actually switch `MaterialApp.theme`. Mirrors light's
  /// structure with the dark palette from app_colors.dart.
  static ThemeData get dark {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: AppColors.darkBackground,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.primaryOnDark,
        brightness: Brightness.dark,
        primary: AppColors.primaryOnDark,
        surface: AppColors.darkSurface,
      ),
      fontFamily: 'Roboto',
      splashFactory: NoSplash.splashFactory,
      splashColor: Colors.transparent,
      highlightColor: Colors.transparent,
      textButtonTheme: const TextButtonThemeData(style: _noTouchStyle),
      outlinedButtonTheme: const OutlinedButtonThemeData(style: _noTouchStyle),
      filledButtonTheme: const FilledButtonThemeData(style: _noTouchStyle),
      iconButtonTheme: const IconButtonThemeData(style: _noTouchStyle),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.darkBackground,
        foregroundColor: AppColors.darkTextPrimary,
        elevation: 0,
        centerTitle: true,
      ),
      cardColor: AppColors.darkCard,
      dividerColor: AppColors.darkBorder,
      dialogTheme: const DialogThemeData(
        backgroundColor: AppColors.darkCardElevated,
        surfaceTintColor: Colors.transparent,
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.darkCardElevated,
        surfaceTintColor: Colors.transparent,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? AppColors.primaryOnDark : null,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? AppColors.primaryOnDark.withValues(alpha: 0.5)
              : null,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          overlayColor: Colors.transparent,
          splashFactory: NoSplash.splashFactory,
          backgroundColor: AppColors.primaryOnDark,
          foregroundColor: const Color(0xFF0B1210), // dark text on the brighter dark-mode green
          minimumSize: const Size.fromHeight(52),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}
