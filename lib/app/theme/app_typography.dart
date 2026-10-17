import 'package:flutter/material.dart';

/// Centralized typography definitions for GlamQ.
///
/// Clean, accessible, modern sans-serif scale.
/// Designed for mobile legibility, consistent hierarchy, and touch accessibility.
class AppTypography {
  AppTypography._();

  // Explicit semantic text styles (Can be used directly or through Theme.of(context).textTheme)
  static TextStyle displayLarge(Color color) => TextStyle(
        fontSize: 32,
        fontWeight: FontWeight.w700,
        height: 1.25,
        letterSpacing: -0.5,
        color: color,
      );

  static TextStyle displayMedium(Color color) => TextStyle(
        fontSize: 28,
        fontWeight: FontWeight.w700,
        height: 1.28,
        letterSpacing: -0.5,
        color: color,
      );

  static TextStyle displaySmall(Color color) => TextStyle(
        fontSize: 24,
        fontWeight: FontWeight.w600,
        height: 1.33,
        color: color,
      );

  static TextStyle headlineLarge(Color color) => TextStyle(
        fontSize: 22,
        fontWeight: FontWeight.w600,
        height: 1.35,
        color: color,
      );

  static TextStyle headlineMedium(Color color) => TextStyle(
        fontSize: 20,
        fontWeight: FontWeight.w600,
        height: 1.4,
        color: color,
      );

  static TextStyle headlineSmall(Color color) => TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.w600,
        height: 1.4,
        color: color,
      );

  static TextStyle titleLarge(Color color) => TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w600,
        height: 1.45,
        color: color,
      );

  static TextStyle titleMedium(Color color) => TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        height: 1.45,
        color: color,
      );

  static TextStyle titleSmall(Color color) => TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        height: 1.45,
        color: color,
      );

  static TextStyle bodyLarge(Color color) => TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w400,
        height: 1.5,
        color: color,
      );

  static TextStyle bodyMedium(Color color) => TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w400,
        height: 1.5,
        color: color,
      );

  static TextStyle bodySmall(Color color) => TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w400,
        height: 1.5,
        color: color,
      );

  static TextStyle labelLarge(Color color) => TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        height: 1.4,
        letterSpacing: 0.1,
        color: color,
      );

  static TextStyle labelMedium(Color color) => TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        height: 1.4,
        letterSpacing: 0.2,
        color: color,
      );

  static TextStyle labelSmall(Color color) => TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w500,
        height: 1.4,
        letterSpacing: 0.3,
        color: color,
      );

  /// Button typography token
  static TextStyle button(Color color) => TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        height: 1.33,
        letterSpacing: 0.2,
        color: color,
      );

  /// Caption typography token (metadata, helper text, timestamps)
  static TextStyle caption(Color color) => TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w400,
        height: 1.33,
        color: color,
      );

  /// Factory to construct Material 3 TextTheme
  static TextTheme createTextTheme(Color defaultTextColor) {
    return TextTheme(
      displayLarge: displayLarge(defaultTextColor),
      displayMedium: displayMedium(defaultTextColor),
      displaySmall: displaySmall(defaultTextColor),
      headlineLarge: headlineLarge(defaultTextColor),
      headlineMedium: headlineMedium(defaultTextColor),
      headlineSmall: headlineSmall(defaultTextColor),
      titleLarge: titleLarge(defaultTextColor),
      titleMedium: titleMedium(defaultTextColor),
      titleSmall: titleSmall(defaultTextColor),
      bodyLarge: bodyLarge(defaultTextColor),
      bodyMedium: bodyMedium(defaultTextColor),
      bodySmall: bodySmall(defaultTextColor),
      labelLarge: labelLarge(defaultTextColor),
      labelMedium: labelMedium(defaultTextColor),
      labelSmall: labelSmall(defaultTextColor),
    );
  }
}
