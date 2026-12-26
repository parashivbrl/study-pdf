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
import '../../core/library/document_library.dart';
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
  bool _controlsLocked = false;
  bool _unlockButtonVisible = false;
  bool _isExiting = false;
  Timer? _saveDebounce;
  Timer? _unlockButtonTimer;
  Future<void> _pendingSave = Future.value();
  ReadingProgress? _savedProgress;
  int _pageCount = 0;
  bool _restoring = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _searcher = PdfTextSearcher(_controller);
    _selectionEnabled = ref.read(settingsProvider).textSelectionEnabled;
    unawaited(
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky),
    );
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _saveDebounce?.cancel();
    _unlockButtonTimer?.cancel();
    final progressSave = _isExiting ? _pendingSave : _persistProgress();
    if (!_isExiting && _controller.isReady && _document != null) {
      final libraryNotifier = ref.read(libraryProvider.notifier);
      unawaited(progressSave.then((_) => libraryNotifier.refresh()));
    } else {
      unawaited(progressSave);
    }
    unawaited(WakelockPlus.disable());
    unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
    _searcher.dispose();
    super.dispose();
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
    if (!mounted) return;
    setState(() {
      _document = document;
      _filePath = path;
      _savedProgress = library.progressFor(document.id);
    });
    unawaited(
      _finishDocumentOpen(library, document).catchError((
        Object error,
        StackTrace stackTrace,
      ) {
        FlutterError.reportError(
          FlutterErrorDetails(exception: error, stack: stackTrace),
        );
      }),
    );
    await _syncWakelock();
  }

  Future<void> _finishDocumentOpen(
    DocumentLibrary library,
    LibraryDocument document,
  ) async {
    await library.setLastDocumentId(document.id);
    if (!mounted || _isExiting) return;
    await library.touch(document);
    if (!mounted || _isExiting) return;
    await ref.read(libraryProvider.notifier).refresh();
    if (!mounted || _isExiting) return;
    unawaited(
      library.ensureThumbnail(document).catchError((
        Object error,
        StackTrace stackTrace,
      ) {
        _reportBackgroundError(error, stackTrace);
      }),
    );
  }

  void _reportBackgroundError(Object error, StackTrace stackTrace) {
    FlutterError.reportError(
      FlutterErrorDetails(exception: error, stack: stackTrace),
    );
  }

  Future<void> _syncWakelock([bool? keepScreenOn]) async {
    final shouldKeepOn =
        keepScreenOn ?? ref.read(settingsProvider).keepScreenOn;
    if (shouldKeepOn) {
      await WakelockPlus.enable();
    } else {
      await WakelockPlus.disable();
    }
  }

  Future<void> _persistProgress() {
    if (!_controller.isReady || _document == null || _restoring) {
      return _pendingSave;
    }
    final visible = _controller.visibleRect;
    final cover = _controller.coverScale;
    final pageNumber = (_controller.pageNumber ?? 1).clamp(
      1,
      _controller.pageCount,
    );
    final pageRect = _controller.layout.pageLayouts[pageNumber - 1];
    final progress = ReadingProgress(
      page: pageNumber,
      zoom: _controller.currentZoom,
      zoomRatio: cover > 0 ? _controller.currentZoom / cover : 1,
      offsetX: visible.left,
      offsetY: visible.top,
      pageOffsetX: (visible.left - pageRect.left) / pageRect.width,
      pageOffsetY: (visible.top - pageRect.top) / pageRect.height,
    );
    final library = ref.read(documentLibraryProvider);
    final documentId = _document!.id;
    final pageCount = _controller.pageCount;
    final save = _pendingSave.then(
      (_) => library.saveProgress(documentId, progress, pageCount: pageCount),
    );
    _pendingSave = save.catchError(_reportBackgroundError);
    return save;
  }

  Future<void> _restoreProgress(
    PdfViewerController controller,
    ReadingProgress saved,
  ) async {
    final target = saved.page.clamp(1, controller.pageCount);
    await controller.goToPage(pageNumber: target, duration: Duration.zero);
    final cover = controller.coverScale;
    final ratio = saved.zoomRatio > 0
        ? saved.zoomRatio
        : (saved.zoom > 0 && cover > 0 ? saved.zoom / cover : 1.0);
    final offsetX = saved.pageOffsetX;
    final offsetY = saved.pageOffsetY;
    if (offsetX != null && offsetY != null) {
      final pageRect = controller.layout.pageLayouts[target - 1];
      await controller.goToPosition(
        documentOffset: Offset(
          pageRect.left + offsetX * pageRect.width,
          pageRect.top + offsetY * pageRect.height,
        ),
        zoom: cover * ratio,
      );
    } else if (ratio != 1) {
      await controller.setZoom(
        controller.visibleRect.center,
        cover * ratio,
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
      _scheduleSave();
      return;
    }
    await controller.zoomUpOnLocalPosition(
      localPosition: details.localPosition,
    );
    _scheduleSave();
  }

  void _lockControls() {
    _unlockButtonTimer?.cancel();
    setState(() {
      _controlsLocked = true;
      _chromeVisible = false;
      _unlockButtonVisible = false;
    });
  }

  void _showUnlockButton() {
    _unlockButtonTimer?.cancel();
    setState(() => _unlockButtonVisible = true);
    _unlockButtonTimer = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _unlockButtonVisible = false);
    });
  }

  void _unlockControls() {
    _unlockButtonTimer?.cancel();
    setState(() {
      _controlsLocked = false;
      _unlockButtonVisible = false;
      _chromeVisible = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(settingsProvider.select((settings) => settings.keepScreenOn), (
      previous,
      next,
    ) {
      unawaited(_syncWakelock(next));
    });

    final settings = ref.watch(settingsProvider);
    final tokens = ThemeTokens.resolve(
      settings: settings,
      platformBrightness: MediaQuery.platformBrightnessOf(context),
    );
    final fitMode = switch (settings.pageFitMode) {
      PageFitMode.width => PdfFitMode.fill,
      PageFitMode.page => PdfFitMode.fit,
    };
    final layoutStrategy = switch (settings.pageLayoutMode) {
      PageLayoutMode.single => SequentialPagesLayout(
        scrollDirection: Axis.vertical,
        fitMode: fitMode,
        margin: AppMetrics.itemGap,
        spacing: AppMetrics.itemGap,
      ),
      PageLayoutMode.twoPage => FacingPagesLayout(
        fitMode: fitMode,
        margin: AppMetrics.itemGap,
        singlePagesFillAvailableWidth: true,
      ),
    };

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
              initialPageNumber: _savedProgress?.page ?? 1,
              passwordProvider: () => showPdfPasswordDialog(context),
              params: PdfViewerParams(
                backgroundColor: tokens.canvas,
                pageDropShadow: BoxShadow(
                  color: tokens.pageShadow,
                  blurRadius: 12,
                  spreadRadius: 0,
                  offset: const Offset(0, 2),
                ),
                layoutStrategy: layoutStrategy,
                panAxis: switch (settings.readerPanMode) {
                  ReaderPanMode.free => PanAxis.free,
                  ReaderPanMode.aligned => PanAxis.aligned,
                  ReaderPanMode.vertical => PanAxis.vertical,
                  ReaderPanMode.horizontal => PanAxis.horizontal,
                },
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
                  _pageCount = document.pages.length;
                  unawaited(
                    document
                        .loadOutline()
                        .then((outline) {
                          if (mounted) setState(() => _outline = outline);
                        })
                        .catchError((Object error, StackTrace stackTrace) {
                          _reportBackgroundError(error, stackTrace);
                        }),
                  );
                  try {
                    await WidgetsBinding.instance.endOfFrame;
                    final saved = _savedProgress;
                    if (saved != null) {
                      await _restoreProgress(controller, saved);
                    }
                  } finally {
                    _restoring = false;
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
                    if (_controlsLocked) {
                      _showUnlockButton();
                    } else {
                      setState(() => _chromeVisible = !_chromeVisible);
                    }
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
              controlsLocked: _controlsLocked,
              pageLabel: _ready
                  ? '${_controller.pageNumber ?? 1} / $_pageCount'
                  : '',
              selectionEnabled: _selectionEnabled,
              onBack: () async {
                _isExiting = true;
                _saveDebounce?.cancel();
                await _persistProgress();
                await ref.read(documentLibraryProvider).setLastDocumentId(null);
                await ref.read(libraryProvider.notifier).refresh();
                if (context.mounted) Navigator.pop(context);
              },
              onSearch: () =>
                  showSearchSheet(context: context, searcher: _searcher),
              onLockControls: _lockControls,
              onViewOptions: () => showReaderViewOptionsSheet(context: context),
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
                await _controller.goToPage(
                  pageNumber: clamped,
                  duration: Duration.zero,
                );
                _scheduleSave();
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
            if (_controlsLocked)
              Positioned.fill(
                child: IgnorePointer(
                  ignoring: !_unlockButtonVisible,
                  child: AnimatedOpacity(
                    duration: AppMetrics.fast,
                    opacity: _unlockButtonVisible ? 1 : 0,
                    child: Align(
                      alignment: Alignment.topRight,
                      child: Padding(
                        padding: EdgeInsets.only(
                          top:
                              MediaQuery.viewPaddingOf(context).top +
                              AppMetrics.tightGap,
                          right:
                              MediaQuery.viewPaddingOf(context).right +
                              AppMetrics.tightGap,
                        ),
                        child: IconButton.filledTonal(
                          tooltip: 'Unlock reader controls',
                          onPressed: _unlockControls,
                          icon: const Icon(Icons.lock_open_rounded),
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

class _ReaderChrome extends StatelessWidget {
  const _ReaderChrome({
    required this.visible,
    required this.title,
    required this.controlsLocked,
    required this.pageLabel,
    required this.selectionEnabled,
    required this.onBack,
    required this.onSearch,
    required this.onLockControls,
    required this.onViewOptions,
    required this.onOutline,
    required this.onThumbnails,
    required this.onJump,
    required this.onToggleSelection,
  });

  final bool visible;
  final String title;
  final bool controlsLocked;
  final String pageLabel;
  final bool selectionEnabled;
  final VoidCallback onBack;
  final VoidCallback onSearch;
  final VoidCallback onLockControls;
  final VoidCallback onViewOptions;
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
                          QuietIconButton(
                            icon: controlsLocked
                                ? Icons.lock_rounded
                                : Icons.lock_outline_rounded,
                            tooltip: 'Lock controls',
                            onPressed: onLockControls,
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
                            icon: Icons.tune_rounded,
                            tooltip: 'View options',
                            onPressed: onViewOptions,
                          ),
                          Tooltip(
                            message: selectionEnabled
                                ? 'Turn text selection off'
                                : 'Turn text selection on',
                            child: TextButton.icon(
                              onPressed: onToggleSelection,
                              style: TextButton.styleFrom(
                                backgroundColor: selectionEnabled
                                    ? theme.colorScheme.primaryContainer
                                    : null,
                                foregroundColor: selectionEnabled
                                    ? theme.colorScheme.onPrimaryContainer
                                    : theme.colorScheme.onSurface,
                              ),
                              icon: const Icon(Icons.text_fields_rounded),
                              label: Text(
                                selectionEnabled ? 'Text on' : 'Text off',
                              ),
                            ),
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
