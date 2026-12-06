import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../app/theme/app_theme.dart';
import '../../app/theme/page_colour.dart';
import '../../app/theme/tokens.dart';
import '../../core/storage/tables.dart';
import '../../core/util/logger.dart';
import '../../l10n/app_localizations.dart';
import '../../core/pdf/pdf_service.dart';
import '../bookmarks/bookmarks_controller.dart';
import '../library/library_repository.dart';
import '../library/thumbnail_cache.dart';
import '../opening/open_document.dart';
import '../outline/outline_sheet.dart';
import '../search/reader_search_bar.dart';
import '../settings/keep_screen_on_provider.dart';
import '../settings/reading_defaults_provider.dart';
import '../thumbnails/thumbnails_screen.dart';
import 'document_info_sheet.dart';
import 'document_printer.dart';
import 'go_to_page_dialog.dart';
import 'page_colour_sheet.dart';
import 'page_export.dart';
import 'page_layouts.dart';
import 'page_rail.dart';
import 'reading_progress_line.dart';
import 'reader_controller.dart';

/// The reader. Its parts are separate widgets so that a page change only
/// rebuilds the page counter, never the `PdfViewer` (PLAN.md, rule 5).
class ReaderScreen extends ConsumerStatefulWidget {
  const ReaderScreen({super.key, required this.document});

  final OpenedDocument document;

  @override
  ConsumerState<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends ConsumerState<ReaderScreen> {
  // The document was opened by the pipeline; this screen owns it from now on
  // and disposes it, so the ref must not dispose it too.
  late final _documentRef = PdfDocumentRefDirect(
    widget.document.pdf.document,
    autoDispose: false,
  );

  /// The controller of the viewer currently on screen. A new viewer (and
  /// controller) is made when the mode or fit changes; see [_Viewer].
  final _viewerController = ValueNotifier<PdfViewerController?>(null);

  /// The pages as stored in the file. View rotation always starts from
  /// these, so rotating four times returns exactly to them.
  late final List<PdfPage> _originalPages = List.of(
    widget.document.pdf.document.pages,
  );

  /// Loaded the first time the contents are opened.
  Future<List<PdfOutlineNode>>? _outline;

  ReaderController get _reader =>
      ref.read(readerProvider(widget.document).notifier);

  // Captured up front: `ref` can't be used in dispose(), where the position
  // is saved one last time.
  late final LibraryRepository _library = ref.read(libraryRepositoryProvider);
  late final AppLogger _logger = ref.read(loggerProvider);
  late final ReaderController _readerNotifier;
  late ReaderState _latest;

  Timer? _saveTimer;
  late final AppLifecycleListener _lifecycle;

  /// The saved zoom, restored once by the first viewer.
  double? _zoomToRestore;

  /// Search runs on the viewer's controller, so a new viewer (after a mode,
  /// fit or rotation change) gets a new searcher; see [_onViewerChanged].
  final _searcher = ValueNotifier<PdfTextSearcher?>(null);
  String _query = '';

  /// Starting a search is one jump: Back returns to where reading was.
  bool _searchJumpRecorded = false;

  @override
  void initState() {
    super.initState();
    if (ref.read(keepScreenOnProvider)) WakelockPlus.enable();
    _zoomToRestore = widget.document.position.zoomRatio;
    // Keeps the reader state alive for this screen and saves the position a
    // second after the page or mode stops changing.
    ref.listenManual(readerProvider(widget.document), (_, state) {
      _latest = state;
      _scheduleSave();
    }, fireImmediately: true);
    _readerNotifier = ref.read(readerProvider(widget.document).notifier);
    // Going to the background may be the last chance before Android kills
    // the app, so save at once.
    _lifecycle = AppLifecycleListener(onHide: _saveNow);
    _quietly(_library.setReading(widget.document.hash));
    _viewerController.addListener(_onViewerChanged);
    // After the first page is on screen, so it never delays reading.
    WidgetsBinding.instance.addPostFrameCallback((_) => _makeThumbnail());
  }

  /// Saves a small picture of page 1 for the Recent list, once per document.
  void _makeThumbnail() {
    final cache = ref.read(thumbnailCacheProvider);
    final pdf = ref.read(pdfServiceProvider);
    final hash = widget.document.hash;
    _quietly(() async {
      if (!cache.has(hash)) {
        final png = await pdf.renderThumbnailPng(widget.document.pdf.document);
        if (png == null || !mounted) return;
        await cache.save(hash, png);
      }
      await _library.setThumbPath(hash, cache.fileFor(hash).path);
    }());
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _saveNow();
    // Leaving the reader on purpose: don't reopen this file on next start.
    _quietly(_library.clearReading());
    WakelockPlus.disable();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    _viewerController.removeListener(_onViewerChanged);
    _viewerController.dispose();
    _searcher.value?.dispose();
    _searcher.dispose();
    widget.document.pdf.document.dispose();
    super.dispose();
  }

  void _scheduleSave() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(seconds: 1), _saveNow);
  }

  void _saveNow() {
    _saveTimer?.cancel();
    _saveTimer = null;
    _quietly(
      _library.saveReadingPosition(
        widget.document.hash,
        page: _latest.pageNumber,
        zoomRatio: _readerNotifier.zoomRatio,
        mode: _latest.mode,
      ),
    );
  }

  /// Saving is best effort: a failure is logged, never shown.
  void _quietly(Future<void> work) => work.catchError(
    (Object e, StackTrace stack) => _logger.error(e, stack, context: 'reader'),
  );

  double? _takeZoomToRestore() {
    final zoom = _zoomToRestore;
    _zoomToRestore = null;
    return zoom;
  }

  /// Whether pages show in pairs right now (see [readerPageLayout]).
  bool get _twoPages =>
      ref.read(twoPagesProvider) && isWideWindow(MediaQuery.sizeOf(context));

  /// Remembers the current place for Back, then runs [go].
  Future<void> _jump(Future<void> Function(PdfViewerController c) go) async {
    final controller = _viewerController.value;
    if (controller == null || !controller.isReady) return;
    final state = ref.read(readerProvider(widget.document));
    _reader.recordJump(
      ReaderJump(
        pageNumber: state.pageNumber,
        viewMatrix: controller.value.clone(),
        layout: state.layoutWith(twoPages: _twoPages),
      ),
    );
    await go(controller);
  }

  /// Back after a jump: return to exactly where the reader was, or to that
  /// page if the layout has changed since (mode, fit, rotation, or pages
  /// in pairs).
  Future<void> _goBack() async {
    final jump = _reader.popJump();
    final controller = _viewerController.value;
    if (jump == null || controller == null) return;
    final now = ref
        .read(readerProvider(widget.document))
        .layoutWith(twoPages: _twoPages);
    if (jump.layout == now) {
      await controller.goTo(jump.viewMatrix);
    } else {
      await controller.goToPage(pageNumber: jump.pageNumber);
    }
  }

  Future<void> _goToPage() async {
    final page = await showGoToPageDialog(
      context,
      pageCount: widget.document.pdf.pageCount,
    );
    if (page != null) await _jump((c) => c.goToPage(pageNumber: page));
  }

  /// The page rail: one jump per drag (so Back returns to where the drag
  /// began), then straight to each page it reports.
  void _onScrubStart() => _jump((_) async {});

  void _onScrub(int page) => _viewerController.value?.goToPage(
    pageNumber: page,
    duration: Duration.zero,
  );

  void _onViewerChanged() {
    final controller = _viewerController.value;
    final old = _searcher.value;
    _searcher.value = controller == null ? null : PdfTextSearcher(controller);
    old?.dispose();
    // Keep an ongoing search going on the new viewer, without jumping.
    if (_query.isNotEmpty) _runSearch(goToFirstMatch: false);
  }

  void _openSearch() => _reader.setSearchOpen(true);

  void _closeSearch() {
    _query = '';
    _searchJumpRecorded = false;
    _searcher.value?.resetTextSearch(); // also clears the highlights
    _reader.setSearchOpen(false);
  }

  void _onSearchQuery(String query) {
    _query = query.trim();
    if (_query.isEmpty) {
      _searcher.value?.resetTextSearch();
      return;
    }
    if (!_searchJumpRecorded) {
      _searchJumpRecorded = true;
      _jump((_) async {}); // remembers the reading place for Back
    }
    _runSearch(goToFirstMatch: true);
  }

  void _runSearch({required bool goToFirstMatch}) {
    if (!widget.document.pdf.hasTextLayer) return;
    _searcher.value?.startTextSearch(
      _query,
      caseInsensitive: true,
      goToFirstMatch: goToFirstMatch,
      // From where the reader is, wrapping round to the start.
      startPageNumber: ref.read(readerProvider(widget.document)).pageNumber,
      maxResults: maxSearchResults,
    );
  }

  /// Draws the search highlights on each page (yellow; the current match
  /// orange). The viewer calls this; the searcher may be replaced.
  void _paintSearchMatches(Canvas canvas, Rect pageRect, PdfPage page) =>
      _searcher.value?.pageTextMatchPaintCallback(canvas, pageRect, page);

  Future<void> _showThumbnails() async {
    final page = await showThumbnails(
      context,
      document: widget.document.pdf.document,
      currentPage: ref.read(readerProvider(widget.document)).pageNumber,
    );
    if (page != null) await _jump((c) => c.goToPage(pageNumber: page));
  }

  Future<void> _share() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await sharePdf(
        path: widget.document.path,
        displayName: widget.document.displayName,
      );
    } on Object catch (e, stack) {
      _logger.error(e, stack, context: 'share pdf');
      messenger.showSnackBar(SnackBar(content: Text(l10n.shareFailed)));
    }
  }

  /// The page being read, as shown (rotation included), in its own colours.
  Future<void> _savePageImage() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final page = ref.read(readerProvider(widget.document)).pageNumber;
    String? saved;
    try {
      saved = await ref
          .read(pageImageSaverProvider)
          .save(
            widget.document.pdf.document,
            displayName: widget.document.displayName,
            page: page,
          );
    } on Object catch (e, stack) {
      _logger.error(e, stack, context: 'save page image');
    }
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          saved != null ? l10n.pageImageSaved(saved) : l10n.pageImageFailed,
        ),
      ),
    );
  }

  /// True while a print copy is being written, so a second tap waits.
  bool _printing = false;

  /// Prints the document as shown (rotation included).
  Future<void> _print() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    if (!widget.document.pdf.allowsPrinting) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.printNotAllowed)));
      return;
    }
    if (_printing) return;
    _printing = true;
    try {
      await ref
          .read(documentPrinterProvider)
          .print(
            widget.document,
            rotated:
                ref.read(readerProvider(widget.document)).rotationTurns != 0,
          );
    } on Object catch (e, stack) {
      _logger.error(e, stack, context: 'print');
      messenger.showSnackBar(SnackBar(content: Text(l10n.printFailed)));
    } finally {
      _printing = false;
    }
  }

  Future<void> _showInfo() async {
    final info = await DocumentInfo.of(widget.document);
    if (mounted) await showDocumentInfoSheet(context, info);
  }

  Future<void> _showContents() async {
    final outline = _outline ??= widget.document.pdf.document.loadOutline();
    final hash = widget.document.hash;
    // Without a table of contents, open straight on the bookmarks.
    final hasOutline = await outline.then(
      (nodes) => nodes.isNotEmpty,
      onError: (_) => false,
    );
    final hasBookmarks = (await ref.read(bookmarksProvider(hash).future))
        .isNotEmpty;
    if (!mounted) return;
    final choice = await showContentsSheet(
      context,
      outline: outline,
      documentHash: hash,
      startOnBookmarks: !hasOutline && hasBookmarks,
    );
    switch (choice) {
      case GoToDest(:final dest):
        await _jump((c) => c.goToDest(dest));
      case GoToBookmark(:final page):
        await _jump((c) => c.goToPage(pageNumber: page));
      case null:
        break;
    }
  }

  void _onLinkTap(PdfLink link) {
    final dest = link.dest;
    final url = link.url;
    if (dest != null) {
      _jump((c) => c.goToDest(dest));
    } else if (url != null) {
      _openWebLink(url);
    }
  }

  /// Web links leave the app, so ask first (PLAN.md, Phase 3).
  Future<void> _openWebLink(Uri url) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    void cannotOpen() =>
        messenger.showSnackBar(SnackBar(content: Text(l10n.linkCannotOpen)));

    if (!isOpenableLink(url)) return cannotOpen();
    final open = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.openLinkTitle),
        content: Text(l10n.openLinkBody(url.toString())),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.openLinkOpen),
          ),
        ],
      ),
    );
    if (open != true) return;
    try {
      if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
        cannotOpen();
      }
    } on PlatformException {
      cannotOpen();
    }
  }

  @override
  Widget build(BuildContext context) {
    // Full screen while the bars are hidden. `listen` reacts without
    // rebuilding this widget.
    ref.listen(
      readerProvider(widget.document).select((s) => s.barsVisible),
      (_, visible) => SystemChrome.setEnabledSystemUIMode(
        visible ? SystemUiMode.edgeToEdge : SystemUiMode.immersiveSticky,
      ),
    );
    // View-only rotation: swap in rotated copies of the original pages.
    // Nothing is written to the file.
    ref.listen(
      readerProvider(widget.document).select((s) => s.rotationTurns),
      (_, turns) => widget.document.pdf.document.pages = [
        for (final page in _originalPages)
          page.rotatedBy(PdfPageRotation.values[turns]),
      ],
    );
    return _BackStepsThroughJumps(
      document: widget.document,
      onBack: _goBack,
      onCloseSearch: _closeSearch,
      child: Scaffold(
        body: Stack(
          children: [
            Positioned.fill(
              child: _Viewer(
                document: widget.document,
                documentRef: _documentRef,
                controllerSlot: _viewerController,
                onLinkTap: _onLinkTap,
                onViewChanged: _scheduleSave,
                takeZoomToRestore: _takeZoomToRestore,
                paintSearchMatches: _paintSearchMatches,
              ),
            ),
            Positioned(
              top: ReaderInsets.of(context).top + Tokens.space2,
              bottom: ReaderInsets.of(context).bottom + Tokens.space2,
              right: 0,
              width: PageRail.width,
              child: _Rail(
                document: widget.document,
                onScrubStart: _onScrubStart,
                onScrub: _onScrub,
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: _BottomBar(
                document: widget.document,
                onGoToPage: _goToPage,
                onShowContents: _showContents,
                onShowThumbnails: _showThumbnails,
              ),
            ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: _TopBar(
                document: widget.document,
                onShowInfo: _showInfo,
                onShare: _share,
                onSavePageImage: _savePageImage,
                onPrint: _print,
                onOpenSearch: _openSearch,
                searchBar: ReaderSearchBar(
                  searcher: _searcher,
                  hasTextLayer: widget.document.pdf.hasTextLayer,
                  onQuery: _onSearchQuery,
                  onPrevious: () => _searcher.value?.goToPrevMatch(),
                  onNext: () => _searcher.value?.goToNextMatch(),
                  onClose: _closeSearch,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Back first closes search, then returns through jumps (to where the
/// reader was before each one), and only then leaves the reader.
class _BackStepsThroughJumps extends ConsumerWidget {
  const _BackStepsThroughJumps({
    required this.document,
    required this.onBack,
    required this.onCloseSearch,
    required this.child,
  });

  final OpenedDocument document;
  final VoidCallback onBack;
  final VoidCallback onCloseSearch;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = readerProvider(document);
    final depth = ref.watch(provider.select((s) => s.historyDepth));
    final searching = ref.watch(provider.select((s) => s.searchOpen));
    // [child] is the same widget each time, so this rebuild doesn't reach
    // the PdfViewer inside it.
    return PopScope(
      canPop: depth == 0 && !searching,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        searching ? onCloseSearch() : onBack();
      },
      child: child,
    );
  }
}

/// The `PdfViewer`. Rebuilt only when the mode, fit, rotation or pairing of
/// pages changes, or the window changes size (which relays it out anyway).
class _Viewer extends ConsumerWidget {
  const _Viewer({
    required this.document,
    required this.documentRef,
    required this.controllerSlot,
    required this.onLinkTap,
    required this.onViewChanged,
    required this.takeZoomToRestore,
    required this.paintSearchMatches,
  });

  final OpenedDocument document;
  final PdfDocumentRef documentRef;
  final ValueNotifier<PdfViewerController?> controllerSlot;
  final ValueChanged<PdfLink> onLinkTap;
  final VoidCallback onViewChanged;
  final double? Function() takeZoomToRestore;
  final PdfViewerPagePaintCallback paintSearchMatches;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = readerProvider(document);
    final mode = ref.watch(provider.select((s) => s.mode));
    final fit = ref.watch(provider.select((s) => s.effectiveFit));
    // Rotation changes the pages' shape; a fresh viewer fits them anew
    // (the old one would keep its zoom and cut the page off).
    final turns = ref.watch(provider.select((s) => s.rotationTurns));
    final twoPages =
        ref.watch(twoPagesProvider) && isWideWindow(MediaQuery.sizeOf(context));
    // Changing these repaints the pages; it doesn't need a new viewer.
    final pageColour = ref.watch(pageColourProvider);
    return _ViewerInstance(
      // A new key makes a new viewer with its own controller. pdfrx detaches
      // a controller when its old viewer is disposed, so one controller
      // can't be handed from viewer to viewer.
      key: ValueKey((mode, fit, turns, twoPages)),
      document: document,
      documentRef: documentRef,
      controllerSlot: controllerSlot,
      onLinkTap: onLinkTap,
      onViewChanged: onViewChanged,
      takeZoomToRestore: takeZoomToRestore,
      paintSearchMatches: paintSearchMatches,
      mode: mode,
      fit: fit,
      twoPages: twoPages,
      pageColour: pageColour,
      initialPage: ref.read(provider).pageNumber,
    );
  }
}

class _ViewerInstance extends ConsumerStatefulWidget {
  const _ViewerInstance({
    super.key,
    required this.document,
    required this.documentRef,
    required this.controllerSlot,
    required this.onLinkTap,
    required this.onViewChanged,
    required this.takeZoomToRestore,
    required this.paintSearchMatches,
    required this.mode,
    required this.fit,
    required this.twoPages,
    required this.pageColour,
    required this.initialPage,
  });

  final OpenedDocument document;
  final PdfDocumentRef documentRef;
  final ValueNotifier<PdfViewerController?> controllerSlot;
  final ValueChanged<PdfLink> onLinkTap;
  final VoidCallback onViewChanged;
  final double? Function() takeZoomToRestore;
  final PdfViewerPagePaintCallback paintSearchMatches;
  final ScrollMode mode;
  final ReaderFit fit;
  final bool twoPages;
  final PageColour pageColour;
  final int initialPage;

  @override
  ConsumerState<_ViewerInstance> createState() => _ViewerInstanceState();
}

class _ViewerInstanceState extends ConsumerState<_ViewerInstance> {
  final _controller = PdfViewerController();

  @override
  void initState() {
    super.initState();
    widget.controllerSlot.value = _controller;
    _controller.addListener(_onViewMatrixChanged);
  }

  @override
  void dispose() {
    _controller.removeListener(_onViewMatrixChanged);
    super.dispose();
  }

  /// Every scroll or zoom: note the zoom relative to the fit, and let the
  /// screen schedule a save.
  void _onViewMatrixChanged() {
    if (!_controller.isReady) return;
    final home = _controller.coverScale;
    if (home > 0) {
      ref.read(readerProvider(widget.document).notifier).zoomRatio =
          _controller.currentZoom / home;
    }
    widget.onViewChanged();
  }

  /// Zooms back in to the saved zoom once the first viewer is ready.
  void _onViewerReady(PdfDocument document, PdfViewerController controller) {
    final ratio = widget.takeZoomToRestore();
    if (ratio == null || ratio < 1.05) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final size = controller.viewSize;
      controller.zoomOnLocalPosition(
        localPosition: Offset(size.width / 2, size.height / 2),
        newZoom: controller.coverScale * ratio,
        duration: Duration.zero,
      );
    });
  }

  /// Long-press selects text (pdfrx). Its menu already has Copy and Select
  /// all; this adds Share, when the PDF allows copying its text.
  void _addShareToMenu(
    PdfViewerContextMenuBuilderParams params,
    List<ContextMenuButtonItem> items,
  ) {
    final selection = params.textSelectionDelegate;
    if (!selection.hasSelectedText || !selection.isCopyAllowed) return;
    items.add(
      ContextMenuButtonItem(
        label: AppLocalizations.of(context).shareText,
        onPressed: () async {
          final text = await selection.getSelectedText();
          params.dismissContextMenu();
          if (text.trim().isEmpty) return;
          await SharePlus.instance.share(ShareParams(text: text));
        },
      ),
    );
  }

  bool _onTap(
    BuildContext context,
    PdfViewerController controller,
    PdfViewerGeneralTapHandlerDetails details,
  ) {
    switch (details.type) {
      case PdfViewerGeneralTapType.tap:
        // A tap with text selected only clears the selection (returning
        // true stops pdfrx doing it, so we do it here).
        final selection = controller.textSelectionDelegate;
        if (selection.hasSelectedText) {
          selection.clearTextSelection();
          return true;
        }
        // Links are handled before this is called, so a tap on a link
        // never toggles the bars. With TalkBack on the bars stay: tapping
        // the page to bring them back isn't something TalkBack users can
        // easily do.
        if (MediaQuery.accessibleNavigationOf(context)) return true;
        ref.read(readerProvider(widget.document).notifier).toggleBars();
        return true;
      case PdfViewerGeneralTapType.doubleTap:
        // coverScale is the "home" zoom of the current fit.
        final home = controller.coverScale;
        final zoomedIn = controller.currentZoom > home * 1.1;
        controller.zoomOnLocalPosition(
          localPosition: details.localPosition,
          newZoom: zoomedIn ? home : home * 2.5,
        );
        return true;
      default:
        return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final paged = widget.mode == ScrollMode.paged;
    final decor = PageWickDecor.of(context);
    // Room for the bars before the first page and after the last, so they
    // don't cover them.
    final bars = ReaderInsets.of(context);
    return PdfViewer(
      widget.documentRef,
      controller: _controller,
      initialPageNumber: widget.initialPage,
      params: PdfViewerParams(
        boundaryMargin: paged
            ? null
            : EdgeInsets.only(top: bars.top, bottom: bars.bottom),
        backgroundColor: decor.readerBackdrop,
        pageDropShadow: decor.pageShadow,
        pageImageColorFilter: widget.pageColour.filter,
        layoutStrategy: readerPageLayout(
          widget.mode,
          widget.fit,
          twoPages: widget.twoPages,
        ),
        paging: paged ? const PdfPaging() : null,
        onPageChanged: (page) {
          if (page != null) {
            ref.read(readerProvider(widget.document).notifier).setPage(page);
          }
        },
        onGeneralTap: _onTap,
        onViewerReady: _onViewerReady,
        pagePaintCallbacks: [widget.paintSearchMatches],
        customizeContextMenuItems: _addShareToMenu,
        linkHandlerParams: PdfLinkHandlerParams(onLinkTap: widget.onLinkTap),
      ),
    );
  }
}

/// How much of the screen the reader's bars cover, top and bottom.
///
/// Read from the window, not MediaQuery: MediaQuery's padding changes when
/// the bars hide (full screen), and every PdfViewer rebuild relays it out.
class ReaderInsets {
  const ReaderInsets(this.top, this.bottom);

  final double top;
  final double bottom;

  static ReaderInsets of(BuildContext context) {
    final view = View.of(context);
    final ratio = view.devicePixelRatio;
    return ReaderInsets(
      view.viewPadding.top / ratio + kToolbarHeight,
      view.viewPadding.bottom / ratio + _BottomBar.height,
    );
  }
}

/// Slides a bar off its edge when the reader goes full screen.
class _SlidingBar extends StatelessWidget {
  const _SlidingBar({
    required this.visible,
    required this.hiddenOffset,
    required this.child,
  });

  final bool visible;
  final Offset hiddenOffset;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return IgnorePointer(
      ignoring: !visible,
      child: AnimatedSlide(
        offset: visible ? Offset.zero : hiddenOffset,
        duration: still ? Duration.zero : Tokens.barSlide,
        curve: Easing.standard,
        child: child,
      ),
    );
  }
}

/// File name, search and the ⋮ menu. Slides up in full screen.
class _TopBar extends ConsumerWidget {
  const _TopBar({
    required this.document,
    required this.onShowInfo,
    required this.onShare,
    required this.onSavePageImage,
    required this.onPrint,
    required this.onOpenSearch,
    required this.searchBar,
  });

  final OpenedDocument document;
  final VoidCallback onShowInfo;
  final VoidCallback onShare;
  final VoidCallback onSavePageImage;
  final VoidCallback onPrint;
  final VoidCallback onOpenSearch;

  /// Shown instead of the title and buttons while searching.
  final Widget searchBar;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = readerProvider(document);
    final visible = ref.watch(provider.select((s) => s.barsVisible));
    final searching = ref.watch(provider.select((s) => s.searchOpen));
    final decor = PageWickDecor.of(context);
    return _SlidingBar(
      visible: visible,
      hiddenOffset: const Offset(0, -1),
      child: AppBar(
        backgroundColor: decor.barBackground,
        foregroundColor: decor.onBar,
        automaticallyImplyLeading: !searching,
        titleSpacing: searching ? 0 : null,
        title: searching
            ? searchBar
            : Text(
                document.displayName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: decor.documentTitle.copyWith(
                  fontSize: 18,
                  color: decor.onBar,
                ),
              ),
        actions: searching
            ? null
            : [
                _BookmarkButton(document: document),
                IconButton(
                  icon: const Icon(Icons.search),
                  tooltip: AppLocalizations.of(context).searchTooltip,
                  onPressed: onOpenSearch,
                ),
                _MoreButton(
                  document: document,
                  onShowInfo: onShowInfo,
                  onShare: onShare,
                  onSavePageImage: onSavePageImage,
                  onPrint: onPrint,
                ),
              ],
      ),
    );
  }
}

/// Bookmarks the page being read, or removes its bookmark. Filled in brass
/// while the page is bookmarked.
class _BookmarkButton extends ConsumerWidget {
  const _BookmarkButton({required this.document});

  final OpenedDocument document;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final page = ref.watch(
      readerProvider(document).select((s) => s.pageNumber),
    );
    final provider = bookmarksProvider(document.hash);
    final marked = ref.watch(
      provider.select((pages) => pages.value?.contains(page) ?? false),
    );
    return IconButton(
      isSelected: marked,
      icon: const Icon(Icons.bookmark_border),
      selectedIcon: Icon(
        Icons.bookmark,
        color: PageWickDecor.of(context).barMark,
      ),
      tooltip: marked ? l10n.bookmarkRemove : l10n.bookmarkAdd,
      onPressed: () => ref.read(provider.notifier).toggle(page),
    );
  }
}

/// Contents, pages, the page counter and page colour, with the reading
/// progress drawn along its top edge. Slides down in full screen.
class _BottomBar extends ConsumerWidget {
  const _BottomBar({
    required this.document,
    required this.onGoToPage,
    required this.onShowContents,
    required this.onShowThumbnails,
  });

  /// The progress line plus the row of buttons (without the system's
  /// navigation bar below it).
  static const height = _ProgressLine.height + 56;

  /// The wider side of the bar: the gap and two 48 dp buttons on the left.
  static const _sideWidth = Tokens.space1 + 48.0 * 2;

  final OpenedDocument document;
  final VoidCallback onGoToPage;
  final VoidCallback onShowContents;
  final VoidCallback onShowThumbnails;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final decor = PageWickDecor.of(context);
    final visible = ref.watch(
      readerProvider(document).select((s) => s.barsVisible),
    );
    return _SlidingBar(
      visible: visible,
      hiddenOffset: const Offset(0, 1),
      child: Material(
        color: decor.barBackground,
        child: SafeArea(
          top: false,
          child: IconButtonTheme(
            data: IconButtonThemeData(
              style: IconButton.styleFrom(foregroundColor: decor.onBar),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _ProgressLine(document: document),
                SizedBox(
                  height: height - _ProgressLine.height,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const SizedBox(width: Tokens.space1),
                            IconButton(
                              icon: const Icon(Icons.toc),
                              tooltip: l10n.contentsTooltip,
                              onPressed: onShowContents,
                            ),
                            IconButton(
                              icon: const Icon(Icons.grid_view),
                              tooltip: l10n.pagesTooltip,
                              onPressed: onShowThumbnails,
                            ),
                          ],
                        ),
                      ),
                      // Centred, but never under the buttons on either side:
                      // at 200% text on a narrow phone "1000 / 1000" would
                      // reach them, so then it shrinks to fit instead.
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: _sideWidth,
                        ),
                        child: Center(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: _PageIndicator(
                              document: document,
                              onTap: onGoToPage,
                            ),
                          ),
                        ),
                      ),
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: Padding(
                          padding: const EdgeInsetsDirectional.only(
                            end: Tokens.space1,
                          ),
                          child: IconButton(
                            icon: const Icon(Icons.contrast),
                            tooltip: l10n.pageColourTitle,
                            onPressed: () => showPageColourSheet(context),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// How far through the document the reader is: the same brass line as in
/// Recent. Rebuilds on page changes, but only itself.
class _ProgressLine extends ConsumerWidget {
  const _ProgressLine({required this.document});

  static const height = ReadingProgressLine.height;

  final OpenedDocument document;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final decor = PageWickDecor.of(context);
    final page = ref.watch(
      readerProvider(document).select((s) => s.pageNumber),
    );
    final count = document.pdf.pageCount;
    return ReadingProgressLine(
      progress: count == 0 ? 0 : page / count,
      fill: decor.barMark,
      track: decor.onBar.withValues(alpha: 0.16),
    );
  }
}

/// "12 / 240". Tapping it opens Go to page.
class _PageIndicator extends ConsumerWidget {
  const _PageIndicator({required this.document, required this.onTap});

  final OpenedDocument document;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final decor = PageWickDecor.of(context);
    final page = ref.watch(
      readerProvider(document).select((s) => s.pageNumber),
    );
    return Tooltip(
      message: l10n.goToPageTitle,
      child: TextButton(
        style: TextButton.styleFrom(
          foregroundColor: decor.onBar,
          minimumSize: const Size(88, 48),
          textStyle: Theme.of(context).textTheme.titleSmall
              ?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
        ),
        onPressed: onTap,
        child: Text(
          l10n.pageIndicator(page, document.pdf.pageCount),
          // "Page 12 of 240", not "12 slash 240".
          semanticsLabel: l10n.pageOfCount(page, document.pdf.pageCount),
        ),
      ),
    );
  }
}

/// The page rail, fed with the current page and whether the bars show.
/// Rebuilds on page changes, but only itself.
class _Rail extends ConsumerWidget {
  const _Rail({
    required this.document,
    required this.onScrubStart,
    required this.onScrub,
  });

  final OpenedDocument document;
  final VoidCallback onScrubStart;
  final ValueChanged<int> onScrub;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = readerProvider(document);
    final page = ref.watch(provider.select((s) => s.pageNumber));
    final bars = ref.watch(provider.select((s) => s.barsVisible));
    final filter = ref.watch(pageColourProvider).filter;
    return PageRail(
      pageCount: document.pdf.pageCount,
      pageNumber: page,
      barsVisible: bars,
      onScrubStart: onScrubStart,
      onScrub: onScrub,
      preview: (context, page) {
        Widget preview = PdfPageView(
          document: document.pdf.document,
          pageNumber: page,
          // Small and quick: it changes as fast as the finger moves.
          maximumDpi: 36,
          backgroundColor: Colors.white,
        );
        if (filter != null) {
          preview = ColorFiltered(colorFilter: filter, child: preview);
        }
        return preview;
      },
    );
  }
}

/// View options, rotation, sharing, printing and document info, behind one ⋮ button so
/// the top bar stays uncluttered on narrow phones.
class _MoreButton extends ConsumerWidget {
  const _MoreButton({
    required this.document,
    required this.onShowInfo,
    required this.onShare,
    required this.onSavePageImage,
    required this.onPrint,
  });

  final OpenedDocument document;
  final VoidCallback onShowInfo;
  final VoidCallback onShare;
  final VoidCallback onSavePageImage;
  final VoidCallback onPrint;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final provider = readerProvider(document);
    final state = ref.watch(provider);
    final controller = ref.read(provider.notifier);
    final continuous = state.mode == ScrollMode.continuous;
    return PopupMenuButton<VoidCallback>(
      icon: const Icon(Icons.more_vert),
      tooltip: l10n.moreTooltip,
      onSelected: (action) => action(),
      itemBuilder: (_) => [
        CheckedPopupMenuItem(
          value: () => controller.setMode(ScrollMode.continuous),
          checked: continuous,
          child: Text(l10n.modeContinuous),
        ),
        CheckedPopupMenuItem(
          value: () => controller.setMode(ScrollMode.paged),
          checked: !continuous,
          child: Text(l10n.modePaged),
        ),
        const PopupMenuDivider(),
        CheckedPopupMenuItem(
          value: () => controller.setFit(ReaderFit.width),
          checked: state.effectiveFit == ReaderFit.width,
          // One-page mode always shows the whole page.
          enabled: continuous,
          child: Text(l10n.fitWidth),
        ),
        CheckedPopupMenuItem(
          value: () => controller.setFit(ReaderFit.page),
          checked: state.effectiveFit == ReaderFit.page,
          enabled: continuous,
          child: Text(l10n.fitPage),
        ),
        const PopupMenuDivider(),
        // Only offered while the screen is turned sideways, where it applies;
        // Settings has it at any time.
        if (isWideWindow(MediaQuery.sizeOf(context)))
          CheckedPopupMenuItem(
            value: () => ref
                .read(twoPagesProvider.notifier)
                .set(!ref.read(twoPagesProvider)),
            checked: ref.watch(twoPagesProvider),
            child: Text(l10n.twoPagesMenu),
          ),
        PopupMenuItem(
          value: controller.rotateClockwise,
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.rotate_right),
            title: Text(l10n.rotateView),
          ),
        ),
        const PopupMenuDivider(),
        PopupMenuItem(
          value: onShare,
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.share_outlined),
            title: Text(l10n.sharePdf),
          ),
        ),
        PopupMenuItem(
          value: onSavePageImage,
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.image_outlined),
            title: Text(l10n.savePageImage),
          ),
        ),
        PopupMenuItem(
          value: onPrint,
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.print_outlined),
            title: Text(l10n.printDocument),
          ),
        ),
        const PopupMenuDivider(),
        PopupMenuItem(
          value: onShowInfo,
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.info_outline),
            title: Text(l10n.documentInfo),
          ),
        ),
      ],
    );
  }
}
