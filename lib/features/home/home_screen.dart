import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/providers.dart';
import '../../app/theme/app_metrics.dart';
import '../../core/models/app_settings.dart';
import '../../core/models/library_document.dart';
import '../../core/pdf/incoming_pdfs.dart';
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
  String _query = '';
  Route<void>? _readerRoute;
  String? _readerDocumentId;
  Future<void> _incomingWork = Future.value();

  @override
  void initState() {
    super.initState();
    IncomingPdfs.listen(() => unawaited(_openIncoming()));
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      // A file sent from another app wins over reopening the last document.
      if (!await _openIncoming()) await _restoreLastDocument();
    });
  }

  @override
  void dispose() {
    IncomingPdfs.listen(null);
    super.dispose();
  }

  /// Imports any PDFs sent by other apps and opens the last one.
  Future<bool> _openIncoming() {
    final work = _incomingWork.then((_) async {
      final items = await IncomingPdfs.takePending();
      if (!mounted || items.isEmpty) return false;
      LibraryDocument? document;
      String? failure;
      for (final item in items) {
        try {
          final path = item.path;
          if (path == null) throw FileSystemException(item.error ?? '');
          document = await ref
              .read(libraryProvider.notifier)
              .importPdf(sourcePath: path, originalName: item.name ?? path);
          await File(path).parent.delete(recursive: true);
        } catch (error) {
          failure = 'Could not open that PDF. $error';
        }
        if (!mounted) return false;
      }
      if (failure != null) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(failure)));
      }
      if (document == null) return false;
      await _showIncoming(document);
      return true;
    });
    _incomingWork = work.then(
      (_) {},
      onError: (Object error, StackTrace stack) {
        FlutterError.reportError(
          FlutterErrorDetails(exception: error, stack: stack),
        );
      },
    );
    return work;
  }

  Future<void> _showIncoming(LibraryDocument document) async {
    final navigator = Navigator.of(context);
    final open = _readerRoute;
    if (open != null && open.isActive) {
      if (_readerDocumentId == document.id) {
        navigator.popUntil((route) => route == open);
        return;
      }
      navigator.popUntil((route) => route.isFirst);
      // Let the old reader finish disposing so it cannot undo the new one's
      // full-screen and wake-lock settings.
      await (open as TransitionRoute<void>).completed;
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
    } else {
      navigator.popUntil((route) => route.isFirst);
    }
    unawaited(_openDocument(context, document));
  }

  Future<void> _restoreLastDocument() async {
    if (!mounted || _readerRoute?.isActive == true) return;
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
    final allDocuments = ref.watch(libraryProvider);
    final settings = ref.watch(settingsProvider);
    final documents = allDocuments
        .where(
          (document) => document.title.toLowerCase().contains(
            _query.toLowerCase().trim(),
          ),
        )
        .toList();
    switch (settings.librarySort) {
      case LibrarySort.recent:
        documents.sort((a, b) => b.lastOpenedAt.compareTo(a.lastOpenedAt));
      case LibrarySort.name:
        documents.sort(
          (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
        );
      case LibrarySort.imported:
        documents.sort((a, b) => b.importedAt.compareTo(a.importedAt));
    }
    final theme = Theme.of(context);

    return Scaffold(
      floatingActionButton: FloatingActionButton(
        tooltip: 'Open PDF',
        onPressed: () => _openPicker(context, ref),
        child: const Icon(Icons.add_rounded),
      ),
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
                              allDocuments.isEmpty
                                  ? 'A quiet reader for study files'
                                  : '${allDocuments.length} in your library',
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
              if (allDocuments.isNotEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppMetrics.pageInset,
                      0,
                      AppMetrics.pageInset,
                      AppMetrics.itemGap,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            onChanged: (value) =>
                                setState(() => _query = value),
                            decoration: const InputDecoration(
                              labelText: 'Search library',
                              prefixIcon: Icon(Icons.search_rounded),
                            ),
                          ),
                        ),
                        PopupMenuButton<LibrarySort>(
                          tooltip: 'Sort library',
                          initialValue: settings.librarySort,
                          icon: const Icon(Icons.sort_rounded),
                          onSelected: (value) => ref
                              .read(settingsProvider.notifier)
                              .patch(
                                (current) =>
                                    current.copyWith(librarySort: value),
                              ),
                          itemBuilder: (context) => const [
                            PopupMenuItem(
                              value: LibrarySort.recent,
                              child: Text('Recently opened'),
                            ),
                            PopupMenuItem(
                              value: LibrarySort.name,
                              child: Text('Name'),
                            ),
                            PopupMenuItem(
                              value: LibrarySort.imported,
                              child: Text('Date added'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              if (allDocuments.isEmpty)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: _EmptyLibrary(),
                )
              else if (documents.isEmpty)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(child: Text('No PDFs match your search.')),
                )
              else if (settings.homeLayout == HomeLayout.grid)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(
                    AppMetrics.pageInset,
                    0,
                    AppMetrics.pageInset,
                    AppMetrics.pageBottom + 72,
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
                        onRename: () => _rename(context, ref, documents[index]),
                        onShare: () => _share(context, ref, documents[index]),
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
                    AppMetrics.pageBottom + 72,
                  ),
                  sliver: SliverList.separated(
                    itemCount: documents.length,
                    separatorBuilder: (_, _) =>
                        const SizedBox(height: AppMetrics.tightGap),
                    itemBuilder: (context, index) => _DocumentListTile(
                      document: documents[index],
                      onOpen: () => _openDocument(context, documents[index]),
                      onRemove: () => _remove(context, ref, documents[index]),
                      onRename: () => _rename(context, ref, documents[index]),
                      onShare: () => _share(context, ref, documents[index]),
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
    final route = MaterialPageRoute<void>(
      builder: (_) => ReaderScreen(documentId: document.id),
    );
    _readerRoute = route;
    _readerDocumentId = document.id;
    return Navigator.of(context).push(route);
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
      try {
        await ref.read(libraryProvider.notifier).remove(document.id);
      } catch (error) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Could not remove this PDF: $error')),
          );
        }
      }
    }
  }

  Future<void> _rename(
    BuildContext context,
    WidgetRef ref,
    LibraryDocument document,
  ) async {
    final title = await showDialog<String>(
      context: context,
      builder: (context) => _RenameDialog(title: document.title),
    );
    if (title == null || !context.mounted) return;
    try {
      await ref.read(libraryProvider.notifier).rename(document.id, title);
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not rename this PDF: $error')),
        );
      }
    }
  }

  Future<void> _share(
    BuildContext context,
    WidgetRef ref,
    LibraryDocument document,
  ) async {
    Directory? temporaryDirectory;
    File? sharedFile;
    final renderObject = Scaffold.of(context).context.findRenderObject();
    final origin = renderObject is RenderBox
        ? renderObject.localToGlobal(Offset.zero) & renderObject.size
        : null;
    try {
      final path = await ref.read(documentLibraryProvider).pathFor(document);
      if (!await File(path).exists()) {
        throw const FileSystemException('The PDF file is missing.');
      }
      if (!context.mounted) return;
      final safeTitle = document.title.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
      temporaryDirectory = await (await getTemporaryDirectory()).createTemp(
        'study_pdf_share_',
      );
      sharedFile = await File(path)
          .copy(p.join(temporaryDirectory.path, '$safeTitle.pdf'));
      if (!context.mounted) return;
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(sharedFile.path, mimeType: 'application/pdf')],
          sharePositionOrigin: origin,
        ),
      );
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not share this PDF: $error')),
        );
      }
    } finally {
      if (temporaryDirectory != null) {
        try {
          if (sharedFile != null && await sharedFile.exists()) {
            await sharedFile.delete();
          }
          await temporaryDirectory.delete();
        } catch (error, stackTrace) {
          FlutterError.reportError(
            FlutterErrorDetails(exception: error, stack: stackTrace),
          );
        }
      }
    }
  }
}

class _RenameDialog extends StatefulWidget {
  const _RenameDialog({required this.title});

  final String title;

  @override
  State<_RenameDialog> createState() => _RenameDialogState();
}

class _RenameDialogState extends State<_RenameDialog> {
  late final _controller = TextEditingController(text: widget.title);
  final _formKey = GlobalKey<FormState>();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _save() {
    if (_formKey.currentState!.validate()) {
      Navigator.pop(context, _controller.text.trim());
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Rename PDF'),
    content: Form(
      key: _formKey,
      child: TextFormField(
        controller: _controller,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(labelText: 'Title'),
        validator: (value) =>
            value == null || value.trim().isEmpty ? 'Enter a title' : null,
        onFieldSubmitted: (_) => _save(),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      TextButton(onPressed: _save, child: const Text('Save')),
    ],
  );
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
    required this.onRename,
    required this.onShare,
  });

  final LibraryDocument document;
  final VoidCallback onOpen;
  final VoidCallback onRemove;
  final VoidCallback onRename;
  final VoidCallback onShare;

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
              _DocumentMenu(
                onRename: onRename,
                onShare: onShare,
                onRemove: onRemove,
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
    required this.onRename,
    required this.onShare,
  });

  final LibraryDocument document;
  final VoidCallback onOpen;
  final VoidCallback onRemove;
  final VoidCallback onRename;
  final VoidCallback onShare;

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
                        child: _DocumentMenu(
                          onRename: onRename,
                          onShare: onShare,
                          onRemove: onRemove,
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

class _DocumentMenu extends StatelessWidget {
  const _DocumentMenu({
    required this.onRename,
    required this.onShare,
    required this.onRemove,
  });

  final VoidCallback onRename;
  final VoidCallback onShare;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) => PopupMenuButton<String>(
    tooltip: 'PDF options',
    onSelected: (value) {
      switch (value) {
        case 'rename':
          onRename();
        case 'share':
          onShare();
        case 'remove':
          onRemove();
      }
    },
    itemBuilder: (context) => const [
      PopupMenuItem(value: 'rename', child: Text('Rename')),
      PopupMenuItem(value: 'share', child: Text('Share')),
      PopupMenuItem(value: 'remove', child: Text('Remove')),
    ],
  );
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
  return 'Page ${document.lastPage} of ${document.pageCount} (${(document.progress * 100).round()}%)  ·  $opened';
}

String _relativeTime(DateTime time) {
  final delta = DateTime.now().difference(time);
  if (delta.inMinutes < 1) return 'Just now';
  if (delta.inHours < 1) return '${delta.inMinutes}m ago';
  if (delta.inDays < 1) return '${delta.inHours}h ago';
  if (delta.inDays < 7) return '${delta.inDays}d ago';
  return '${time.day}/${time.month}/${time.year}';
}
