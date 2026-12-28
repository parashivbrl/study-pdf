enum AppearanceMode { system, light, dark }

enum ThemePreset { paper, ink, sepia, night, custom }

enum PageLayoutMode { single, twoPage }

enum PageFitMode { width, page }

enum ReaderPanMode { free, aligned, vertical, horizontal }

enum HomeLayout { list, grid }

enum LibrarySort { recent, name, imported }

class AppSettings {
  const AppSettings({
    this.appearanceMode = AppearanceMode.system,
    this.themePreset = ThemePreset.paper,
    this.pageLayoutMode = PageLayoutMode.single,
    this.pageFitMode = PageFitMode.width,
    this.readerPanMode = ReaderPanMode.free,
    this.homeLayout = HomeLayout.list,
    this.librarySort = LibrarySort.recent,
    this.keepScreenOn = true,
    this.avoidNotch = false,
    this.textSelectionEnabled = false,
    this.customAccent = 0xFF3D5A4C,
    this.customCanvas = 0xFFF4F0E6,
    this.invertPagesInDarkMode = true,
  });

  final AppearanceMode appearanceMode;
  final ThemePreset themePreset;
  final PageLayoutMode pageLayoutMode;
  final PageFitMode pageFitMode;
  final ReaderPanMode readerPanMode;
  final HomeLayout homeLayout;
  final LibrarySort librarySort;
  final bool keepScreenOn;
  final bool avoidNotch;
  final bool textSelectionEnabled;
  final int customAccent;
  final int customCanvas;
  final bool invertPagesInDarkMode;

  AppSettings copyWith({
    AppearanceMode? appearanceMode,
    ThemePreset? themePreset,
    PageLayoutMode? pageLayoutMode,
    PageFitMode? pageFitMode,
    ReaderPanMode? readerPanMode,
    HomeLayout? homeLayout,
    LibrarySort? librarySort,
    bool? keepScreenOn,
    bool? avoidNotch,
    bool? textSelectionEnabled,
    int? customAccent,
    int? customCanvas,
    bool? invertPagesInDarkMode,
  }) {
    return AppSettings(
      appearanceMode: appearanceMode ?? this.appearanceMode,
      themePreset: themePreset ?? this.themePreset,
      pageLayoutMode: pageLayoutMode ?? this.pageLayoutMode,
      pageFitMode: pageFitMode ?? this.pageFitMode,
      readerPanMode: readerPanMode ?? this.readerPanMode,
      homeLayout: homeLayout ?? this.homeLayout,
      librarySort: librarySort ?? this.librarySort,
      keepScreenOn: keepScreenOn ?? this.keepScreenOn,
      avoidNotch: avoidNotch ?? this.avoidNotch,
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
    'pageLayoutMode': pageLayoutMode.name,
    'pageFitMode': pageFitMode.name,
    'readerPanMode': readerPanMode.name,
    'homeLayout': homeLayout.name,
    'librarySort': librarySort.name,
    'keepScreenOn': keepScreenOn,
    'avoidNotch': avoidNotch,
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
      pageLayoutMode: _enumByName(
        PageLayoutMode.values,
        json['pageLayoutMode'] as String?,
        PageLayoutMode.single,
      ),
      pageFitMode: _enumByName(
        PageFitMode.values,
        json['pageFitMode'] as String?,
        PageFitMode.width,
      ),
      readerPanMode: _enumByName(
        ReaderPanMode.values,
        json['readerPanMode'] as String?,
        ReaderPanMode.free,
      ),
      homeLayout: _enumByName(
        HomeLayout.values,
        json['homeLayout'] as String?,
        HomeLayout.list,
      ),
      librarySort: _enumByName(
        LibrarySort.values,
        json['librarySort'] as String?,
        LibrarySort.recent,
      ),
      keepScreenOn: json['keepScreenOn'] as bool? ?? true,
      avoidNotch: json['avoidNotch'] as bool? ?? false,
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
