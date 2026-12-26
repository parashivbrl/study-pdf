import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/home/home_screen.dart';
import 'providers.dart';
import 'theme/app_theme.dart';
import 'theme/theme_tokens.dart';

class StudyPdfApp extends ConsumerStatefulWidget {
  const StudyPdfApp({super.key});

  @override
  ConsumerState<StudyPdfApp> createState() => _StudyPdfAppState();
}

class _StudyPdfAppState extends ConsumerState<StudyPdfApp>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangePlatformBrightness() {
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final platformBrightness =
        WidgetsBinding.instance.platformDispatcher.platformBrightness;
    final tokens = ThemeTokens.resolve(
      settings: settings,
      platformBrightness: platformBrightness,
    );

    return MaterialApp(
      title: 'Study PDF',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.fromTokens(tokens),
      home: const HomeScreen(),
    );
  }
}
