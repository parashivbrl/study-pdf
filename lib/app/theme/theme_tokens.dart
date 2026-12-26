import 'package:material_ui/material_ui.dart';

import '../../core/models/app_settings.dart';

class ThemeTokens {
  const ThemeTokens({
    required this.canvas,
    required this.surface,
    required this.ink,
    required this.muted,
    required this.accent,
    required this.hairline,
    required this.pageShadow,
    required this.brightness,
  });

  final Color canvas;
  final Color surface;
  final Color ink;
  final Color muted;
  final Color accent;
  final Color hairline;
  final Color pageShadow;
  final Brightness brightness;

  static ThemeTokens resolve({
    required AppSettings settings,
    required Brightness platformBrightness,
  }) {
    final dark = switch (settings.appearanceMode) {
      AppearanceMode.light => false,
      AppearanceMode.dark => true,
      AppearanceMode.system => platformBrightness == Brightness.dark,
    };

    switch (settings.themePreset) {
      case ThemePreset.paper:
        return dark ? _ink : _paper;
      case ThemePreset.ink:
        return _ink;
      case ThemePreset.sepia:
        return dark ? _night : _sepia;
      case ThemePreset.night:
        return _night;
      case ThemePreset.custom:
        return _custom(settings, dark);
    }
  }

  static const _paper = ThemeTokens(
    canvas: Color(0xFFF3EEE4),
    surface: Color(0xFFFBF8F2),
    ink: Color(0xFF1E1B16),
    muted: Color(0xFF6F685C),
    accent: Color(0xFF3D5A4C),
    hairline: Color(0x1F1E1B16),
    pageShadow: Color(0x33000000),
    brightness: Brightness.light,
  );

  static const _ink = ThemeTokens(
    canvas: Color(0xFF121411),
    surface: Color(0xFF1B1E1A),
    ink: Color(0xFFECE7DC),
    muted: Color(0xFFA39C90),
    accent: Color(0xFFB7C9B0),
    hairline: Color(0x33ECE7DC),
    pageShadow: Color(0x66000000),
    brightness: Brightness.dark,
  );

  static const _sepia = ThemeTokens(
    canvas: Color(0xFFEFE2C8),
    surface: Color(0xFFF7EBD4),
    ink: Color(0xFF3B2A1A),
    muted: Color(0xFF7A6248),
    accent: Color(0xFF8A4B2F),
    hairline: Color(0x243B2A1A),
    pageShadow: Color(0x333B2A1A),
    brightness: Brightness.light,
  );

  static const _night = ThemeTokens(
    canvas: Color(0xFF0C1016),
    surface: Color(0xFF151B24),
    ink: Color(0xFFD7DDE6),
    muted: Color(0xFF8E99A8),
    accent: Color(0xFF8FB4D6),
    hairline: Color(0x33D7DDE6),
    pageShadow: Color(0x80000000),
    brightness: Brightness.dark,
  );

  static ThemeTokens _custom(AppSettings settings, bool dark) {
    final accent = Color(settings.customAccent);
    final canvas = Color(settings.customCanvas);
    if (!dark) {
      return ThemeTokens(
        canvas: canvas,
        surface: Color.lerp(canvas, Colors.white, 0.45)!,
        ink: const Color(0xFF1E1B16),
        muted: const Color(0xFF6F685C),
        accent: accent,
        hairline: const Color(0x1F1E1B16),
        pageShadow: const Color(0x33000000),
        brightness: Brightness.light,
      );
    }
    return ThemeTokens(
      canvas: Color.lerp(canvas, Colors.black, 0.82)!,
      surface: Color.lerp(canvas, Colors.black, 0.72)!,
      ink: const Color(0xFFECE7DC),
      muted: const Color(0xFFA39C90),
      accent: Color.lerp(accent, Colors.white, 0.25)!,
      hairline: const Color(0x33ECE7DC),
      pageShadow: const Color(0x66000000),
      brightness: Brightness.dark,
    );
  }
}
