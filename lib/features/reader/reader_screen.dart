import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../app/providers.dart';
import '../../app/theme/app_metrics.dart';
import '../../app/theme/theme_tokens.dart';
import '../../core/models/app_settings.dart';
import '../../core/models/library_document.dart';
import '../../core/models/reading_progress.dart';
import '../../shared/widgets/quiet_icon_button.dart';
import 'reader_sheets.dart';

class ReaderScreen extends ConsumerStatefulWidget {
  const ReaderScreen({super.key, required this.documentId});

  final String documentId;

  @override
  ConsumerState<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends ConsumerState<ReaderScreen>
    with WidgetsBindingObserver {
  final _controller = PdfViewerController();
  late final PdfTextSearcher _searcher;
  LibraryDocument? _document;
  String? _filePath;
  String? _error;
  List<PdfOutlineNode>? _outline;
  bool _chromeVisible = false;
  bool _ready = false;
  bool _selectionEnabled = false;
  bool _zoomedIn = false;
  Timer? _saveDebounce;
  int _pageCount = 0;
  bool _restoring = true;
  bool _initialRestoreDone = false;
  int? _pageBeforeMetrics;
  double _zoomRatioBeforeMetrics = 1;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _searcher = PdfTextSearcher(_controller);
    _controller.addListener(_onViewerChanged);
    _selectionEnabled = ref.read(settingsProvider).textSelectionEnabled;
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _saveDebounce?.cancel();
    unawaited(_persistProgress());
    unawaited(WakelockPlus.disable());
    _controller.removeListener(_onViewerChanged);
    _searcher.dispose();
    super.dispose();
  }

  void _onViewerChanged() {
    if (!_controller.isReady || _restoring) return;
    final zoomed = _controller.currentZoom > _controller.coverScale * 1.05;
    if (zoomed != _zoomedIn && mounted) {
      setState(() => _zoomedIn = zoomed);
    }
    _scheduleSave();
  }

  @override
  void didChangeMetrics() {
    if (!_controller.isReady || !_initialRestoreDone) return;
    _pageBeforeMetrics = _controller.pageNumber ?? _pageBeforeMetrics;
    final cover = _controller.coverScale;
    if (cover > 0) {
      _zoomRatioBeforeMetrics = _controller.currentZoom / cover;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_restoreAfterResize());
    });
  }

  Future<void> _restoreAfterResize() async {
    final page = _pageBeforeMetrics;
    if (!_controller.isReady || page == null || !_initialRestoreDone) return;
    _restoring = true;
    try {
      await _applyPageAndZoom(_controller, page, _zoomRatioBeforeMetrics);
    } finally {
      _restoring = false;
    }
    _scheduleSave();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      unawaited(_persistProgress());
    }
  }

  Future<void> _load() async {
    final library = ref.read(documentLibraryProvider);
    final document = library.byId(widget.documentId);
    if (document == null) {
      setState(() => _error = 'This PDF is no longer in the library.');
      return;
    }
    final path = await library.pathFor(document);
    if (!await File(path).exists()) {
      setState(() {
        _document = document;
        _error = 'The PDF file is missing.';
      });
      return;
    }
    await library.touch(document);
    await library.setLastDocumentId(document.id);
    await library.ensureThumbnail(document);
    await ref.read(libraryProvider.notifier).refresh();
    if (!mounted) return;
    setState(() {
      _document = document;
      _filePath = path;
    });
    await _syncWakelock();
  }

  Future<void> _syncWakelock() async {
    final keepOn = ref.read(settingsProvider).keepScreenOn;
    if (keepOn) {
      await WakelockPlus.enable();
    } else {
      await WakelockPlus.disable();
    }
  }

  Future<void> _persistProgress() async {
    if (!_controller.isReady || _document == null || _restoring) return;
    final visible = _controller.visibleRect;
    final cover = _controller.coverScale;
    final progress = ReadingProgress(
      page: _controller.pageNumber ?? 1,
      zoom: _controller.currentZoom,
      zoomRatio: cover > 0 ? _controller.currentZoom / cover : 1,
      offsetX: visible.left,
      offsetY: visible.top,
    );
    final library = ref.read(documentLibraryProvider);
    await library.saveProgress(_document!.id, progress);
    await library.updateProgressMeta(
      id: _document!.id,
      pageCount: _controller.pageCount,
      lastPage: progress.page,
    );
    await ref.read(libraryProvider.notifier).refresh();
  }

  Future<void> _restoreProgress(
    PdfViewerController controller,
    ReadingProgress saved,
  ) async {
    final cover = controller.coverScale;
    final ratio = saved.zoomRatio > 0
        ? saved.zoomRatio
        : (saved.zoom > 0 && cover > 0 ? saved.zoom / cover : 1.0);
    await _applyPageAndZoom(controller, saved.page, ratio);
  }

  Future<void> _applyPageAndZoom(
    PdfViewerController controller,
    int page,
    double ratio,
  ) async {
    final target = page.clamp(1, controller.pageCount);
    await controller.goToPage(pageNumber: target, duration: Duration.zero);
    if (ratio > 1.05) {
      await controller.setZoom(
        controller.visibleRect.center,
        controller.coverScale * ratio,
        duration: Duration.zero,
      );
    }
  }

  void _scheduleSave() {
    if (_restoring) return;
    _saveDebounce?.cancel();
    _saveDebounce = Timer(const Duration(milliseconds: 350), () {
      unawaited(_persistProgress());
    });
  }

  Future<void> _toggleDoubleTapZoom(
    PdfViewerController controller,
    PdfViewerGeneralTapHandlerDetails details,
  ) async {
    final zoomed = controller.currentZoom > controller.coverScale * 1.05;
    if (zoomed) {
      await controller.setZoom(details.documentPosition, controller.coverScale);
      return;
    }
    await controller.zoomUpOnLocalPosition(
      localPosition: details.localPosition,
    );
  }

  Axis _scrollAxis(AppSettings settings, Orientation orientation) {
    return switch (settings.scrollMode) {
      ScrollMode.vertical => Axis.vertical,
      ScrollMode.horizontal => Axis.horizontal,
      ScrollMode.followOrientation =>
        orientation == Orientation.landscape ? Axis.horizontal : Axis.vertical,
    };
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(settingsProvider, (previous, next) {
      unawaited(_syncWakelock());
    });

    final settings = ref.watch(settingsProvider);
    final tokens = ThemeTokens.resolve(
      settings: settings,
      platformBrightness: MediaQuery.platformBrightnessOf(context),
    );
    final orientation = MediaQuery.orientationOf(context);
    final axis = _scrollAxis(settings, orientation);

    if (_error != null) {
      return _ReaderMessage(
        title: _document?.title ?? 'PDF',
        message: _error!,
        actionLabel: _document == null ? 'Back' : 'Remove from library',
        onAction: () async {
          if (_document != null) {
            await ref.read(libraryProvider.notifier).remove(_document!.id);
          }
          if (context.mounted) Navigator.pop(context);
        },
      );
    }

    if (_filePath == null) {
      return Scaffold(
        backgroundColor: tokens.canvas,
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: tokens.brightness == Brightness.dark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: tokens.canvas,
        body: Stack(
          children: [
            PdfViewer.file(
              _filePath!,
              controller: _controller,
              passwordProvider: () => showPdfPasswordDialog(context),
              params: PdfViewerParams(
                backgroundColor: tokens.canvas,
                pageDropShadow: BoxShadow(
                  color: tokens.pageShadow,
                  blurRadius: 12,
                  spreadRadius: 0,
                  offset: const Offset(0, 2),
                ),
                layoutStrategy: SequentialPagesLayout(
                  scrollDirection: axis,
                  fitMode: PdfFitMode.fill,
                  margin: AppMetrics.itemGap,
                  spacing: AppMetrics.itemGap,
                ),
                panAxis: _zoomedIn
                    ? PanAxis.free
                    : (axis == Axis.horizontal
                          ? PanAxis.horizontal
                          : PanAxis.vertical),
                darkMode:
                    tokens.brightness == Brightness.dark &&
                        settings.invertPagesInDarkMode
                    ? const PdfDarkModeSettings()
                    : null,
                textSelectionParams: PdfTextSelectionParams(
                  enabled: _selectionEnabled,
                ),
                pagePaintCallbacks: [_searcher.pageTextMatchPaintCallback],
                onViewerReady: (document, controller) async {
                  _outline = await document.loadOutline();
                  _pageCount = document.pages.length;
                  try {
                    await WidgetsBinding.instance.endOfFrame;
                    final saved = ref
                        .read(documentLibraryProvider)
                        .progressFor(_document!.id);
                    if (saved != null) {
                      await _restoreProgress(controller, saved);
                    }
                  } finally {
                    _restoring = false;
                    _initialRestoreDone = true;
                    if (mounted) setState(() => _ready = true);
                  }
                },
                onPageChanged: (_) {
                  if (mounted) setState(() {});
                  _scheduleSave();
                },
                onInteractionEnd: (_) => _scheduleSave(),
                onGeneralTap: (context, controller, details) {
                  if (details.type == PdfViewerGeneralTapType.tap) {
                    setState(() => _chromeVisible = !_chromeVisible);
                    return true;
                  }
                  if (details.type == PdfViewerGeneralTapType.doubleTap) {
                    unawaited(_toggleDoubleTapZoom(controller, details));
                    return true;
                  }
                  return false;
                },
                errorBannerBuilder: (context, error, stackTrace, documentRef) {
                  return _ReaderMessage(
                    title: _document?.title ?? 'PDF',
                    message: 'This PDF could not be opened.',
                    actionLabel: 'Back',
                    onAction: () => Navigator.pop(context),
                  );
                },
              ),
            ),
            _ReaderChrome(
              visible: _chromeVisible,
              title: _document?.title ?? 'PDF',
              pageLabel: _ready
                  ? '${_controller.pageNumber ?? 1} / $_pageCount'
                  : '',
              selectionEnabled: _selectionEnabled,
              onBack: () async {
                await _persistProgress();
                await ref.read(documentLibraryProvider).setLastDocumentId(null);
                if (context.mounted) Navigator.pop(context);
              },
              onSearch: () =>
                  showSearchSheet(context: context, searcher: _searcher),
              onOutline: () => showOutlineSheet(
                context: context,
                outline: _outline,
                controller: _controller,
              ),
              onThumbnails: () {
                if (!_controller.isReady) return;
                showThumbnailsSheet(
                  context: context,
                  document: _controller.document,
                  controller: _controller,
                );
              },
              onJump: () async {
                if (!_controller.isReady) return;
                final page = await showJumpToPageDialog(
                  context: context,
                  pageCount: _controller.pageCount,
                  currentPage: _controller.pageNumber ?? 1,
                );
                if (page == null) return;
                final clamped = page.clamp(1, _controller.pageCount);
                await _controller.goToPage(pageNumber: clamped);
              },
              onToggleSelection: () async {
                setState(() => _selectionEnabled = !_selectionEnabled);
                await ref
                    .read(settingsProvider.notifier)
                    .patch(
                      (current) => current.copyWith(
                        textSelectionEnabled: _selectionEnabled,
                      ),
                    );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _ReaderChrome extends StatelessWidget {
  const _ReaderChrome({
    required this.visible,
    required this.title,
    required this.pageLabel,
    required this.selectionEnabled,
    required this.onBack,
    required this.onSearch,
    required this.onOutline,
    required this.onThumbnails,
    required this.onJump,
    required this.onToggleSelection,
  });

  final bool visible;
  final String title;
  final String pageLabel;
  final bool selectionEnabled;
  final VoidCallback onBack;
  final VoidCallback onSearch;
  final VoidCallback onOutline;
  final VoidCallback onThumbnails;
  final VoidCallback onJump;
  final VoidCallback onToggleSelection;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final barColor = theme.colorScheme.surface.withValues(alpha: 0.96);
    return IgnorePointer(
      ignoring: !visible,
      child: AnimatedOpacity(
        duration: AppMetrics.fast,
        opacity: visible ? 1 : 0,
        child: Column(
          children: [
            Material(
              color: barColor,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: theme.dividerColor)),
                ),
                child: SafeArea(
                  bottom: false,
                  child: SizedBox(
                    height: AppMetrics.toolbar,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppMetrics.tightGap,
                      ),
                      child: Row(
                        children: [
                          QuietIconButton(
                            icon: Icons.arrow_back_rounded,
                            tooltip: 'Back',
                            onPressed: onBack,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall,
                            ),
                          ),
                          QuietIconButton(
                            icon: Icons.search_rounded,
                            tooltip: 'Search',
                            onPressed: onSearch,
                          ),
                          QuietIconButton(
                            icon: Icons.list_alt_rounded,
                            tooltip: 'Contents',
                            onPressed: onOutline,
                          ),
                          QuietIconButton(
                            icon: Icons.grid_view_rounded,
                            tooltip: 'Pages',
                            onPressed: onThumbnails,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const Spacer(),
            Material(
              color: barColor,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: theme.dividerColor)),
                ),
                child: SafeArea(
                  top: false,
                  child: SizedBox(
                    height: AppMetrics.toolbar,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppMetrics.itemGap,
                      ),
                      child: Row(
                        children: [
                          TextButton(
                            onPressed: onJump,
                            child: Text(pageLabel.isEmpty ? 'Page' : pageLabel),
                          ),
                          const Spacer(),
                          QuietIconButton(
                            icon: selectionEnabled
                                ? Icons.text_fields_rounded
                                : Icons.text_fields_outlined,
                            tooltip: selectionEnabled
                                ? 'Turn text selection off'
                                : 'Turn text selection on',
                            selected: selectionEnabled,
                            onPressed: onToggleSelection,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReaderMessage extends StatelessWidget {
  const _ReaderMessage({
    required this.title,
    required this.message,
    required this.actionLabel,
    required this.onAction,
  });

  final String title;
  final String message;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        leading: IconButton(
          tooltip: 'Back',
          onPressed: () => Navigator.maybePop(context),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(AppMetrics.pageInset),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 320),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: AppMetrics.pageTop),
                FilledButton(onPressed: onAction, child: Text(actionLabel)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
