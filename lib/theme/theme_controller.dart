import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_theme.dart';

/// A colour the person can pick as the app's accent.
class AccentOption {
  const AccentOption(this.name, this.color);
  final String name;
  final Color color;
}

/// Accent colours offered in the theme sheet. The first one is the default.
const accentOptions = [
  AccentOption('Sky', defaultAccent),
  AccentOption('Forest', brand),
  AccentOption('Ocean', Color(0xFF1565C0)),
  AccentOption('Teal', Color(0xFF00796B)),
  AccentOption('Grape', Color(0xFF6A1B9A)),
  AccentOption('Rose', Color(0xFFC2185B)),
  AccentOption('Sunset', Color(0xFFE65100)),
  AccentOption('Slate', Color(0xFF455A64)),
];

/// Everything the person can customise about how the app looks.
class ThemeSettings {
  const ThemeSettings({
    this.mode = ThemeMode.light,
    this.accent = defaultAccent,
    this.pureBlack = false,
    this.showMascot = true,
  });
  final ThemeMode mode;
  final Color accent;

  /// Use a true black background in dark mode.
  final bool pureBlack;

  /// Show Abunis, the mascot, on the home, detail and profile screens.
  final bool showMascot;

  /// True when [accent] is not one of the preset colours.
  bool get isCustomAccent => !accentOptions.any(
    (option) => option.color.toARGB32() == accent.toARGB32(),
  );

  ThemeSettings copyWith({
    ThemeMode? mode,
    Color? accent,
    bool? pureBlack,
    bool? showMascot,
  }) => ThemeSettings(
    mode: mode ?? this.mode,
    accent: accent ?? this.accent,
    pureBlack: pureBlack ?? this.pureBlack,
    showMascot: showMascot ?? this.showMascot,
  );

  @override
  bool operator ==(Object other) =>
      other is ThemeSettings &&
      other.mode == mode &&
      other.pureBlack == pureBlack &&
      other.showMascot == showMascot &&
      other.accent.toARGB32() == accent.toARGB32();

  @override
  int get hashCode => Object.hash(mode, pureBlack, showMascot, accent.toARGB32());
}

/// Holds the chosen theme (mode, accent colour, black background) and
/// remembers it.
class ThemeController extends ValueNotifier<ThemeSettings> {
  ThemeController() : super(const ThemeSettings());

  static const _modeKey = 'themeMode';
  static const _accentKey = 'themeAccent';
  static const _blackKey = 'themePureBlack';
  static const _mascotKey = 'showMascot';

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedMode = prefs.getString(_modeKey);
      final savedAccent = prefs.getInt(_accentKey);
      value = ThemeSettings(
        mode: ThemeMode.values.firstWhere(
          (mode) => mode.name == savedMode,
          orElse: () => ThemeMode.light,
        ),
        accent: savedAccent == null ? defaultAccent : Color(savedAccent),
        pureBlack: prefs.getBool(_blackKey) ?? false,
        showMascot: prefs.getBool(_mascotKey) ?? true,
      );
    } catch (_) {
      // Fall back to the defaults if storage is unavailable.
    }
  }

  Future<void> setMode(ThemeMode mode) async {
    value = value.copyWith(mode: mode);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_modeKey, mode.name);
    } catch (_) {}
  }

  Future<void> setAccent(Color color) async {
    value = value.copyWith(accent: color);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_accentKey, color.toARGB32());
    } catch (_) {}
  }

  Future<void> setPureBlack(bool on) async {
    value = value.copyWith(pureBlack: on);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_blackKey, on);
    } catch (_) {}
  }

  Future<void> setShowMascot(bool on) async {
    value = value.copyWith(showMascot: on);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_mascotKey, on);
    } catch (_) {}
  }

  /// Puts the look back to the defaults. Whether the mascot shows is a
  /// separate choice, so it is left as the person set it.
  Future<void> reset() async {
    value = ThemeSettings(showMascot: value.showMascot);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_modeKey);
      await prefs.remove(_accentKey);
      await prefs.remove(_blackKey);
    } catch (_) {}
  }
}

/// One shared controller for the whole app.
final themeController = ThemeController();
