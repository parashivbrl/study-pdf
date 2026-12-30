import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:study_pdf/app/app.dart';
import 'package:study_pdf/app/providers.dart';
import 'package:study_pdf/app/theme/app_theme.dart';
import 'package:study_pdf/app/theme/theme_tokens.dart';
import 'package:study_pdf/core/models/app_settings.dart';
import 'package:study_pdf/core/library/document_library.dart';
import 'package:study_pdf/core/models/library_document.dart';
import 'package:study_pdf/core/pdf/incoming_pdfs.dart';
import 'package:study_pdf/core/storage/json_store.dart';
import 'package:study_pdf/features/reader/reader_screen.dart';
import 'package:study_pdf/features/reader/reader_sheets.dart';

class _WidgetLibrary extends DocumentLibrary {
  _WidgetLibrary(super.store);

  @override
  Future<void> ensureThumbnail(LibraryDocument document) async {}

  @override
  Future<String> thumbnailPathFor(LibraryDocument document) async =>
      'missing-test-thumbnail.png';

  @override
  Future<String> pathFor(LibraryDocument document) async => File(
    'test${Platform.pathSeparator}fixtures'
    '${Platform.pathSeparator}reader_fixture.pdf',
  ).absolute.path;
}

class _IncomingLibrary extends _WidgetLibrary {
  _IncomingLibrary(super.store);

  final _imported = <String, LibraryDocument>{};

  @override
  Future<LibraryDocument> importPdf({
    required String sourcePath,
    required String originalName,
    List<int>? bytes,
  }) async => _imported[originalName] = LibraryDocument(
    id: originalName,
    title: originalName,
    fileName: originalName,
    byteLength: 0,
    importedAt: DateTime(2026),
    lastOpenedAt: DateTime(2026),
  );

  @override
  LibraryDocument? byId(String id) => _imported[id];

  // The reader stays on its loading screen; only navigation is under test.
  @override
  Future<String> pathFor(LibraryDocument document) =>
      Completer<String>().future;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a PDF from another app opens and replaces the open reader', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final temporary = Directory.systemTemp.createTempSync('incoming');
    final pending = <Map<String, String>>[];
    void queue(String name) {
      final file = File(
        '${temporary.path}${Platform.pathSeparator}$name'
        '${Platform.pathSeparator}$name.pdf',
      )..createSync(recursive: true);
      pending.add({'path': file.path, 'name': '$name.pdf'});
    }

    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const wakelock =
        'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle';
    messenger.setMockMessageHandler(
      wakelock,
      (_) async => const StandardMessageCodec().encodeMessage([null]),
    );
    addTearDown(() => messenger.setMockMessageHandler(wakelock, null));
    messenger.setMockMethodCallHandler(IncomingPdfs.channel, (call) async {
      final items = List.of(pending);
      pending.clear();
      return items;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(IncomingPdfs.channel, null);
      temporary.deleteSync(recursive: true);
    });
    queue('first');
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          documentLibraryProvider.overrideWithValue(
            _IncomingLibrary(JsonStore(prefs)),
          ),
        ],
        child: const StudyPdfApp(),
      ),
    );

    Future<void> waitForReader(String id) async {
      for (var i = 0; i < 100; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)),
        );
        await tester.pump(const Duration(milliseconds: 100));
        final readers = tester
            .widgetList<ReaderScreen>(find.byType(ReaderScreen))
            .toList();
        if (readers.length == 1 && readers.single.documentId == id) return;
      }
      fail('Reader for $id did not open');
    }

    await waitForReader('first.pdf');
    queue('second');
    await messenger.handlePlatformMessage(
      IncomingPdfs.channel.name,
      const StandardMethodCodec().encodeMethodCall(
        const MethodCall('available'),
      ),
      (_) {},
    );
    await waitForReader('second.pdf');
    expect(temporary.listSync(), isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('home screen shows the open action', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
        child: const StudyPdfApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Study PDF'), findsOneWidget);
    expect(find.byTooltip('Open PDF'), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsOneWidget);
    expect(find.byType(FilledButton), findsNothing);
  });

  testWidgets('library search, sort and rename work together', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final store = JsonStore(prefs);
    final documents = [
      LibraryDocument(
        id: 'b',
        title: 'Biology',
        fileName: 'b.pdf',
        byteLength: 10,
        importedAt: DateTime(2026, 1, 1),
        lastOpenedAt: DateTime(2026, 1, 2),
        pageCount: 20,
        lastPage: 5,
      ),
      LibraryDocument(
        id: 'a',
        title: 'Algebra',
        fileName: 'a.pdf',
        byteLength: 20,
        importedAt: DateTime(2026, 1, 2),
        lastOpenedAt: DateTime(2026, 1, 1),
      ),
    ];
    await store.writeMapList('library.documents', [
      for (final document in documents) document.toJson(),
    ]);
    final library = _WidgetLibrary(store);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          documentLibraryProvider.overrideWithValue(library),
        ],
        child: const StudyPdfApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('25%'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Biology')).dy,
      lessThan(tester.getTopLeft(find.text('Algebra')).dy),
    );
    await tester.tap(find.byTooltip('Sort library'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Name'));
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.text('Algebra')).dy,
      lessThan(tester.getTopLeft(find.text('Biology')).dy),
    );
    expect(prefs.getString('app.settings'), contains('"librarySort":"name"'));
    await tester.enterText(find.byType(TextField), 'bio');
    await tester.pumpAndSettle();
    expect(find.text('Algebra'), findsNothing);
    expect(find.text('Biology'), findsOneWidget);
    await tester.tap(find.byTooltip('PDF options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rename'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), '  New Biology  ');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('New Biology'), findsOneWidget);
    expect(library.byId('b')?.originalTitle, 'Biology');
    await tester.enterText(find.byType(TextField).first, 'not found');
    await tester.pumpAndSettle();
    expect(find.text('No PDFs match your search.'), findsOneWidget);
  });

  testWidgets('sharing supplies a named copy and cleans it up', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final store = JsonStore(prefs);
    final document = LibraryDocument(
      id: 'a',
      title: 'Biology',
      fileName: 'a.pdf',
      byteLength: 10,
      importedAt: DateTime(2026),
      lastOpenedAt: DateTime(2026),
    );
    await store.writeMapList('library.documents', [document.toJson()]);
    const pathChannel = MethodChannel('plugins.flutter.io/path_provider');
    const shareChannel = MethodChannel('dev.fluttercommunity.plus/share');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      pathChannel,
      (call) async => Directory.systemTemp.path,
    );
    String? sharedPath;
    var fileExistedWhenShared = false;
    messenger.setMockMethodCallHandler(shareChannel, (call) async {
      final arguments = Map<String, dynamic>.from(call.arguments as Map);
      final path = (arguments['paths'] as List).single as String;
      fileExistedWhenShared = File(path).existsSync();
      sharedPath = path;
      return '';
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(pathChannel, null);
      messenger.setMockMethodCallHandler(shareChannel, null);
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          documentLibraryProvider.overrideWithValue(_WidgetLibrary(store)),
        ],
        child: const StudyPdfApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('PDF options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Share'));
    String? shareError;
    for (var i = 0; i < 100 && sharedPath == null; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      await tester.pump(const Duration(milliseconds: 50));
      final errors = find.textContaining('Could not share');
      if (errors.evaluate().isNotEmpty) {
        shareError = tester.widget<Text>(errors.first).data;
        break;
      }
    }
    expect(
      sharedPath,
      isNotNull,
      reason:
          shareError ??
          tester
              .widgetList<Text>(find.byType(Text))
              .map((text) => text.data)
              .join(' | '),
    );
    expect(sharedPath, endsWith('${Platform.pathSeparator}Biology.pdf'));
    expect(fileExistedWhenShared, isTrue);
    for (var i = 0; i < 100 && File(sharedPath!).existsSync(); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(File(sharedPath!).existsSync(), isFalse);
  });

  testWidgets('preferences expose reading and appearance controls', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
        child: const StudyPdfApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();

    expect(find.text('Preferences'), findsOneWidget);
    expect(find.text('Mode'), findsOneWidget);
    expect(find.text('Theme'), findsOneWidget);
    expect(find.text('Page layout'), findsOneWidget);
    expect(find.text('Page fit'), findsOneWidget);
    expect(find.text('Single page'), findsOneWidget);
    expect(find.text('Fit width'), findsOneWidget);
    expect(find.text('Keep screen on'), findsOneWidget);
    expect(find.text('Text selection'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Home layout'), 200);
    expect(find.text('Home layout'), findsOneWidget);
  });

  testWidgets('reading Focus guide explains iOS setup without a fake toggle', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
        child: const StudyPdfApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Set up reading Focus'), 200);
    await tester.ensureVisible(find.text('Set up reading Focus'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Set up reading Focus'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Add Schedule > App > Study PDF'),
      findsOneWidget,
    );
    expect(find.textContaining('cannot turn Focus on'), findsOneWidget);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('custom theme colors have accessible names', (tester) async {
    final semantics = tester.ensureSemantics();
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
        child: const StudyPdfApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Custom'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.bySemanticsLabel('Accent: Forest green'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Canvas'), 150);
    expect(find.bySemanticsLabel('Canvas: Forest green'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('reader view options persist the chosen defaults', (
    tester,
  ) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showReaderViewOptionsSheet(context: context),
                child: const Text('Open view options'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open view options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Two pages'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fit page'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Vertical'),
      200,
      scrollable: find
          .descendant(
            of: find.byType(SingleChildScrollView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.tap(find.text('Vertical'));
    await tester.pumpAndSettle();

    expect(
      prefs.getString('app.settings'),
      contains('"pageLayoutMode":"twoPage"'),
    );
    expect(prefs.getString('app.settings'), contains('"pageFitMode":"page"'));
    expect(
      prefs.getString('app.settings'),
      contains('"readerPanMode":"vertical"'),
    );
    tester.view.physicalSize = const Size(844, 390);
    tester.view.devicePixelRatio = 1;
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.text('Auto'));
    await tester.tap(find.text('Auto'));
    await tester.pumpAndSettle();
    expect(
      prefs.getString('app.settings'),
      contains('"readerPanMode":"aligned"'),
    );
  });

  testWidgets('view options fit on a phone without scrolling', (tester) async {
    tester.view.physicalSize = const Size(844, 390);
    tester.view.devicePixelRatio = 1;
    tester.view.viewPadding = const FakeViewPadding(
      left: 59,
      right: 59,
      bottom: 21,
    );
    tester.view.padding = const FakeViewPadding(
      left: 59,
      right: 59,
      bottom: 21,
    );
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewPadding);
    addTearDown(tester.view.resetPadding);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final theme = AppTheme.fromTokens(
      ThemeTokens.resolve(
        settings: const AppSettings(),
        platformBrightness: Brightness.light,
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
        child: MaterialApp(
          theme: theme,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showReaderViewOptionsSheet(context: context),
                child: const Text('Open view options'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open view options'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(
      tester.getSize(find.byType(BottomSheet)).height,
      lessThanOrEqualTo(300),
      reason: 'sheet size: ${tester.getSize(find.byType(BottomSheet))}',
    );
    for (final label in ['Single page', 'Fit page', 'Horizontal']) {
      expect(find.text(label).hitTestable(), findsOneWidget);
    }
    await tester.tap(find.text('Horizontal'));
    await tester.pumpAndSettle();
    expect(
      prefs.getString('app.settings'),
      contains('"readerPanMode":"horizontal"'),
    );

    tester.view.physicalSize = const Size(390, 844);
    tester.view.viewPadding = const FakeViewPadding(top: 47, bottom: 34);
    tester.view.padding = const FakeViewPadding(top: 47, bottom: 34);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(
      tester.getSize(find.byType(BottomSheet)).height,
      lessThanOrEqualTo(430),
    );
    for (final label in ['Single page', 'Fit page', 'Horizontal']) {
      expect(find.text(label).hitTestable(), findsOneWidget);
    }
  });

  testWidgets('page jump accepts a number and rejects invalid entries', (
    tester,
  ) async {
    int? selectedPage;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                selectedPage = await showJumpToPageDialog(
                  context: context,
                  pageCount: 100,
                  currentPage: 3,
                );
              },
              child: const Text('Open jump'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open jump'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), '101');
    await tester.tap(find.text('Go'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a page from 1 to 100'), findsOneWidget);
    expect(selectedPage, isNull);

    await tester.enterText(find.byType(TextFormField), '40');
    await tester.tap(find.text('Go'));
    await tester.pumpAndSettle();
    expect(selectedPage, 40);
  });

  testWidgets('incorrect PDF password is explained and can be cancelled', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () =>
                  showPdfPasswordDialog(context, incorrectPassword: true),
              child: const Text('Open password prompt'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open password prompt'));
    await tester.pumpAndSettle();
    expect(find.text('Incorrect password. Try again.'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('page input remains full height when the keyboard appears', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    final theme = AppTheme.fromTokens(
      ThemeTokens.resolve(
        settings: const AppSettings(),
        platformBrightness: Brightness.light,
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showJumpToPageDialog(
                context: context,
                pageCount: 100,
                currentPage: 3,
              ),
              child: const Text('Open jump'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open jump'));
    await tester.pumpAndSettle();
    final field = find.byType(TextFormField);
    final originalHeight = tester.getSize(field).height;
    tester.view.viewInsets = const FakeViewPadding(bottom: 340);
    await tester.pumpAndSettle();
    await tester.enterText(field, '40');
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(tester.getSize(field).height, closeTo(originalHeight, 0.1));
    final fieldRect = tester.getRect(field);
    final textRect = tester.getRect(find.byType(EditableText));
    expect(fieldRect.contains(textRect.topLeft), isTrue);
    expect(fieldRect.contains(textRect.bottomRight), isTrue);
    expect(find.text('Go'), findsOneWidget);

    tester.view.physicalSize = const Size(844, 390);
    tester.view.viewInsets = const FakeViewPadding(bottom: 200);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(tester.getSize(field).height, closeTo(originalHeight, 0.1));
    await tester.ensureVisible(find.text('Go'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Go'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
  });
}
