import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:study_pdf/app/providers.dart';
import 'package:study_pdf/core/library/document_library.dart';
import 'package:study_pdf/core/models/library_document.dart';
import 'package:study_pdf/core/models/app_settings.dart';
import 'package:study_pdf/core/storage/json_store.dart';
import 'package:study_pdf/features/reader/reader_screen.dart';

class _TestLibrary extends DocumentLibrary {
  _TestLibrary(super.store, this.file, this.document);

  final File file;
  final LibraryDocument document;

  @override
  Future<String> pathFor(LibraryDocument document) async => file.path;

  @override
  Future<void> ensureThumbnail(LibraryDocument document) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('jump survives keyboard resize and reading position restores', (
    tester,
  ) async {
    pdfrxInitialize();
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);

    const channel =
        'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle';
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler(
          channel,
          (_) async => const StandardMessageCodec().encodeMessage([null]),
        );
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMessageHandler(channel, null),
    );

    final file = File(
      'test${Platform.pathSeparator}fixtures'
      '${Platform.pathSeparator}reader_fixture.pdf',
    );
    final now = DateTime(2026);
    final document = LibraryDocument(
      id: 'test',
      title: 'Test PDF',
      fileName: 'test.pdf',
      byteLength: file.lengthSync(),
      importedAt: now,
      lastOpenedAt: now,
    );
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await JsonStore(prefs)
        .writeMapList('library.documents', [document.toJson()]);
    final library = _TestLibrary(JsonStore(prefs), file, document);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          documentLibraryProvider.overrideWithValue(library),
        ],
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.push<void>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const ReaderScreen(documentId: 'test'),
                  ),
                ),
                child: const Text('Open reader'),
              ),
            ),
          ),
        ),
      ),
    );

    Future<PdfViewerController> waitForViewer() async {
      for (var i = 0; i < 100; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)),
        );
        await tester.pump(const Duration(milliseconds: 50));
        final viewer = find.byType(PdfViewer);
        if (viewer.evaluate().isNotEmpty) {
          final controller = tester.widget<PdfViewer>(viewer).controller!;
          if (controller.isReady) {
            await tester.pump(const Duration(milliseconds: 100));
            return controller;
          }
        }
      }
      fail('PDF viewer did not become ready');
    }

    await tester.tap(find.text('Open reader'));
    var controller = await waitForViewer();
    await tester.tapAt(const Offset(195, 400));
    await tester.pump(const Duration(milliseconds: 500));
    final selectionOff = find.byTooltip('Turn text selection on');
    expect(
      tester
          .widget<IconButton>(
            find
                .ancestor(of: selectionOff, matching: find.byType(IconButton))
                .first,
          )
          .isSelected,
      isFalse,
    );
    await tester.tap(selectionOff);
    await tester.pump(const Duration(milliseconds: 200));
    final selectionOn = find.byTooltip('Turn text selection off');
    expect(
      tester
          .widget<IconButton>(
            find
                .ancestor(of: selectionOn, matching: find.byType(IconButton))
                .first,
          )
          .isSelected,
      isTrue,
    );
    expect(find.text('Text on'), findsNothing);
    expect(find.text('Text off'), findsNothing);

    await tester.tap(find.byTooltip('Lock controls'));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tapAt(const Offset(195, 400));
    await tester.pump(const Duration(milliseconds: 500));
    final unlock = find.byTooltip('Unlock reader controls');
    expect(unlock, findsOneWidget);
    final unlockPosition = tester.getCenter(unlock);
    expect(unlockPosition.dx, greaterThan(300));
    expect(unlockPosition.dy, lessThan(100));
    await tester.tap(unlock);
    await tester.pump(const Duration(milliseconds: 200));

    await tester.tap(find.text('1 / 4'));
    await tester.pump(const Duration(milliseconds: 300));
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.enterText(find.byType(TextFormField), '3');
    await tester.tap(find.text('Go'));
    tester.view.resetViewInsets();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(controller.pageNumber, 3);

    await tester.tap(find.byTooltip('Bookmarks'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bookmark page 3'));
    await tester.pumpAndSettle();
    expect(library.byId('test')?.bookmarks, [3]);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    await controller.setZoom(
      controller.visibleRect.center,
      controller.coverScale * 1.5,
      duration: Duration.zero,
    );
    await tester.drag(find.byType(PdfViewer), const Offset(0, -180));
    await tester.pump(const Duration(seconds: 1));
    final page = controller.pageNumber!;
    final zoomRatio = controller.currentZoom / controller.coverScale;
    final pageRect = controller.layout.pageLayouts[page - 1];
    final relativeY =
        (controller.visibleRect.top - pageRect.top) / pageRect.height;

    await tester.tap(find.byTooltip('Back').first);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(PdfViewer), findsNothing);
    expect(library.progressFor('test')?.page, page);

    await tester.tap(find.text('Open reader'));
    controller = await waitForViewer();
    expect(controller.pageNumber, page);
    expect(
      controller.currentZoom / controller.coverScale,
      closeTo(zoomRatio, 0.02),
    );
    final restoredRect = controller.layout.pageLayouts[page - 1];
    final restoredY =
        (controller.visibleRect.top - restoredRect.top) / restoredRect.height;
    expect(restoredY, closeTo(relativeY, 0.02));
    await tester.tapAt(const Offset(195, 400));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byTooltip('Turn text selection off'), findsOneWidget);
    await tester.tap(find.byTooltip('Bookmarks'));
    await tester.pumpAndSettle();
    expect(find.text('Page 3'), findsOneWidget);
    await tester.tap(find.byTooltip('Remove bookmark for page 3'));
    await tester.pumpAndSettle();
    expect(library.byId('test')?.bookmarks, isEmpty);
    await tester.tap(find.text('Bookmark page 3'));
    await tester.pumpAndSettle();
    expect(library.byId('test')?.bookmarks, [3]);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Turn text selection off'));
    await tester.pump(const Duration(milliseconds: 200));
    final container = ProviderScope.containerOf(
      tester.element(find.byType(ReaderScreen)),
    );
    final rect = controller.layout.pageLayouts[1];
    Future<Offset> dragInMode(ReaderPanMode mode, Offset drag) async {
      await container
          .read(settingsProvider.notifier)
          .patch((settings) => settings.copyWith(readerPanMode: mode));
      await tester.pump();
      await controller.goToPosition(
        documentOffset: Offset(rect.left + rect.width * 0.2, rect.top + 100),
        zoom: controller.coverScale * 2,
      );
      await tester.pump();
      final before = controller.visibleRect.topLeft;
      await tester.timedDragFrom(
        const Offset(195, 400),
        drag,
        const Duration(milliseconds: 400),
      );
      await tester.pump(const Duration(milliseconds: 500));
      return controller.visibleRect.topLeft - before;
    }

    final vertical = await dragInMode(
      ReaderPanMode.vertical,
      const Offset(-90, -120),
    );
    expect(vertical.dx.abs(), lessThan(1));
    expect(vertical.dy, greaterThan(20));
    final horizontal = await dragInMode(
      ReaderPanMode.horizontal,
      const Offset(-90, -120),
    );
    expect(horizontal.dx, greaterThan(20));
    expect(horizontal.dy.abs(), lessThan(1));
    final aligned = await dragInMode(
      ReaderPanMode.aligned,
      const Offset(-30, -120),
    );
    expect(aligned.dx.abs(), lessThan(1));
    expect(aligned.dy, greaterThan(20));
    final free = await dragInMode(ReaderPanMode.free, const Offset(-90, -120));
    expect(free.dx, greaterThan(20));
    expect(free.dy, greaterThan(20));

    tester.view.physicalSize = const Size(844, 390);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(controller.pageNumber, 2);
    expect(
      (tester.getCenter(find.byTooltip('Lock controls')).dx -
              tester.getCenter(find.byTooltip('Turn text selection on')).dx)
          .abs(),
      lessThan(12),
    );

    await tester.tap(find.byTooltip('Rotate PDF (0 degrees)'));
    for (var i = 0; i < 100 && library.byId('test')?.rotation != 1; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(library.byId('test')?.rotation, 1);
    expect(
      controller.document.pages.first.rotation,
      PdfPageRotation.clockwise90,
    );
    await tester.tap(find.byTooltip('Back').first);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(PdfViewer), findsNothing);
    await tester.tap(find.text('Open reader'));
    controller = await waitForViewer();
    for (
      var i = 0;
      i < 100 &&
          controller.document.pages.first.rotation !=
              PdfPageRotation.clockwise90;
      i++
    ) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(
      controller.document.pages.first.rotation,
      PdfPageRotation.clockwise90,
    );
    expect(library.byId('test')?.bookmarks, [3]);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('search matches can be navigated from the reader', (
    tester,
  ) async {
    pdfrxInitialize();
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    const channel =
        'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle';
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler(
          channel,
          (_) async => const StandardMessageCodec().encodeMessage([null]),
        );
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMessageHandler(channel, null),
    );
    final file = File(
      'test${Platform.pathSeparator}fixtures'
      '${Platform.pathSeparator}reader_search_fixture.pdf',
    );
    final now = DateTime(2026);
    final document = LibraryDocument(
      id: 'search',
      title: 'Search PDF',
      fileName: 'search.pdf',
      byteLength: file.lengthSync(),
      importedAt: now,
      lastOpenedAt: now,
    );
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await JsonStore(prefs)
        .writeMapList('library.documents', [document.toJson()]);
    final library = _TestLibrary(JsonStore(prefs), file, document);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          documentLibraryProvider.overrideWithValue(library),
        ],
        child: const MaterialApp(home: ReaderScreen(documentId: 'search')),
      ),
    );
    for (var i = 0; i < 100; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      await tester.pump(const Duration(milliseconds: 50));
      final viewer = find.byType(PdfViewer);
      if (viewer.evaluate().isNotEmpty &&
          tester.widget<PdfViewer>(viewer).controller!.isReady) {
        break;
      }
    }
    final controller = tester
        .widget<PdfViewer>(find.byType(PdfViewer))
        .controller!;
    expect(controller.isReady, isTrue);
    await tester.tapAt(const Offset(195, 400));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.byTooltip('Search'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Common');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    for (var i = 0; i < 100 && find.text('Page 3').evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('Page 3'), findsOneWidget);
    await tester.tap(find.text('Page 1'));
    await tester.pumpAndSettle();
    expect(find.text('Match 1 of 3'), findsOneWidget);
    final searcher = tester
        .widgetList<ListenableBuilder>(find.byType(ListenableBuilder))
        .map((builder) => builder.listenable)
        .whereType<PdfTextSearcher>()
        .single;
    void expectMatchCentered() {
      final match = searcher.matches[searcher.currentIndex!];
      final center = controller
          .calcRectForRectInsidePage(
            pageNumber: match.pageNumber,
            rect: match.bounds,
          )
          .center;
      expect(controller.visibleRect.center.dy, closeTo(center.dy, 1));
    }

    // The first match is near the top of the document.
    expectMatchCentered();
    await tester.tap(find.byTooltip('Next search match'));
    for (
      var i = 0;
      i < 100 && find.text('Match 2 of 3').evaluate().isEmpty;
      i++
    ) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('Match 2 of 3'), findsOneWidget);
    await tester.tap(find.byTooltip('Next search match'));
    for (var i = 0; i < 100 && controller.pageNumber != 2; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('Match 3 of 3'), findsOneWidget);
    await tester.pumpAndSettle();
    expectMatchCentered();
    expect(
      controller.visibleRect.bottom,
      greaterThan(controller.layout.pageLayouts[2].top),
    );
    await tester.tap(find.byTooltip('Previous search match'));
    await tester.pumpAndSettle();
    expect(find.text('Match 2 of 3'), findsOneWidget);
    expectMatchCentered();
    await tester.tap(find.byTooltip('Close search'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Next search match'), findsNothing);
    // Closing search removes the extra scroll room again.
    expect(controller.visibleRect.top, greaterThanOrEqualTo(-0.5));
    await tester.tap(find.byTooltip('Search'));
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(844, 390);
    tester.view.viewInsets = const FakeViewPadding(bottom: 200);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    tester.view.resetViewInsets();
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byTooltip('Bookmarks').hitTestable(), findsOneWidget);
    expect(
      find.byTooltip('Rotate PDF (0 degrees)').hitTestable(),
      findsOneWidget,
    );
    tester.platformDispatcher.clearTextScaleFactorTestValue();
    addTearDown(tester.view.resetViewPadding);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(ReaderScreen)),
    );
    tester.view.viewPadding = const FakeViewPadding(
      left: 59,
      right: 59,
      bottom: 21,
    );
    await container
        .read(settingsProvider.notifier)
        .patch((settings) => settings.copyWith(avoidNotch: true));
    await tester.pumpAndSettle();
    expect(
      tester.getRect(find.byType(PdfViewer)),
      const Rect.fromLTWH(59, 0, 726, 390),
    );
    expect(
      tester.widget<PdfViewer>(find.byType(PdfViewer)).controller,
      same(controller),
    );
    expect(prefs.getString('app.settings'), contains('"avoidNotch":true'));
    tester.view.physicalSize = const Size(390, 844);
    tester.view.viewPadding = const FakeViewPadding(top: 47, bottom: 34);
    await tester.pumpAndSettle();
    expect(
      tester.getRect(find.byType(PdfViewer)),
      const Rect.fromLTWH(0, 47, 390, 797),
    );
    await container
        .read(settingsProvider.notifier)
        .patch((settings) => settings.copyWith(avoidNotch: false));
    await tester.pumpAndSettle();
    expect(
      tester.getRect(find.byType(PdfViewer)),
      const Rect.fromLTWH(0, 0, 390, 844),
    );
    tester.view.physicalSize = const Size(844, 390);
    tester.view.resetViewPadding();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Rotate PDF (0 degrees)'));
    for (var i = 0; i < 100 && library.byId('search')?.rotation != 1; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(library.byId('search')?.rotation, 1);
    await tester.tap(find.byTooltip('Search'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Common');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    for (
      var i = 0;
      i < 100 && find.text('Match 1 of 3').evaluate().isEmpty;
      i++
    ) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('Match 1 of 3'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('page links jump and web links ask before opening', (
    tester,
  ) async {
    pdfrxInitialize();
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const channel =
        'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle';
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler(
          channel,
          (_) async => const StandardMessageCodec().encodeMessage([null]),
        );
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMessageHandler(channel, null),
    );
    final file = File(
      'test${Platform.pathSeparator}fixtures'
      '${Platform.pathSeparator}reader_links_fixture.pdf',
    );
    final now = DateTime(2026);
    final document = LibraryDocument(
      id: 'links',
      title: 'Links PDF',
      fileName: 'links.pdf',
      byteLength: file.lengthSync(),
      importedAt: now,
      lastOpenedAt: now,
    );
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await JsonStore(prefs)
        .writeMapList('library.documents', [document.toJson()]);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          documentLibraryProvider.overrideWithValue(
            _TestLibrary(JsonStore(prefs), file, document),
          ),
        ],
        child: const MaterialApp(home: ReaderScreen(documentId: 'links')),
      ),
    );
    Future<void> settle() async {
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    await settle();
    final controller = tester
        .widget<PdfViewer>(find.byType(PdfViewer))
        .controller!;
    expect(controller.isReady, isTrue);
    Offset onFirstPage(double fraction) {
      final page = controller.layout.pageLayouts.first;
      return controller.documentToGlobal(
        Offset(page.center.dx, page.top + page.height * fraction),
      )!;
    }

    await tester.tapAt(onFirstPage(0.9));
    await settle();
    expect(find.text('Open link?'), findsOneWidget);
    expect(find.text('https://example.com/notes'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await settle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(controller.pageNumber, 1);

    await tester.tapAt(onFirstPage(0.15));
    await settle();
    expect(controller.pageNumber, 2);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  });
}
