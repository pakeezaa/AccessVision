import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class AppColors {
  static const splash = Color(0xFF008577);
  static const accent = Color(0xFFFFD600);
  static const teal = Color(0xFF008577);
  static const primary = teal;
  static const onPrimary = Color(0xFFFFFFFF);
  static const onTeal = Color(0xFFFFFFFF);
  static const background = Color(0xFFF8F9FA);
  static const surface = Color(0xFFFFFFFF);
  static const textPrimary = Color(0xFF1A1A1A);
  static const textMuted = Color(0xFF6B7B7B);
  static const error = Color(0xFFD32F2F);
  static const border = Color(0xFFB8C4C4);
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
      borderRadius: BorderRadius.circular(4),
      borderSide: BorderSide(color: c, width: w),
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: AppColors.background,
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.teal,
        foregroundColor: AppColors.onTeal,
        iconTheme: IconThemeData(color: AppColors.onTeal, size: 28),
        actionsIconTheme: IconThemeData(color: AppColors.onTeal, size: 28),
        systemOverlayStyle: SystemUiOverlayStyle.light,
        centerTitle: true,
        titleTextStyle: TextStyle(
            fontSize: 22, fontWeight: FontWeight.w700, color: AppColors.onTeal),
      ),
      textTheme: const TextTheme(
        headlineLarge: TextStyle(
            fontSize: 34, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
        titleMedium: TextStyle(
            fontSize: 20, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
        bodyLarge: TextStyle(fontSize: 18, color: AppColors.textPrimary),
        bodyMedium: TextStyle(fontSize: 17, color: AppColors.textMuted),
        labelLarge: TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
        labelStyle: const TextStyle(fontSize: 18, color: AppColors.textMuted),
        floatingLabelStyle: const TextStyle(
            fontSize: 18, color: AppColors.teal, fontWeight: FontWeight.w600),
        errorStyle: const TextStyle(fontSize: 15, color: AppColors.error),
        enabledBorder: border(AppColors.border, 1.5),
        focusedBorder: border(AppColors.teal, 2),
        errorBorder: border(AppColors.error, 1.5),
        focusedErrorBorder: border(AppColors.error, 2),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(60),
          backgroundColor: AppColors.teal,
          foregroundColor: AppColors.onPrimary,
          textStyle: const TextStyle(fontSize: 19, fontWeight: FontWeight.w600),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(60),
          foregroundColor: AppColors.teal,
          side: const BorderSide(color: AppColors.teal, width: 1.5),
          textStyle: const TextStyle(fontSize: 19, fontWeight: FontWeight.w600),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 52),
          foregroundColor: AppColors.teal,
          textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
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
        s.contains(WidgetState.selected) ? AppColors.teal : AppColors.textMuted),
        trackColor: WidgetStateProperty.resolveWith((s) =>
        s.contains(WidgetState.selected)
            ? AppColors.teal.withOpacity(0.35)
            : AppColors.border),
      ),
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.surface,
        contentTextStyle: TextStyle(fontSize: 17, color: AppColors.textPrimary),
      ),
    );
  }
}