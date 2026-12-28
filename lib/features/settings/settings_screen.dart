import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../app/theme/app_metrics.dart';
import '../../app/theme/theme_tokens.dart';
import '../../core/models/app_settings.dart';
import '../../shared/widgets/app_page.dart';
import '../../shared/widgets/quiet_icon_button.dart';
import '../../shared/widgets/segmented_control.dart';
import '../../shared/widgets/settings_group.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);

    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: AppPage(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppMetrics.pageInset - AppMetrics.iconOpticalInset,
                  AppMetrics.tightGap,
                  AppMetrics.pageInset,
                  AppMetrics.tightGap,
                ),
                child: Row(
                  children: [
                    QuietIconButton(
                      tooltip: 'Back',
                      icon: Icons.arrow_back_rounded,
                      onPressed: () => Navigator.pop(context),
                    ),
                    const SizedBox(width: 4),
                    Text('Preferences', style: theme.textTheme.headlineSmall),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(
                    AppMetrics.pageInset,
                    AppMetrics.tightGap,
                    AppMetrics.pageInset,
                    AppMetrics.pageBottom,
                  ),
                  children: [
                    SettingsGroup(
                      title: 'Appearance',
                      children: [
                        SettingsRow(
                          label: 'Mode',
                          child: SegmentedControl<AppearanceMode>(
                            value: settings.appearanceMode,
                            values: AppearanceMode.values,
                            labelOf: (value) => switch (value) {
                              AppearanceMode.system => 'System',
                              AppearanceMode.light => 'Light',
                              AppearanceMode.dark => 'Dark',
                            },
                            onChanged: (value) => notifier.patch(
                              (current) =>
                                  current.copyWith(appearanceMode: value),
                            ),
                          ),
                        ),
                        SettingsRow(
                          label: 'Theme',
                          child: _ThemePicker(
                            value: settings.themePreset,
                            settings: settings,
                            onChanged: (value) => notifier.patch(
                              (current) => current.copyWith(themePreset: value),
                            ),
                          ),
                        ),
                        if (settings.themePreset == ThemePreset.custom) ...[
                          SettingsRow(
                            label: 'Accent',
                            child: _SwatchRow(
                              label: 'Accent',
                              color: Color(settings.customAccent),
                              onPick: (color) => notifier.patch(
                                (current) => current.copyWith(
                                  customAccent: color.toARGB32(),
                                ),
                              ),
                            ),
                          ),
                          SettingsRow(
                            label: 'Canvas',
                            child: _SwatchRow(
                              label: 'Canvas',
                              color: Color(settings.customCanvas),
                              onPick: (color) => notifier.patch(
                                (current) => current.copyWith(
                                  customCanvas: color.toARGB32(),
                                ),
                              ),
                            ),
                          ),
                        ],
                        SettingsRow(
                          label: 'Invert pages in dark mode',
                          trailing: Switch(
                            value: settings.invertPagesInDarkMode,
                            onChanged: (value) => notifier.patch(
                              (current) => current.copyWith(
                                invertPagesInDarkMode: value,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    SettingsGroup(
                      title: 'Reading',
                      children: [
                        SettingsRow(
                          label: 'Page layout',
                          child: SegmentedControl<PageLayoutMode>(
                            value: settings.pageLayoutMode,
                            values: PageLayoutMode.values,
                            labelOf: (value) => switch (value) {
                              PageLayoutMode.single => 'Single page',
                              PageLayoutMode.twoPage => 'Two pages',
                            },
                            onChanged: (value) => notifier.patch(
                              (current) =>
                                  current.copyWith(pageLayoutMode: value),
                            ),
                          ),
                        ),
                        SettingsRow(
                          label: 'Page fit',
                          child: SegmentedControl<PageFitMode>(
                            value: settings.pageFitMode,
                            values: PageFitMode.values,
                            labelOf: (value) => switch (value) {
                              PageFitMode.width => 'Fit width',
                              PageFitMode.page => 'Fit page',
                            },
                            onChanged: (value) => notifier.patch(
                              (current) => current.copyWith(pageFitMode: value),
                            ),
                          ),
                        ),
                        SettingsRow(
                          label: 'Avoid notch',
                          subtitle: 'Keep pages clear of the notch. Status bar stays hidden.',
                          trailing: Switch(
                            value: settings.avoidNotch,
                            onChanged: (value) => notifier.patch(
                              (current) => current.copyWith(avoidNotch: value),
                            ),
                          ),
                        ),
                        SettingsRow(
                          label: 'Keep screen on',
                          subtitle: 'While a PDF is open',
                          trailing: Switch(
                            value: settings.keepScreenOn,
                            onChanged: (value) => notifier.patch(
                              (current) =>
                                  current.copyWith(keepScreenOn: value),
                            ),
                          ),
                        ),
                        SettingsRow(
                          label: 'Text selection',
                          subtitle: 'Off by default',
                          trailing: Switch(
                            value: settings.textSelectionEnabled,
                            onChanged: (value) => notifier.patch(
                              (current) =>
                                  current.copyWith(textSelectionEnabled: value),
                            ),
                          ),
                        ),
                      ],
                    ),
                    SettingsGroup(
                      title: 'Distraction-free reading',
                      children: [
                        SettingsRow(
                          label: 'Silence notifications with Focus',
                          subtitle: 'Set up iPhone Focus to activate when Study PDF opens. iOS controls notification silencing.',
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton.icon(
                              onPressed: () => _showFocusGuide(context),
                              icon: const Icon(
                                Icons.do_not_disturb_on_outlined,
                              ),
                              label: const Text('Set up reading Focus'),
                            ),
                          ),
                        ),
                      ],
                    ),
                    SettingsGroup(
                      title: 'Library',
                      children: [
                        SettingsRow(
                          label: 'Home layout',
                          child: SegmentedControl<HomeLayout>(
                            value: settings.homeLayout,
                            values: HomeLayout.values,
                            labelOf: (value) => switch (value) {
                              HomeLayout.list => 'List',
                              HomeLayout.grid => 'Grid',
                            },
                            onChanged: (value) => notifier.patch(
                              (current) => current.copyWith(homeLayout: value),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> _showFocusGuide(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      scrollable: true,
      title: const Text('Set up reading Focus'),
      content: const Text(
        'Study PDF cannot turn Focus on or block notifications itself. '
        'Set this up once in your iPhone Settings.\n\n'
        '1. Open Settings > Focus. Tap + > Custom and name it Reading.\n\n'
        '2. Under People and Apps, choose Allow Notifications From. '
        'Leave the lists empty, or add only the people and apps you want to allow.\n\n'
        '3. Turn off Time Sensitive Notifications and repeated calls if you '
        'do not want those interruptions. Check the call settings and, where '
        'available, choose to silence notifications Always rather than only '
        'while locked.\n\n'
        '4. Under Set a Schedule, tap Add Schedule > App > Study PDF. '
        'Focus will activate when you open Study PDF.\n\n'
        '5. Open Study PDF and check that Reading Focus is active in Control '
        'Center. You can turn it off there at any time.\n\n'
        'For manual use, open Control Center > Focus > Reading. '
        'Settings labels can vary by iOS version.\n\n'
        'Focus is not a guarantee of no interruptions: alarms, emergency '
        'alerts, and permitted critical notifications may still appear.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Done'),
        ),
      ],
    ),
  );
}

class _ThemePicker extends StatelessWidget {
  const _ThemePicker({
    required this.value,
    required this.settings,
    required this.onChanged,
  });

  final ThemePreset value;
  final AppSettings settings;
  final ValueChanged<ThemePreset> onChanged;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 460 ? 5 : 3;
        final chipWidth =
            (constraints.maxWidth - AppMetrics.tightGap * (columns - 1)) /
            columns;
        return Wrap(
          spacing: AppMetrics.tightGap,
          runSpacing: AppMetrics.tightGap,
          children: [
            for (final preset in ThemePreset.values)
              SizedBox(
                width: chipWidth,
                child: _ThemeChip(
                  preset: preset,
                  selected: preset == value,
                  settings: settings,
                  onTap: () => onChanged(preset),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _ThemeChip extends StatelessWidget {
  const _ThemeChip({
    required this.preset,
    required this.selected,
    required this.settings,
    required this.onTap,
  });

  final ThemePreset preset;
  final bool selected;
  final AppSettings settings;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final preview = ThemeTokens.resolve(
      settings: settings.copyWith(
        themePreset: preset,
        appearanceMode: AppearanceMode.light,
      ),
      platformBrightness: Brightness.light,
    );
    final label = switch (preset) {
      ThemePreset.paper => 'Paper',
      ThemePreset.ink => 'Ink',
      ThemePreset.sepia => 'Sepia',
      ThemePreset.night => 'Night',
      ThemePreset.custom => 'Custom',
    };

    return InkWell(
      borderRadius: BorderRadius.circular(AppMetrics.radiusMd),
      onTap: onTap,
      child: AnimatedContainer(
        duration: AppMetrics.fast,
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 10),
        decoration: BoxDecoration(
          color: theme.scaffoldBackgroundColor,
          borderRadius: BorderRadius.circular(AppMetrics.radiusMd),
          border: Border.all(
            color: selected ? theme.colorScheme.primary : theme.dividerColor,
            width: selected ? 1.6 : 1,
          ),
        ),
        child: Column(
          children: [
            Container(
              height: 36,
              decoration: BoxDecoration(
                color: preview.canvas,
                borderRadius: BorderRadius.circular(AppMetrics.radiusSm),
                border: Border.all(color: preview.hairline),
              ),
              alignment: Alignment.center,
              child: Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  color: preview.accent,
                  shape: BoxShape.circle,
                ),
              ),
            ),
            const SizedBox(height: AppMetrics.tightGap),
            Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurface,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SwatchRow extends StatelessWidget {
  const _SwatchRow({
    required this.label,
    required this.color,
    required this.onPick,
  });

  final String label;
  final Color color;
  final ValueChanged<Color> onPick;

  static const _swatches = <(Color, String)>[
    (Color(0xFF3D5A4C), 'Forest green'),
    (Color(0xFF8A4B2F), 'Rust'),
    (Color(0xFF2F4F6F), 'Blue'),
    (Color(0xFF6B3F5B), 'Plum'),
    (Color(0xFFF4F0E6), 'Cream'),
    (Color(0xFFEFE2C8), 'Sand'),
    (Color(0xFFE7EEF2), 'Pale blue'),
    (Color(0xFF1B1E1A), 'Charcoal'),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        for (final (swatch, name) in _swatches)
          Expanded(
            child: Semantics(
              label: '$label: $name',
              selected: swatch == color,
              button: true,
              child: GestureDetector(
                onTap: () => onPick(swatch),
                child: SizedBox(
                  height: AppMetrics.control,
                  child: Center(
                    child: AnimatedContainer(
                      duration: AppMetrics.fast,
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: swatch,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: swatch == color
                              ? theme.colorScheme.primary
                              : theme.dividerColor,
                          width: swatch == color ? 2.4 : 1,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
