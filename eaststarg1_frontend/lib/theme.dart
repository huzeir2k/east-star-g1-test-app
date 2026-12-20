import 'package:flutter/material.dart';

/// Colours taken from Ontario road signs: guide-sign green and
/// warning-sign yellow on a pale neutral.
abstract final class AppColors {
  static const green = Color(0xFF00623B);
  static const yellow = Color(0xFFFFC20E);
  static const ink = Color(0xFF17211C);
  static const muted = Color(0xFF55625B);
  static const background = Color(0xFFEFF3F0);
  static const line = Color(0xFFD3DCD6);
  static const greenSoft = Color(0xFFDDEFE5);
  static const red = Color(0xFFB3261E);
  static const redSoft = Color(0xFFFBE6E3);
}

ThemeData buildAppTheme() {
  final colors = ColorScheme.fromSeed(
    seedColor: AppColors.green,
    primary: AppColors.green,
    onPrimary: Colors.white,
    surface: AppColors.background,
    onSurface: AppColors.ink,
    error: AppColors.red,
  );
  final buttonShape =
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
  const buttonText = TextStyle(
    fontFamily: 'Overpass',
    fontSize: 17,
    fontWeight: FontWeight.w800,
    letterSpacing: 0,
  );

  return ThemeData(
    colorScheme: colors,
    fontFamily: 'Overpass',
    scaffoldBackgroundColor: AppColors.background,
    textTheme: const TextTheme(
      headlineLarge: TextStyle(
        fontSize: 34,
        height: 1.1,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.5,
      ),
      headlineSmall: TextStyle(
        fontSize: 23,
        height: 1.25,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.2,
      ),
      titleLarge: TextStyle(
        fontSize: 20,
        height: 1.2,
        fontWeight: FontWeight.w800,
      ),
      titleMedium: TextStyle(
        fontSize: 17,
        height: 1.3,
        fontWeight: FontWeight.w600,
        letterSpacing: 0,
      ),
      bodyLarge: TextStyle(fontSize: 17, height: 1.4, letterSpacing: 0),
      bodyMedium: TextStyle(fontSize: 15, height: 1.4, letterSpacing: 0),
    ).apply(bodyColor: AppColors.ink, displayColor: AppColors.ink),
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.background,
      foregroundColor: AppColors.ink,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontFamily: 'Overpass',
        fontSize: 20,
        fontWeight: FontWeight.w800,
        color: AppColors.ink,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 54),
        shape: buttonShape,
        textStyle: buttonText,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 54),
        foregroundColor: AppColors.green,
        side: const BorderSide(color: AppColors.green, width: 2),
        shape: buttonShape,
        textStyle: buttonText,
      ),
    ),
  );
}
