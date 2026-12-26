import 'package:flutter_test/flutter_test.dart';
import 'package:study_pdf/core/models/app_settings.dart';
import 'package:study_pdf/core/models/reading_progress.dart';

void main() {
  test('settings round-trip through json', () {
    const settings = AppSettings(
      appearanceMode: AppearanceMode.dark,
      themePreset: ThemePreset.sepia,
      pageLayoutMode: PageLayoutMode.twoPage,
      pageFitMode: PageFitMode.page,
      readerPanMode: ReaderPanMode.vertical,
      homeLayout: HomeLayout.grid,
      keepScreenOn: false,
      textSelectionEnabled: true,
    );

    final restored = AppSettings.fromJson(settings.toJson());
    expect(restored.appearanceMode, AppearanceMode.dark);
    expect(restored.themePreset, ThemePreset.sepia);
    expect(restored.pageLayoutMode, PageLayoutMode.twoPage);
    expect(restored.pageFitMode, PageFitMode.page);
    expect(restored.readerPanMode, ReaderPanMode.vertical);
    expect(restored.homeLayout, HomeLayout.grid);
    expect(restored.keepScreenOn, isFalse);
    expect(restored.textSelectionEnabled, isTrue);
  });

  test('reader defaults are single page and fit width', () {
    final restored = AppSettings.fromJson({'scrollMode': 'horizontal'});

    expect(restored.pageLayoutMode, PageLayoutMode.single);
    expect(restored.pageFitMode, PageFitMode.width);
    expect(restored.readerPanMode, ReaderPanMode.free);
  });

  test('reading progress round-trip through json', () {
    const progress = ReadingProgress(
      page: 12,
      zoom: 1.4,
      zoomRatio: 1.8,
      offsetX: 20,
      offsetY: 480,
      pageOffsetX: -0.02,
      pageOffsetY: 0.45,
    );
    final restored = ReadingProgress.fromJson(progress.toJson());
    expect(restored.page, 12);
    expect(restored.zoom, 1.4);
    expect(restored.zoomRatio, 1.8);
    expect(restored.offsetY, 480);
    expect(restored.pageOffsetX, -0.02);
    expect(restored.pageOffsetY, 0.45);
  });

  test('legacy reading progress without zoomRatio still loads', () {
    final restored = ReadingProgress.fromJson({
      'page': 16,
      'zoom': 1.0,
      'offsetX': 120.0,
      'offsetY': 0.0,
    });
    expect(restored.page, 16);
    expect(restored.zoomRatio, 0);
    expect(restored.pageOffsetX, isNull);
    expect(restored.pageOffsetY, isNull);
  });
}
