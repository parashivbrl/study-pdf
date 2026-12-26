import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../app/providers.dart';
import '../../app/theme/app_metrics.dart';
import '../../core/models/app_settings.dart';
import '../../shared/widgets/segmented_control.dart';
import '../../shared/widgets/settings_group.dart';

Future<void> showReaderViewOptionsSheet({required BuildContext context}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (context) => const _ReaderViewOptionsSheet(),
  );
}

class _ReaderViewOptionsSheet extends ConsumerWidget {
  const _ReaderViewOptionsSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppMetrics.pageInset,
          AppMetrics.pageTop,
          AppMetrics.pageInset,
          AppMetrics.tightGap,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: AppMetrics.groupGap),
              child: Text(
                'View options',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            SettingsGroup(
              title: 'Page layout',
              children: [
                SettingsRow(
                  label: 'Pages',
                  child: SegmentedControl<PageLayoutMode>(
                    value: settings.pageLayoutMode,
                    values: PageLayoutMode.values,
                    labelOf: (value) => switch (value) {
                      PageLayoutMode.single => 'Single page',
                      PageLayoutMode.twoPage => 'Two pages',
                    },
                    onChanged: (value) => notifier.patch(
                      (current) => current.copyWith(pageLayoutMode: value),
                    ),
                  ),
                ),
              ],
            ),
            SettingsGroup(
              title: 'Page fit',
              children: [
                SettingsRow(
                  label: 'Zoom',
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
              ],
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> showOutlineSheet({
  required BuildContext context,
  required List<PdfOutlineNode>? outline,
  required PdfViewerController controller,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (context) {
      final items = _flatten(outline, 0).toList();
      return _SheetScaffold(
        title: 'Contents',
        heightFactor: 0.72,
        child: items.isEmpty
            ? const _SheetEmpty(message: 'No table of contents')
            : ListView.separated(
                padding: const EdgeInsets.fromLTRB(
                  0,
                  0,
                  0,
                  AppMetrics.pageInset,
                ),
                itemCount: items.length,
                separatorBuilder: (_, _) =>
                    const Divider(indent: AppMetrics.pageInset),
                itemBuilder: (context, index) {
                  final item = items[index];
                  return ListTile(
                    contentPadding: EdgeInsets.only(
                      left:
                          AppMetrics.pageInset +
                          item.level * AppMetrics.pageTop,
                      right: AppMetrics.pageInset,
                    ),
                    title: Text(
                      item.node.title,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                    onTap: item.node.dest == null
                        ? null
                        : () {
                            Navigator.pop(context);
                            controller.goToDest(item.node.dest);
                          },
                  );
                },
              ),
      );
    },
  );
}

Future<void> showThumbnailsSheet({
  required BuildContext context,
  required PdfDocument document,
  required PdfViewerController controller,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (context) {
      return _SheetScaffold(
        title: 'Pages',
        heightFactor: 0.78,
        child: GridView.builder(
          padding: const EdgeInsets.fromLTRB(
            AppMetrics.pageInset,
            4,
            AppMetrics.pageInset,
            AppMetrics.pageBottom,
          ),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            mainAxisSpacing: AppMetrics.itemGap,
            crossAxisSpacing: AppMetrics.itemGap,
            childAspectRatio: 0.70,
          ),
          itemCount: document.pages.length,
          itemBuilder: (context, index) {
            final pageNumber = index + 1;
            final selected = controller.pageNumber == pageNumber;
            return InkWell(
              borderRadius: BorderRadius.circular(AppMetrics.radiusMd),
              onTap: () {
                Navigator.pop(context);
                controller.goToPage(pageNumber: pageNumber);
              },
              child: Column(
                children: [
                  Expanded(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(
                          AppMetrics.radiusSm,
                        ),
                        border: Border.all(
                          color: selected
                              ? Theme.of(context).colorScheme.primary
                              : Theme.of(context).dividerColor,
                          width: selected ? 1.6 : 1,
                        ),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(
                          AppMetrics.radiusSm,
                        ),
                        child: PdfPageView(
                          document: document,
                          pageNumber: pageNumber,
                          alignment: Alignment.center,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '$pageNumber',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            );
          },
        ),
      );
    },
  );
}

Future<void> showSearchSheet({
  required BuildContext context,
  required PdfTextSearcher searcher,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (context) => _SearchSheet(searcher: searcher),
  );
}

Future<int?> showJumpToPageDialog({
  required BuildContext context,
  required int pageCount,
  required int currentPage,
}) {
  final controller = TextEditingController(text: '$currentPage');
  return showDialog<int>(
    context: context,
    builder: (context) {
      return AlertDialog(
        title: const Text('Go to page'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(hintText: '1 – $pageCount'),
          onSubmitted: (value) {
            Navigator.pop(context, int.tryParse(value));
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () =>
                Navigator.pop(context, int.tryParse(controller.text)),
            child: const Text('Go'),
          ),
        ],
      );
    },
  );
}

Future<String?> showPdfPasswordDialog(BuildContext context) {
  final controller = TextEditingController();
  return showDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (context) {
      return AlertDialog(
        title: const Text('Password required'),
        content: TextField(
          controller: controller,
          autofocus: true,
          obscureText: true,
          decoration: const InputDecoration(hintText: 'PDF password'),
          onSubmitted: (value) => Navigator.pop(context, value),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: const Text('Open'),
          ),
        ],
      );
    },
  );
}

class _SheetScaffold extends StatelessWidget {
  const _SheetScaffold({
    required this.title,
    required this.heightFactor,
    required this.child,
  });

  final String title;
  final double heightFactor;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * heightFactor,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppMetrics.pageInset,
                4,
                AppMetrics.pageInset,
                AppMetrics.groupGap,
              ),
              child: Text(
                title,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            Expanded(child: child),
          ],
        ),
      ),
    );
  }
}

class _SheetEmpty extends StatelessWidget {
  const _SheetEmpty({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Text(message, style: Theme.of(context).textTheme.bodySmall),
    );
  }
}

class _SearchSheet extends StatefulWidget {
  const _SearchSheet({required this.searcher});

  final PdfTextSearcher searcher;

  @override
  State<_SearchSheet> createState() => _SearchSheetState();
}

class _SearchSheetState extends State<_SearchSheet> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController();
    widget.searcher.addListener(_onSearch);
  }

  @override
  void dispose() {
    widget.searcher.removeListener(_onSearch);
    _controller.dispose();
    super.dispose();
  }

  void _onSearch() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final searcher = widget.searcher;
    final matches = searcher.matches;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: _SheetScaffold(
        title: 'Search',
        heightFactor: 0.72,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppMetrics.pageInset,
            0,
            AppMetrics.pageInset,
            AppMetrics.pageTop,
          ),
          child: Column(
            children: [
              TextField(
                controller: _controller,
                autofocus: true,
                textInputAction: TextInputAction.search,
                decoration: const InputDecoration(
                  hintText: 'Search in document',
                  prefixIcon: Icon(Icons.search_rounded),
                ),
                onSubmitted: (value) {
                  if (value.trim().isEmpty) {
                    searcher.resetTextSearch();
                  } else {
                    searcher.startTextSearch(value.trim());
                  }
                },
              ),
              const SizedBox(height: AppMetrics.groupGap),
              if (searcher.isSearching)
                const LinearProgressIndicator(minHeight: 2)
              else if (_controller.text.trim().isNotEmpty && matches.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: AppMetrics.pageBottom),
                  child: _SheetEmpty(
                    message: 'No matches. Scanned pages may have no text.',
                  ),
                ),
              Expanded(
                child: ListView.separated(
                  itemCount: matches.length,
                  separatorBuilder: (_, _) => const Divider(),
                  itemBuilder: (context, index) {
                    final match = matches[index];
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      selected: index == searcher.currentIndex,
                      title: Text(
                        match.text,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text('Page ${match.pageNumber}'),
                      onTap: () {
                        searcher.goToMatchOfIndex(index);
                        Navigator.pop(context);
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Iterable<({PdfOutlineNode node, int level})> _flatten(
  List<PdfOutlineNode>? outline,
  int level,
) sync* {
  if (outline == null) return;
  for (final node in outline) {
    yield (node: node, level: level);
    yield* _flatten(node.children, level + 1);
  }
}
