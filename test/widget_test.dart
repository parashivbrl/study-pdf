import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:study_pdf/app/app.dart';
import 'package:study_pdf/app/providers.dart';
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

    expect(
      prefs.getString('app.settings'),
      contains('"pageLayoutMode":"twoPage"'),
    );
    expect(prefs.getString('app.settings'), contains('"pageFitMode":"page"'));
  });
}
