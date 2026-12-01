import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../core/storage/tables.dart';
import '../../core/util/logger.dart';
import '../../l10n/app_localizations.dart';
import '../../core/pdf/pdf_service.dart';
import '../library/library_repository.dart';
import '../library/thumbnail_cache.dart';
import '../opening/open_document.dart';
import '../outline/outline_sheet.dart';
import '../search/reader_search_bar.dart';
import '../settings/keep_screen_on_provider.dart';
import '../thumbnails/thumbnails_screen.dart';
import 'document_info_sheet.dart';
import 'go_to_page_dialog.dart';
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

  /// Remembers the current place for Back, then runs [go].
  Future<void> _jump(Future<void> Function(PdfViewerController c) go) async {
    final controller = _viewerController.value;
    if (controller == null || !controller.isReady) return;
    final state = ref.read(readerProvider(widget.document));
    _reader.recordJump(
      ReaderJump(
        pageNumber: state.pageNumber,
        viewMatrix: controller.value.clone(),
        layout: state.layout,
      ),
    );
    await go(controller);
  }

  /// Back after a jump: return to exactly where the reader was, or to that
  /// page if the layout has changed since (mode, fit or rotation).
  Future<void> _goBack() async {
    final jump = _reader.popJump();
    final controller = _viewerController.value;
    if (jump == null || controller == null) return;
    if (jump.layout == ref.read(readerProvider(widget.document)).layout) {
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

  Future<void> _showInfo() async {
    final info = await DocumentInfo.of(widget.document);
    if (mounted) await showDocumentInfoSheet(context, info);
  }

  Future<void> _showContents() async {
    _outline ??= widget.document.pdf.document.loadOutline();
    final node = await showOutlineSheet(context, outline: _outline!);
    final dest = node?.dest;
    if (dest != null) await _jump((c) => c.goToDest(dest));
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
              top: 0,
              left: 0,
              right: 0,
              child: _TopBar(
                document: widget.document,
                onGoToPage: _goToPage,
                onShowContents: _showContents,
                onShowThumbnails: _showThumbnails,
                onShowInfo: _showInfo,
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

/// The `PdfViewer`. Rebuilt only when the mode, fit or rotation changes.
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
    return _ViewerInstance(
      // A new key makes a new viewer with its own controller. pdfrx detaches
      // a controller when its old viewer is disposed, so one controller
      // can't be handed from viewer to viewer.
      key: ValueKey((mode, fit, turns)),
      document: document,
      documentRef: documentRef,
      controllerSlot: controllerSlot,
      onLinkTap: onLinkTap,
      onViewChanged: onViewChanged,
      takeZoomToRestore: takeZoomToRestore,
      paintSearchMatches: paintSearchMatches,
      mode: mode,
      fit: fit,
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
        // never toggles the bars.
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
    // Room for the top bar above the first page, so it doesn't cover the
    // page's top. Read from the window, not MediaQuery: MediaQuery's padding
    // changes when the bars hide, and every PdfViewer rebuild relays out.
    final view = View.of(context);
    final topBar =
        view.viewPadding.top / view.devicePixelRatio + kToolbarHeight;
    return PdfViewer(
      widget.documentRef,
      controller: _controller,
      initialPageNumber: widget.initialPage,
      params: PdfViewerParams(
        boundaryMargin: paged ? null : EdgeInsets.only(top: topBar),
        layoutStrategy: SequentialPagesLayout(
          scrollDirection: paged ? Axis.horizontal : Axis.vertical,
          fitMode: widget.fit == ReaderFit.width
              ? PdfFitMode.fill
              : PdfFitMode.fit,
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
        viewerOverlayBuilder: (context, size, handleLinkTap) => [
          PdfViewerScrollThumb(
            controller: _controller,
            orientation: paged
                ? ScrollbarOrientation.bottom
                : ScrollbarOrientation.right,
          ),
        ],
      ),
    );
  }
}

/// File name, page counter and view options. Slides away in full screen.
class _TopBar extends ConsumerWidget {
  const _TopBar({
    required this.document,
    required this.onGoToPage,
    required this.onShowContents,
    required this.onShowThumbnails,
    required this.onShowInfo,
    required this.onOpenSearch,
    required this.searchBar,
  });

  final OpenedDocument document;
  final VoidCallback onGoToPage;
  final VoidCallback onShowContents;
  final VoidCallback onShowThumbnails;
  final VoidCallback onShowInfo;
  final VoidCallback onOpenSearch;

  /// Shown instead of the title and buttons while searching.
  final Widget searchBar;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = readerProvider(document);
    final visible = ref.watch(provider.select((s) => s.barsVisible));
    final searching = ref.watch(provider.select((s) => s.searchOpen));
    return IgnorePointer(
      ignoring: !visible,
      child: AnimatedSlide(
        offset: visible ? Offset.zero : const Offset(0, -1),
        duration: const Duration(milliseconds: 200),
        child: searching
            ? AppBar(
                automaticallyImplyLeading: false,
                titleSpacing: 0,
                title: searchBar,
              )
            : AppBar(
                title: Text(
                  document.displayName,
                  overflow: TextOverflow.ellipsis,
                ),
                actions: [
                  IconButton(
                    icon: const Icon(Icons.search),
                    tooltip: AppLocalizations.of(context).searchTooltip,
                    onPressed: onOpenSearch,
                  ),
                  IconButton(
                    icon: const Icon(Icons.toc),
                    tooltip: AppLocalizations.of(context).contentsTooltip,
                    onPressed: onShowContents,
                  ),
                  IconButton(
                    icon: const Icon(Icons.grid_view),
                    tooltip: AppLocalizations.of(context).pagesTooltip,
                    onPressed: onShowThumbnails,
                  ),
                  _PageIndicator(document: document, onTap: onGoToPage),
                  _MoreButton(document: document, onShowInfo: onShowInfo),
                ],
              ),
      ),
    );
  }
}

/// "12 / 240". The only widget that rebuilds on every page change.
class _PageIndicator extends ConsumerWidget {
  const _PageIndicator({required this.document, required this.onTap});

  final OpenedDocument document;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final page = ref.watch(
      readerProvider(document).select((s) => s.pageNumber),
    );
    return Tooltip(
      message: l10n.goToPageTitle,
      child: TextButton(
        onPressed: onTap,
        child: Text(l10n.pageIndicator(page, document.pdf.pageCount)),
      ),
    );
  }
}

/// View options, rotation and document info, behind one ⋮ button so the top
/// bar stays uncluttered on narrow phones.
class _MoreButton extends ConsumerWidget {
  const _MoreButton({required this.document, required this.onShowInfo});

  final OpenedDocument document;
  final VoidCallback onShowInfo;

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
        PopupMenuItem(
          value: controller.rotateClockwise,
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.rotate_right),
            title: Text(l10n.rotateView),
          ),
        ),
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
