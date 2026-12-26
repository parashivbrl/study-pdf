enum AppearanceMode { system, light, dark }

enum ThemePreset { paper, ink, sepia, night, custom }

enum ScrollMode { vertical, horizontal, followOrientation }

enum HomeLayout { list, grid }

class AppSettings {
  const AppSettings({
    this.appearanceMode = AppearanceMode.system,
    this.themePreset = ThemePreset.paper,
    this.scrollMode = ScrollMode.vertical,
    this.homeLayout = HomeLayout.list,
    this.keepScreenOn = true,
    this.textSelectionEnabled = false,
    this.customAccent = 0xFF3D5A4C,
    this.customCanvas = 0xFFF4F0E6,
    this.invertPagesInDarkMode = true,
  });

  final AppearanceMode appearanceMode;
  final ThemePreset themePreset;
  final ScrollMode scrollMode;
  final HomeLayout homeLayout;
  final bool keepScreenOn;
  final bool textSelectionEnabled;
  final int customAccent;
  final int customCanvas;
  final bool invertPagesInDarkMode;

  AppSettings copyWith({
    AppearanceMode? appearanceMode,
    ThemePreset? themePreset,
    ScrollMode? scrollMode,
    HomeLayout? homeLayout,
    bool? keepScreenOn,
    bool? textSelectionEnabled,
    int? customAccent,
    int? customCanvas,
    bool? invertPagesInDarkMode,
  }) {
    return AppSettings(
      appearanceMode: appearanceMode ?? this.appearanceMode,
      themePreset: themePreset ?? this.themePreset,
      scrollMode: scrollMode ?? this.scrollMode,
      homeLayout: homeLayout ?? this.homeLayout,
      keepScreenOn: keepScreenOn ?? this.keepScreenOn,
      textSelectionEnabled: textSelectionEnabled ?? this.textSelectionEnabled,
      customAccent: customAccent ?? this.customAccent,
      customCanvas: customCanvas ?? this.customCanvas,
      invertPagesInDarkMode:
          invertPagesInDarkMode ?? this.invertPagesInDarkMode,
    );
  }

  Map<String, Object?> toJson() => {
    'appearanceMode': appearanceMode.name,
    'themePreset': themePreset.name,
    'scrollMode': scrollMode.name,
    'homeLayout': homeLayout.name,
    'keepScreenOn': keepScreenOn,
    'textSelectionEnabled': textSelectionEnabled,
    'customAccent': customAccent,
    'customCanvas': customCanvas,
    'invertPagesInDarkMode': invertPagesInDarkMode,
  };

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    return AppSettings(
      appearanceMode: _enumByName(
        AppearanceMode.values,
        json['appearanceMode'] as String?,
        AppearanceMode.system,
      ),
      themePreset: _enumByName(
        ThemePreset.values,
        json['themePreset'] as String?,
        ThemePreset.paper,
      ),
      scrollMode: _enumByName(
        ScrollMode.values,
        json['scrollMode'] as String?,
        ScrollMode.vertical,
      ),
      homeLayout: _enumByName(
        HomeLayout.values,
        json['homeLayout'] as String?,
        HomeLayout.list,
      ),
      keepScreenOn: json['keepScreenOn'] as bool? ?? true,
      textSelectionEnabled: json['textSelectionEnabled'] as bool? ?? false,
      customAccent: json['customAccent'] as int? ?? 0xFF3D5A4C,
      customCanvas: json['customCanvas'] as int? ?? 0xFFF4F0E6,
      invertPagesInDarkMode: json['invertPagesInDarkMode'] as bool? ?? true,
    );
  }
}

T _enumByName<T extends Enum>(List<T> values, String? name, T fallback) {
  if (name == null) return fallback;
  for (final value in values) {
    if (value.name == name) return value;
  }
  return fallback;
}
