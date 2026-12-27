import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../app/providers.dart';
import '../../app/theme/app_metrics.dart';
import '../../core/models/app_settings.dart';
import '../../shared/widgets/segmented_control.dart';

Future<void> showReaderViewOptionsSheet({required BuildContext context}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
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
      left: false,
      right: false,
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppMetrics.pageInset,
            AppMetrics.tightGap,
            AppMetrics.pageInset,
            AppMetrics.tightGap,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: AppMetrics.tightGap),
                child: Text(
                  'View options',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              _ViewOption(
                label: 'Page layout',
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
              const SizedBox(height: 4),
              _ViewOption(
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
              const SizedBox(height: 4),
              _ViewOption(
                label: 'Pan direction',
                child: SegmentedControl<ReaderPanMode>(
                  value: settings.readerPanMode,
                  values: ReaderPanMode.values,
                  labelOf: (value) => switch (value) {
                    ReaderPanMode.free => 'Free',
                    ReaderPanMode.aligned => 'Auto',
                    ReaderPanMode.vertical => 'Vertical',
                    ReaderPanMode.horizontal => 'Horizontal',
                  },
                  onChanged: (value) => notifier.patch(
                    (current) => current.copyWith(readerPanMode: value),
                  ),
                ),
              ),
              const SizedBox(height: AppMetrics.tightGap),
              Text(
                'Auto locks each drag to one axis. '
                'Horizontal prevents vertical page scrolling.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ViewOption extends StatelessWidget {
  const _ViewOption({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final title = Text(label, style: Theme.of(context).textTheme.titleSmall);
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 460) {
          return Row(
            children: [
              SizedBox(width: 120, child: title),
              Expanded(child: child),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [title, const SizedBox(height: 4), child],
        );
      },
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
  required String query,
  required ValueChanged<String> onSearch,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (context) =>
        _SearchSheet(searcher: searcher, query: query, onSearch: onSearch),
  );
}

Future<void> showBookmarksSheet({
  required BuildContext context,
  required int currentPage,
  required List<int> bookmarks,
  required Future<void> Function(int page) onToggle,
  required ValueChanged<int> onOpen,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (context) => _BookmarksSheet(
      currentPage: currentPage,
      bookmarks: bookmarks,
      onToggle: onToggle,
      onOpen: onOpen,
    ),
  );
}

class _BookmarksSheet extends StatefulWidget {
  const _BookmarksSheet({
    required this.currentPage,
    required this.bookmarks,
    required this.onToggle,
    required this.onOpen,
  });

  final int currentPage;
  final List<int> bookmarks;
  final Future<void> Function(int page) onToggle;
  final ValueChanged<int> onOpen;

  @override
  State<_BookmarksSheet> createState() => _BookmarksSheetState();
}

class _BookmarksSheetState extends State<_BookmarksSheet> {
  late final List<int> _bookmarks = List.of(widget.bookmarks);
  bool _saving = false;

  Future<void> _toggle(int page) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await widget.onToggle(page);
      if (!mounted) return;
      setState(() {
        if (_bookmarks.contains(page)) {
          _bookmarks.remove(page);
        } else {
          _bookmarks.add(page);
          _bookmarks.sort();
        }
      });
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not update bookmarks: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final saved = _bookmarks.contains(widget.currentPage);
    return _SheetScaffold(
      title: 'Bookmarks',
      heightFactor: 0.6,
      child: Column(
        children: [
          ListTile(
            leading: Icon(
              saved
                  ? Icons.bookmark_remove_outlined
                  : Icons.bookmark_add_outlined,
            ),
            title: Text(
              saved
                  ? 'Remove bookmark for this page'
                  : 'Bookmark page ${widget.currentPage}',
            ),
            enabled: !_saving,
            onTap: () => _toggle(widget.currentPage),
          ),
          Expanded(
            child: _bookmarks.isEmpty
                ? const _SheetEmpty(message: 'No bookmarks yet')
                : ListView.builder(
                    itemCount: _bookmarks.length,
                    itemBuilder: (context, index) {
                      final page = _bookmarks[index];
                      return ListTile(
                        leading: const Icon(Icons.bookmark_outline_rounded),
                        title: Text('Page $page'),
                        trailing: IconButton(
                          tooltip: 'Remove bookmark for page $page',
                          onPressed: _saving ? null : () => _toggle(page),
                          icon: const Icon(Icons.close_rounded),
                        ),
                        onTap: () {
                          Navigator.pop(context);
                          widget.onOpen(page);
                        },
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

Future<int?> showJumpToPageDialog({
  required BuildContext context,
  required int pageCount,
  required int currentPage,
}) {
  return showDialog<int>(
    context: context,
    builder: (context) =>
        _JumpToPageDialog(pageCount: pageCount, currentPage: currentPage),
  );
}

class _JumpToPageDialog extends StatefulWidget {
  const _JumpToPageDialog({required this.pageCount, required this.currentPage});

  final int pageCount;
  final int currentPage;

  @override
  State<_JumpToPageDialog> createState() => _JumpToPageDialogState();
}

class _JumpToPageDialogState extends State<_JumpToPageDialog> {
  final _controller = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    if (_formKey.currentState!.validate()) {
      Navigator.pop(context, int.parse(_controller.text.trim()));
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      title: const Text('Go to page'),
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Form(
              key: _formKey,
              child: TextFormField(
                controller: _controller,
                autofocus: true,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.go,
                decoration: InputDecoration(
                  labelText: 'Page number',
                  hintText: '1 - ${widget.pageCount}',
                  helperText: 'Current page: ${widget.currentPage}',
                ),
                validator: (value) {
                  final page = int.tryParse(value?.trim() ?? '');
                  if (page == null || page < 1 || page > widget.pageCount) {
                    return 'Enter a page from 1 to ${widget.pageCount}';
                  }
                  return null;
                },
                onFieldSubmitted: (_) => _submit(),
              ),
            ),
            const SizedBox(height: AppMetrics.tightGap),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
                TextButton(onPressed: _submit, child: const Text('Go')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

Future<String?> showPdfPasswordDialog(
  BuildContext context, {
  bool incorrectPassword = false,
}) {
  return showDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (context) => _PasswordDialog(incorrectPassword: incorrectPassword),
  );
}

class _PasswordDialog extends StatefulWidget {
  const _PasswordDialog({required this.incorrectPassword});

  final bool incorrectPassword;

  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Password required'),
    content: TextField(
      controller: _controller,
      autofocus: true,
      obscureText: true,
      decoration: InputDecoration(
        labelText: 'PDF password',
        errorText: widget.incorrectPassword
            ? 'Incorrect password. Try again.'
            : null,
      ),
      onSubmitted: (value) => Navigator.pop(context, value),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      TextButton(
        onPressed: () => Navigator.pop(context, _controller.text),
        child: const Text('Open'),
      ),
    ],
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
  const _SearchSheet({
    required this.searcher,
    required this.query,
    required this.onSearch,
  });

  final PdfTextSearcher searcher;
  final String query;
  final ValueChanged<String> onSearch;

  @override
  State<_SearchSheet> createState() => _SearchSheetState();
}

class _SearchSheetState extends State<_SearchSheet> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.query);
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
                  final query = value.trim();
                  widget.onSearch(query);
                  if (query.isEmpty) {
                    searcher.resetTextSearch();
                  } else {
                    searcher.startTextSearch(query);
                  }
                },
              ),
              const SizedBox(height: AppMetrics.groupGap),
              if (searcher.isSearching)
                const LinearProgressIndicator(minHeight: 2)
              else if (searcher.searchError != null)
                const Text('Search could not be completed. Try again.')
              else if (searcher.pattern != null && matches.isEmpty)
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
