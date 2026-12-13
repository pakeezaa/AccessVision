import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class AppColors {
  // Splash Background
  static const splash = Color(0xFF008577);

  // Accent (scan line, primary call-to-action)
  static const accent = Color(0xFFFFD600);

  // Teal primary for buttons and UI
  static const teal = Color(0xFF008577);
  static const tealDark = Color(0xFF00695C);
  static const tealSoft = Color(0xFFE0F2F1); // light tint for icon badges
  static const primary = teal;
  static const onPrimary = Color(0xFFFFFFFF);
  static const onTeal = Color(0xFFFFFFFF);

  // Light theme backgrounds
  static const background = Color(0xFFF4F7F7);
  static const surface = Color(0xFFFFFFFF);

  // Text colors
  static const textPrimary = Color(0xFF1A1A1A);
  static const textMuted = Color(0xFF5F6F6F);

  // Status
  static const error = Color(0xFFD32F2F);
  static const border = Color(0xFFD5DEDE);
  static const borderStrong = Color(0xFFB8C4C4);
}

class AppTheme {
  static ThemeData get theme {
    final scheme = const ColorScheme.light(
      primary: AppColors.primary,
      onPrimary: AppColors.onPrimary,
      secondary: AppColors.teal,
      surface: AppColors.surface,
      onSurface: AppColors.textPrimary,
      error: AppColors.error,
    );

    OutlineInputBorder border(Color c, double w) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: c, width: w),
    );

    final buttonShape =
    RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: AppColors.background,
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.teal,
        foregroundColor: AppColors.onTeal,
        elevation: 0,
        scrolledUnderElevation: 0,
        iconTheme: IconThemeData(color: AppColors.onTeal, size: 28),
        actionsIconTheme: IconThemeData(color: AppColors.onTeal, size: 28),
        systemOverlayStyle: SystemUiOverlayStyle.light,
        centerTitle: true,
        titleTextStyle: TextStyle(
            fontSize: 22, fontWeight: FontWeight.w700, color: AppColors.onTeal),
      ),
      textTheme: const TextTheme(
        headlineLarge: TextStyle(
            fontSize: 32, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
        titleMedium: TextStyle(
            fontSize: 19, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
        bodyLarge: TextStyle(fontSize: 18, color: AppColors.textPrimary),
        bodyMedium: TextStyle(fontSize: 16, color: AppColors.textMuted),
        labelLarge: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
        labelStyle: const TextStyle(fontSize: 17, color: AppColors.textMuted),
        floatingLabelStyle: const TextStyle(
            fontSize: 17, color: AppColors.teal, fontWeight: FontWeight.w600),
        errorStyle: const TextStyle(fontSize: 14, color: AppColors.error),
        enabledBorder: border(AppColors.borderStrong, 1.2),
        focusedBorder: border(AppColors.teal, 2),
        errorBorder: border(AppColors.error, 1.2),
        focusedErrorBorder: border(AppColors.error, 2),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(56),
          backgroundColor: AppColors.teal,
          foregroundColor: AppColors.onPrimary,
          textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
          shape: buttonShape,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(56),
          foregroundColor: AppColors.teal,
          side: const BorderSide(color: AppColors.teal, width: 1.4),
          textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
          shape: buttonShape,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 48),
          foregroundColor: AppColors.teal,
          textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
        ),
      ),
      sliderTheme: const SliderThemeData(
        activeTrackColor: AppColors.teal,
        thumbColor: AppColors.teal,
        inactiveTrackColor: AppColors.border,
        trackHeight: 6,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((s) =>
        s.contains(WidgetState.selected) ? Colors.white : AppColors.textMuted),
        trackColor: WidgetStateProperty.resolveWith((s) =>
        s.contains(WidgetState.selected)
            ? AppColors.teal
            : AppColors.border),
      ),
      dividerTheme: const DividerThemeData(
          color: AppColors.border, thickness: 1, space: 1),
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.textPrimary,
        contentTextStyle: TextStyle(fontSize: 16, color: Colors.white),
      ),
    );
  }
}
