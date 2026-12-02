import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persistence key for storing the user's preferred theme mode.
const String _themeModeKey = 'glamq_theme_mode';

/// Riverpod notifier managing application-wide [ThemeMode].
///
/// Features:
/// - Supports [ThemeMode.system], [ThemeMode.light], and [ThemeMode.dark].
/// - Shared by both Customer and Shop Owner portals.
/// - Persists selections locally across app restarts via [SharedPreferences].
/// - Safe fault-tolerant fallback to [ThemeMode.system] when uninitialized, missing, or invalid.
/// - Supports synchronous pre-initialization at app startup to prevent visible theme flicker.
class ThemeModeNotifier extends Notifier<ThemeMode> {
  final ThemeMode? _initialMode;
  SharedPreferences? _prefs;

  ThemeModeNotifier([this._initialMode]);

  @override
  ThemeMode build() {
    if (_initialMode != null) {
      _initPrefsInstance();
      return _initialMode!;
    }
    _loadFromStorage();
    return ThemeMode.system;
  }

  /// Initialize SharedPreferences instance without overriding current state.
  Future<void> _initPrefsInstance() async {
    try {
      _prefs = await SharedPreferences.getInstance();
    } catch (_) {
      // Storage unavailable; in-memory state remains operational
    }
  }

  /// Asynchronously load saved theme mode from storage when not pre-initialized.
  Future<void> _loadFromStorage() async {
    try {
      _prefs = await SharedPreferences.getInstance();
      final savedString = _prefs?.getString(_themeModeKey);
      if (savedString != null) {
        final resolved = parseThemeMode(savedString);
        if (resolved != state) {
          state = resolved;
        }
      }
    } catch (_) {
      // Fail-safe to default ThemeMode.system
    }
  }

  /// Updates the active theme mode and persists it to disk.
  Future<void> setThemeMode(ThemeMode mode) async {
    if (state == mode) return;
    state = mode;

    try {
      _prefs ??= await SharedPreferences.getInstance();
      await _prefs?.setString(_themeModeKey, mode.name);
    } catch (_) {
      // In-memory update persists for active session even if disk write fails
    }
  }

  /// Safely resolves a stored string into a valid [ThemeMode].
  ///
  /// Defaults to [ThemeMode.system] for unknown or corrupted values.
  static ThemeMode parseThemeMode(String? value) {
    if (value == null) return ThemeMode.system;
    switch (value.trim().toLowerCase()) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
      case 'system':
      default:
        return ThemeMode.system;
    }
  }

  /// Static helper to pre-load theme preference before [runApp] to prevent visual flicker.
  static Future<ThemeMode> loadInitialThemeMode() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_themeModeKey);
      return parseThemeMode(saved);
    } catch (_) {
      return ThemeMode.system;
    }
  }
}

/// Central Riverpod provider for application theme mode.
final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(
  ThemeModeNotifier.new,
);

