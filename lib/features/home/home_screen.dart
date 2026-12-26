import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../app/theme/app_metrics.dart';
import '../../core/models/app_settings.dart';
import '../../core/models/library_document.dart';
import '../../core/pdf/pdf_import.dart';
import '../../shared/widgets/app_page.dart';
import '../../shared/widgets/quiet_icon_button.dart';
import '../reader/reader_screen.dart';
import '../settings/settings_screen.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  bool _restoredLastDocument = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _restoreLastDocument());
  }

  Future<void> _restoreLastDocument() async {
    if (_restoredLastDocument || !mounted) return;
    _restoredLastDocument = true;
    final library = ref.read(documentLibraryProvider);
    final id = library.lastDocumentId();
    if (id == null) return;
    final document = library.byId(id);
    if (document == null) {
      await library.setLastDocumentId(null);
      return;
    }
    if (!mounted) return;
    await _openDocument(context, document);
  }

  @override
  Widget build(BuildContext context) {
    final documents = ref.watch(libraryProvider);
    final settings = ref.watch(settingsProvider);
    final theme = Theme.of(context);

    return Scaffold(
      body: SafeArea(
        child: AppPage(
          child: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppMetrics.pageInset,
                    AppMetrics.pageTop,
                    AppMetrics.pageInset - AppMetrics.iconOpticalInset,
                    AppMetrics.tightGap,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Study PDF',
                              style: theme.textTheme.displaySmall,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              documents.isEmpty
                                  ? 'A quiet reader for study files'
                                  : '${documents.length} in your library',
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      QuietIconButton(
                        tooltip: 'Settings',
                        icon: Icons.tune_rounded,
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const SettingsScreen(),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppMetrics.pageInset,
                    AppMetrics.groupGap,
                    AppMetrics.pageInset,
                    AppMetrics.pageInset,
                  ),
                  child: FilledButton.icon(
                    onPressed: () => _openPicker(context, ref),
                    icon: const Icon(Icons.add_rounded, size: 20),
                    label: const Text('Open PDF'),
                  ),
                ),
              ),
              if (documents.isEmpty)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: _EmptyLibrary(),
                )
              else if (settings.homeLayout == HomeLayout.grid)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(
                    AppMetrics.pageInset,
                    0,
                    AppMetrics.pageInset,
                    AppMetrics.pageBottom,
                  ),
                  sliver: SliverGrid(
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          mainAxisSpacing: AppMetrics.itemGap,
                          crossAxisSpacing: AppMetrics.itemGap,
                          childAspectRatio: 0.74,
                        ),
                    delegate: SliverChildBuilderDelegate(
                      (context, index) => _DocumentGridCard(
                        document: documents[index],
                        onOpen: () => _openDocument(context, documents[index]),
                        onRemove: () => _remove(context, ref, documents[index]),
                      ),
                      childCount: documents.length,
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(
                    AppMetrics.pageInset,
                    0,
                    AppMetrics.pageInset,
                    AppMetrics.pageBottom,
                  ),
                  sliver: SliverList.separated(
                    itemCount: documents.length,
                    separatorBuilder: (_, _) =>
                        const SizedBox(height: AppMetrics.tightGap),
                    itemBuilder: (context, index) => _DocumentListTile(
                      document: documents[index],
                      onOpen: () => _openDocument(context, documents[index]),
                      onRemove: () => _remove(context, ref, documents[index]),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openPicker(BuildContext context, WidgetRef ref) async {
    try {
      final picked = await pickPdfFile();
      if (picked == null || !context.mounted) return;
      final document = await ref
          .read(libraryProvider.notifier)
          .importPdf(
            sourcePath: picked.path,
            originalName: picked.name,
            bytes: picked.bytes,
          );
      if (!context.mounted) return;
      await _openDocument(context, document);
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not open that PDF. $error')),
      );
    }
  }

  Future<void> _openDocument(BuildContext context, LibraryDocument document) {
    return Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ReaderScreen(documentId: document.id),
      ),
    );
  }

  Future<void> _remove(
    BuildContext context,
    WidgetRef ref,
    LibraryDocument document,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove PDF?'),
        content: Text('Remove "${document.title}" from this library?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(libraryProvider.notifier).remove(document.id);
    }
  }
}

class _EmptyLibrary extends StatelessWidget {
  const _EmptyLibrary();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppMetrics.pageInset,
        AppMetrics.groupGap,
        AppMetrics.pageInset,
        AppMetrics.pageBottom,
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              shape: BoxShape.circle,
              border: Border.all(color: theme.dividerColor),
            ),
            child: Icon(
              Icons.menu_book_outlined,
              size: 30,
              color: theme.colorScheme.primary,
            ),
          ),
          const SizedBox(height: AppMetrics.pageTop),
          Text('No study files yet', style: theme.textTheme.titleMedium),
          const SizedBox(height: AppMetrics.tightGap),
          Text(
            'Open a PDF and it will stay here with your place saved.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

class _DocumentListTile extends StatelessWidget {
  const _DocumentListTile({
    required this.document,
    required this.onOpen,
    required this.onRemove,
  });

  final LibraryDocument document;
  final VoidCallback onOpen;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppMetrics.radiusLg),
        side: BorderSide(color: theme.dividerColor),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppMetrics.radiusLg),
        onTap: onOpen,
        onLongPress: onRemove,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppMetrics.cardPadding,
            AppMetrics.cardPadding,
            4,
            AppMetrics.cardPadding,
          ),
          child: Row(
            children: [
              _DocumentThumb(
                document: document,
                width: AppMetrics.thumbWidth,
                height: AppMetrics.thumbHeight,
              ),
              const SizedBox(width: AppMetrics.itemGap),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      document.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall,
                    ),
                    const SizedBox(height: 4),
                    Text(_subtitle(document), style: theme.textTheme.bodySmall),
                    if (document.pageCount > 0) ...[
                      const SizedBox(height: AppMetrics.tightGap),
                      _ProgressBar(value: document.progress),
                    ],
                  ],
                ),
              ),
              QuietIconButton(
                tooltip: 'Remove',
                icon: Icons.close_rounded,
                onPressed: onRemove,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DocumentGridCard extends StatelessWidget {
  const _DocumentGridCard({
    required this.document,
    required this.onOpen,
    required this.onRemove,
  });

  final LibraryDocument document;
  final VoidCallback onOpen;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppMetrics.radiusLg),
        side: BorderSide(color: theme.dividerColor),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppMetrics.radiusLg),
        onTap: onOpen,
        onLongPress: onRemove,
        child: Padding(
          padding: const EdgeInsets.all(AppMetrics.cardPadding),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: _DocumentThumb(
                        document: document,
                        width: double.infinity,
                        height: double.infinity,
                      ),
                    ),
                    Positioned(
                      top: 4,
                      right: 4,
                      child: Material(
                        color: theme.colorScheme.surface.withValues(
                          alpha: 0.92,
                        ),
                        shape: const CircleBorder(),
                        child: QuietIconButton(
                          tooltip: 'Remove',
                          icon: Icons.close_rounded,
                          compact: true,
                          onPressed: onRemove,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppMetrics.itemGap),
              Text(
                document.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall,
              ),
              const SizedBox(height: 4),
              Text(
                _subtitle(document),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall,
              ),
              if (document.pageCount > 0) ...[
                const SizedBox(height: AppMetrics.tightGap),
                _ProgressBar(value: document.progress),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _DocumentThumb extends ConsumerStatefulWidget {
  const _DocumentThumb({
    required this.document,
    required this.width,
    required this.height,
  });

  final LibraryDocument document;
  final double width;
  final double height;

  @override
  ConsumerState<_DocumentThumb> createState() => _DocumentThumbState();
}

class _DocumentThumbState extends ConsumerState<_DocumentThumb> {
  String? _path;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant _DocumentThumb oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.document.id != widget.document.id) {
      _load();
    }
  }

  Future<void> _load() async {
    final library = ref.read(documentLibraryProvider);
    await library.ensureThumbnail(widget.document);
    final path = await library.thumbnailPathFor(widget.document);
    if (!mounted) return;
    setState(() => _path = path);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final path = _path;
    final file = path == null ? null : File(path);
    final hasImage = file != null && file.existsSync();

    return ClipRRect(
      borderRadius: BorderRadius.circular(AppMetrics.radiusSm),
      child: SizedBox(
        width: widget.width,
        height: widget.height,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: theme.scaffoldBackgroundColor,
            border: Border.all(color: theme.dividerColor),
          ),
          child: hasImage
              ? Image.file(file, fit: BoxFit.cover)
              : Center(
                  child: Icon(
                    Icons.picture_as_pdf_outlined,
                    color: theme.colorScheme.primary,
                  ),
                ),
        ),
      ),
    );
  }
}

class _ProgressBar extends StatelessWidget {
  const _ProgressBar({required this.value});

  final double value;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(99),
      child: LinearProgressIndicator(value: value, minHeight: 3),
    );
  }
}

String _subtitle(LibraryDocument document) {
  final opened = _relativeTime(document.lastOpenedAt);
  if (document.pageCount <= 0) return opened;
  return 'Page ${document.lastPage} of ${document.pageCount}  ·  $opened';
}

String _relativeTime(DateTime time) {
  final delta = DateTime.now().difference(time);
  if (delta.inMinutes < 1) return 'Just now';
  if (delta.inHours < 1) return '${delta.inMinutes}m ago';
  if (delta.inDays < 1) return '${delta.inHours}h ago';
  if (delta.inDays < 7) return '${delta.inDays}d ago';
  return '${time.day}/${time.month}/${time.year}';
}
