import 'package:flutter/material.dart';

/// Centralized semantic color system for GlamQ.
///
/// Designed with a restrained, modern marketplace aesthetic that serves all
/// categories: Barbers, Salons, Beauty Parlours, Boutiques, Dry Cleaners, and Auto Care.
///
/// Instead of a beauty-only pink/red palette, GlamQ uses:
/// - **Deep Slate Navy** (`primary`): Trustworthy, sharp, gender-neutral, and premium.
/// - **Warm Amber / Gold** (`secondary`): Represents "Queue", priority tokens, appointments, and speed.
/// - **Clean Neutrals**: Spacious slate-tinted whites and greys for high readability.
class AppColors {
  AppColors._();

  // Primary Brand Colors (Deep Slate Navy & Tints)
  static const Color primary = Color(0xFF1E3A8A); // Deep Royal Navy
  static const Color primaryLight = Color(0xFF3B82F6); // Vibrant Blue
  static const Color primaryDark = Color(0xFF172554); // Midnight Navy
  static const Color primaryContainer = Color(0xFFDBEAFE); // Soft Ice Blue tint

  // Secondary Brand Colors (Warm Amber / Queue Accent)
  static const Color secondary = Color(0xFFD97706); // Warm Amber / Gold
  static const Color secondaryLight = Color(0xFFF59E0B); // Bright Amber
  static const Color secondaryDark = Color(0xFFB45309); // Deep Gold
  static const Color secondaryContainer = Color(0xFFFEF3C7); // Soft Amber tint

  // Neutrals (Backgrounds & Surfaces)
  static const Color background = Color(0xFFF8FAFC); // Clean Slate-50 off-white
  static const Color surface = Color(0xFFFFFFFF); // Card & Modal Pure White
  static const Color surfaceVariant = Color(0xFFF1F5F9); // Slate-100 for inputs/chips
  static const Color surfaceElevated = Color(0xFFFFFFFF);

  // Typography / Text Colors
  static const Color textPrimary = Color(0xFF0F172A); // High-contrast Slate-900
  static const Color textSecondary = Color(0xFF64748B); // Secondary Slate-500
  static const Color textDisabled = Color(0xFF94A3B8); // Disabled Slate-400
  static const Color textInverse = Color(0xFFFFFFFF); // On dark elements

  // Borders, Outlines & Dividers
  static const Color border = Color(0xFFE2E8F0); // Subtle Slate-200 card border
  static const Color borderFocused = Color(0xFF1E3A8A); // Active input outline
  static const Color divider = Color(0xFFE2E8F0); // Section dividers

  // Semantic Status Colors
  static const Color success = Color(0xFF16A34A); // Confirmed, completed (Green-600)
  static const Color successContainer = Color(0xFFDCFCE7); // Light green badge
  static const Color warning = Color(0xFFD97706); // In queue, pending (Amber-600)
  static const Color warningContainer = Color(0xFFFEF3C7); // Light amber badge
  static const Color error = Color(0xFFDC2626); // Cancelled, failed (Red-600)
  static const Color errorContainer = Color(0xFFFEE2E2); // Light red badge
  static const Color info = Color(0xFF0284C7); // Instructions, updates (Sky-600)
  static const Color infoContainer = Color(0xFFE0F2FE); // Light sky badge

  // Dark Theme Foundation (Structured for future dark mode activation)
  static const Color darkBackground = Color(0xFF0F172A);
  static const Color darkSurface = Color(0xFF1E293B);
  static const Color darkSurfaceVariant = Color(0xFF334155);
  static const Color darkTextPrimary = Color(0xFFF8FAFC);
  static const Color darkTextSecondary = Color(0xFF94A3B8);
  static const Color darkBorder = Color(0xFF334155);
}
