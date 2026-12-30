import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../app/providers.dart';
import '../../app/theme/app_metrics.dart';
import '../../app/theme/theme_tokens.dart';
import '../../core/library/document_library.dart';
import '../../core/models/app_settings.dart';
import '../../core/models/library_document.dart';
import '../../core/models/reading_progress.dart';
import '../../core/pdf/selection_highlight.dart';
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
  bool _rotationChanging = false;
  Future<void>? _rotationFuture;
  int _rotation = 0;
  List<int> _bookmarks = const [];
  String _searchQuery = '';
  int _passwordPrompts = 0;
  int _selectionGeneration = 0;
  List<PdfPageTextRange> _selectionRanges = const [];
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
    _searcher = PdfTextSearcher(
      _controller,
      onNavigateToMatch: _centerSearchMatch,
    );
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
      _rotation = document.rotation;
      _bookmarks = List.of(document.bookmarks);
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

  Future<void> _openLink(PdfLink link) async {
    final destination = link.dest;
    if (destination != null) {
      await _controller.goToDest(destination);
      _scheduleSave();
      return;
    }
    final url = link.url;
    if (url == null ||
        !const {'http', 'https', 'mailto'}.contains(url.scheme)) {
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('Open link?'),
        content: Text('$url'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Open'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    var opened = false;
    try {
      opened = await launchUrl(url, mode: LaunchMode.externalApplication);
    } catch (error, stackTrace) {
      _reportBackgroundError(error, stackTrace);
    }
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open this link.')),
      );
    }
  }

  Future<void> _centerSearchMatch(
    PdfViewerController controller,
    PdfPageTextRange match,
  ) async {
    final rect = controller.calcRectForRectInsidePage(
      pageNumber: match.pageNumber,
      rect: match.bounds,
    );
    await controller.goTo(controller.calcMatrixFor(rect.center));
    _scheduleSave();
  }

  // While search results are showing, any line of the document may be scrolled
  // to mid-screen, so first and last lines are not stuck under the toolbars.
  Matrix4 _normalizeView(
    Matrix4 matrix,
    Size viewSize,
    PdfPageLayout layout,
    PdfViewerController? controller,
  ) {
    final clamped = _controller.calcMatrixForClampedToNearestBoundary(
      matrix,
      viewSize: viewSize,
    );
    if (_searcher.matches.isEmpty) return clamped;
    final centerY = matrix
        .calcVisibleRect(viewSize)
        .center
        .dy
        .clamp(0.0, layout.documentSize.height);
    return clamped.clone()
      ..storage[13] = viewSize.height / 2 - centerY * matrix.zoom;
  }

  void _clearSearch() {
    _searchQuery = '';
    _searcher.resetTextSearch();
    if (_controller.isReady) {
      unawaited(_controller.goTo(_controller.value));
    }
  }

  Future<void> _updateSelection(PdfTextSelection selection) async {
    final generation = ++_selectionGeneration;
    _selectionRanges = const [];
    try {
      final ranges = await selection.getSelectedTextRanges();
      if (!mounted ||
          generation != _selectionGeneration ||
          !_selectionEnabled) {
        return;
      }
      _selectionRanges = ranges;
      _controller.invalidate();
    } catch (error, stackTrace) {
      _reportBackgroundError(error, stackTrace);
    }
  }

  void _paintSelectionGaps(Canvas canvas, Rect pageRect, PdfPage page) {
    if (!_selectionEnabled) return;
    final rects = [
      for (final range in _selectionRanges)
        if (range.pageNumber == page.pageNumber)
          for (final fragment in range.enumerateFragmentBoundingRects())
            fragment.bounds.toRectInDocument(page: page, pageRect: pageRect),
    ];
    if (rects.isEmpty) return;
    final original = Path();
    for (final rect in rects) {
      original.addRect(rect);
    }
    final continuous = Path();
    for (final rect in mergeSelectionRects(
      rects,
      vertical: page.rotation.index.isOdd,
    )) {
      continuous.addRect(rect);
    }
    final color =
        Theme.of(context).textSelectionTheme.selectionColor ??
        DefaultSelectionStyle.of(context).selectionColor ??
        DefaultSelectionStyle.defaultColor;
    canvas.drawPath(
      Path.combine(PathOperation.difference, continuous, original),
      Paint()..color = color,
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
    final progress = _currentProgress();
    final library = ref.read(documentLibraryProvider);
    final documentId = _document!.id;
    final pageCount = _controller.pageCount;
    final save = _pendingSave.then(
      (_) => library.saveProgress(documentId, progress, pageCount: pageCount),
    );
    _pendingSave = save.catchError(_reportBackgroundError);
    return save;
  }

  ReadingProgress _currentProgress() {
    final visible = _controller.visibleRect;
    final cover = _controller.coverScale;
    final pageNumber = (_controller.pageNumber ?? 1).clamp(
      1,
      _controller.pageCount,
    );
    final pageRect = _controller.layout.pageLayouts[pageNumber - 1];
    return ReadingProgress(
      page: pageNumber,
      zoom: _controller.currentZoom,
      zoomRatio: cover > 0 ? _controller.currentZoom / cover : 1,
      offsetX: visible.left,
      offsetY: visible.top,
      pageOffsetX: (visible.left - pageRect.left) / pageRect.width,
      pageOffsetY: (visible.top - pageRect.top) / pageRect.height,
    );
  }

  Future<void> _rotate() async {
    if (!_ready ||
        !_controller.isReady ||
        _rotationChanging ||
        _document == null) {
      return;
    }
    setState(() => _rotationChanging = true);
    final document = _controller.document;
    final progress = _currentProgress();
    final previousRotation = _rotation;
    var changed = false;
    _restoring = true;
    try {
      await _preparePageRotation(document);
      if (!mounted || _isExiting) return;
      document.pages = [
        for (final page in document.pages)
          page.rotatedBy(PdfPageRotation.clockwise90),
      ];
      changed = true;
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted || _isExiting) return;
      await _restoreProgress(_controller, progress);
      final next = (previousRotation + 1) % 4;
      await ref.read(documentLibraryProvider).setRotation(_document!.id, next);
      if (mounted) setState(() => _rotation = next);
    } catch (error, stackTrace) {
      if (changed) {
        document.pages = [
          for (final page in document.pages)
            page.rotatedBy(PdfPageRotation.values[3]),
        ];
      }
      _reportBackgroundError(error, stackTrace);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not rotate this PDF.')),
        );
      }
    } finally {
      _restoring = false;
      if (mounted) {
        setState(() => _rotationChanging = false);
        _scheduleSave();
      }
    }
  }

  Future<void> _preparePageRotation(PdfDocument document) async {
    await document.loadPagesProgressively();
    await document.loadPageMetadata(
      pageNumbers: [
        for (var page = 1; page <= document.pages.length; page++) page,
      ],
    );
  }

  Future<void> _toggleBookmark(int page) async {
    final pages = List<int>.of(_bookmarks);
    if (pages.contains(page)) {
      pages.remove(page);
    } else {
      pages.add(page);
      pages.sort();
    }
    await ref.read(documentLibraryProvider).setBookmarks(_document!.id, pages);
    if (mounted) setState(() => _bookmarks = pages);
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
        // Text input happens in sheets; the page must not resize under them.
        resizeToAvoidBottomInset: false,
        body: Stack(
          children: [
            Padding(
              padding: settings.avoidNotch
                  ? MediaQuery.viewPaddingOf(context).copyWith(bottom: 0)
                  : EdgeInsets.zero,
              child: PdfViewer.file(
                _filePath!,
                controller: _controller,
                initialPageNumber: _savedProgress?.page ?? 1,
                passwordProvider: () => showPdfPasswordDialog(
                  context,
                  incorrectPassword: _passwordPrompts++ > 0,
                ),
                params: PdfViewerParams(
                  backgroundColor: tokens.canvas,
                  pageDropShadow: BoxShadow(
                    color: tokens.pageShadow,
                    blurRadius: 12,
                    spreadRadius: 0,
                    offset: const Offset(0, 2),
                  ),
                  layoutStrategy: layoutStrategy,
                  normalizeMatrix: _normalizeView,
                  linkHandlerParams: PdfLinkHandlerParams(
                    onLinkTap: _openLink,
                    linkColor: Theme.of(context).colorScheme.primary
                        .withValues(alpha: 0.1),
                  ),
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
                    onTextSelectionChange: (selection) =>
                        unawaited(_updateSelection(selection)),
                  ),
                  pagePaintCallbacks: [
                    _searcher.pageTextMatchPaintCallback,
                    _paintSelectionGaps,
                  ],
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
                    var rotationApplied = _rotation == 0;
                    try {
                      if (_rotation != 0) {
                        await _preparePageRotation(document);
                        if (!mounted) return;
                        document.pages = [
                          for (final page in document.pages)
                            page.rotatedBy(PdfPageRotation.values[_rotation]),
                        ];
                        rotationApplied = true;
                      }
                      await WidgetsBinding.instance.endOfFrame;
                      final saved = _savedProgress;
                      if (saved != null) {
                        await _restoreProgress(controller, saved);
                      }
                    } catch (error, stackTrace) {
                      _reportBackgroundError(error, stackTrace);
                      if (mounted && context.mounted) {
                        if (!rotationApplied) setState(() => _rotation = 0);
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Could not restore this PDF view.'),
                          ),
                        );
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
                    final message = error is PdfPasswordException
                        ? 'This PDF needs its password to open. Go back and try again.'
                        : 'This PDF could not be opened. It may be damaged or in an unsupported format. Try importing it again.';
                    return _ReaderMessage(
                      title: _document?.title ?? 'PDF',
                      message: message,
                      actionLabel: 'Back',
                      onAction: () => Navigator.pop(context),
                    );
                  },
                ),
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
              searcher: _searcher,
              hasBookmark: _bookmarks.contains(
                _controller.isReady ? _controller.pageNumber : null,
              ),
              rotationChanging: _rotationChanging || !_ready,
              rotation: _rotation,
              onBack: () async {
                final rotation = _rotationFuture;
                if (rotation != null) await rotation;
                if (!context.mounted) return;
                _isExiting = true;
                _saveDebounce?.cancel();
                await _persistProgress();
                await ref.read(documentLibraryProvider).setLastDocumentId(null);
                await ref.read(libraryProvider.notifier).refresh();
                if (context.mounted) Navigator.pop(context);
              },
              onSearch: () => showSearchSheet(
                context: context,
                searcher: _searcher,
                query: _searchQuery,
                onSearch: (query) => _searchQuery = query,
              ),
              onClearSearch: _clearSearch,
              onBookmarks: () {
                if (!_ready || !_controller.isReady) return;
                showBookmarksSheet(
                  context: context,
                  currentPage: _controller.pageNumber ?? 1,
                  bookmarks: _bookmarks,
                  onToggle: _toggleBookmark,
                  onOpen: (page) => _controller.goToPage(
                    pageNumber: page.clamp(1, _controller.pageCount),
                  ),
                );
              },
              onRotate: () => _rotationFuture = _rotate(),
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
    required this.searcher,
    required this.hasBookmark,
    required this.rotationChanging,
    required this.rotation,
    required this.onBack,
    required this.onSearch,
    required this.onClearSearch,
    required this.onBookmarks,
    required this.onRotate,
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
  final PdfTextSearcher searcher;
  final bool hasBookmark;
  final bool rotationChanging;
  final int rotation;
  final VoidCallback onBack;
  final VoidCallback onSearch;
  final VoidCallback onClearSearch;
  final VoidCallback onBookmarks;
  final VoidCallback onRotate;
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
            ListenableBuilder(
              listenable: searcher,
              builder: (context, _) {
                if (searcher.matches.isEmpty) return const SizedBox.shrink();
                final index = searcher.currentIndex;
                final total = searcher.matches.length;
                return Material(
                  color: barColor,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Flexible(
                        child: Text(
                          'Match ${index == null ? '-' : index + 1} of $total${searcher.isSearchComplete ? '' : '+'}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Previous search match',
                        onPressed: index == 0
                            ? null
                            : () => searcher.goToPrevMatch(),
                        icon: const Icon(Icons.keyboard_arrow_up_rounded),
                      ),
                      IconButton(
                        tooltip: 'Next search match',
                        onPressed: index == total - 1
                            ? null
                            : () => searcher.goToNextMatch(),
                        icon: const Icon(Icons.keyboard_arrow_down_rounded),
                      ),
                      IconButton(
                        tooltip: 'Close search',
                        onPressed: onClearSearch,
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                );
              },
            ),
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
                          Expanded(
                            child: TextButton(
                              style: TextButton.styleFrom(
                                alignment: Alignment.centerLeft,
                              ),
                              onPressed: onJump,
                              child: Text(
                                pageLabel.isEmpty ? 'Page' : pageLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                          Semantics(
                            selected: hasBookmark,
                            child: QuietIconButton(
                              icon: hasBookmark
                                  ? Icons.bookmark_rounded
                                  : Icons.bookmark_outline_rounded,
                              tooltip: 'Bookmarks',
                              selected: hasBookmark,
                              onPressed: onBookmarks,
                            ),
                          ),
                          if (rotationChanging)
                            const Tooltip(
                              message: 'Preparing PDF',
                              child: SizedBox(
                                width: AppMetrics.control,
                                height: AppMetrics.control,
                                child: Center(
                                  child: SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  ),
                                ),
                              ),
                            )
                          else
                            QuietIconButton(
                              icon: Icons.rotate_right_rounded,
                              tooltip: 'Rotate PDF (${rotation * 90} degrees)',
                              onPressed: onRotate,
                            ),
                          QuietIconButton(
                            icon: Icons.tune_rounded,
                            tooltip: 'View options',
                            onPressed: onViewOptions,
                          ),
                          IconButton(
                            tooltip: selectionEnabled
                                ? 'Turn text selection off'
                                : 'Turn text selection on',
                            onPressed: onToggleSelection,
                            isSelected: selectionEnabled,
                            style: IconButton.styleFrom(
                              backgroundColor: selectionEnabled
                                  ? theme.colorScheme.primaryContainer
                                  : null,
                              foregroundColor: selectionEnabled
                                  ? theme.colorScheme.onPrimaryContainer
                                  : theme.colorScheme.onSurface,
                            ),
                            icon: const Icon(Icons.text_fields_rounded),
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
