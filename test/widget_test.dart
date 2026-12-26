import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:study_pdf/app/app.dart';
import 'package:study_pdf/app/providers.dart';
import 'package:study_pdf/app/theme/app_theme.dart';
import 'package:study_pdf/app/theme/theme_tokens.dart';
import 'package:study_pdf/core/models/app_settings.dart';
import 'package:study_pdf/features/reader/reader_sheets.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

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
    expect(find.text('Open PDF'), findsOneWidget);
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
