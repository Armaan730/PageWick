import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/theme/app_theme.dart';
import '../../app/theme/page_colour.dart';
import '../../core/platform/on_windows.dart';
import '../../core/storage/tables.dart';
import '../opening/open_document.dart';
import '../settings/reading_defaults_provider.dart';
import 'page_layouts.dart';
import 'reader_bars.dart';
import 'reader_controller.dart';
import 'selection_menu.dart';

/// Marks the text selected in [selection] as [kind]; with [comment], asks
/// for a comment first and saves it on the mark.
typedef MarkTextCallback = void Function(
  PdfTextSelectionDelegate selection,
  AnnotationKind kind, {
  bool comment,
});

/// A tap at [documentPosition] (the viewer's document coordinates). Returns
/// true when it was used.
typedef PageTapCallback = bool Function(
  Offset documentPosition,
  PdfViewerController controller,
);

/// How the pages move after a fling when scrolling continuously: Android's
/// own list physics, so a flick carries as far as in any list, a small move
/// barely glides, and there is no bounce at the ends. pdfrx's own glide
/// grows in step with the speed, so with friction low enough for long
/// flings, small moves drifted on (docs/decisions.md, 2026-12-09). One page
/// at a time keeps pdfrx's own glide, with its default friction: its page
/// turns worked well with it, so it's left as it was.
const readerScrollPhysics = ClampingScrollPhysics();

/// The viewer's reference to [document], which the reader disposes itself.
/// pdfrx shares one loaded document between references with equal keys, and
/// its own key is the file's path. After a save, the reader showing the saved
/// file can open before the old one is gone, and with that key it would show
/// the old pages.
PdfDocumentRef ownDocumentRef(PdfDocument document) => PdfDocumentRefDirect(
  document,
  autoDispose: false,
  key: PdfDocumentRefKey(document.sourceName, [document]),
);

class ReaderViewer extends ConsumerWidget {
  const ReaderViewer({
    super.key,
    required this.document,
    required this.documentRef,
    required this.controllerSlot,
    required this.onLinkTap,
    required this.onViewChanged,
    required this.takeZoomToRestore,
    required this.paintSearchMatches,
    required this.paintAnnotations,
    required this.onMarkText,
    required this.buildPageOverlays,
    required this.onPageTap,
    required this.isSigning,
    this.onKey,
  });

  final OpenedDocument document;
  final PdfDocumentRef documentRef;
  final ValueNotifier<PdfViewerController?> controllerSlot;
  final ValueChanged<PdfLink> onLinkTap;
  final VoidCallback onViewChanged;
  final double? Function() takeZoomToRestore;
  final PdfViewerPagePaintCallback paintSearchMatches;

  /// Draws the highlights, underlines, strikethroughs and pen strokes on
  /// each page.
  final PdfViewerPagePaintCallback paintAnnotations;

  /// Marks the selected text (a menu item was chosen).
  final MarkTextCallback onMarkText;

  /// Widgets on each page, such as sticky notes.
  final PdfPageOverlaysBuilder buildPageOverlays;

  /// A tap on a page (not on a link or a note). Returns true when the screen
  /// used it, for example to place a note; otherwise the bars toggle.
  final PageTapCallback onPageTap;

  /// Whether something is being placed on the pages to sign them: a tap on
  /// a link then counts as a tap on the page, and selected text has no menu.
  final bool Function() isSigning;

  /// A key pressed with the pages in focus, before pdfrx takes it; true when
  /// it was used.
  final bool Function(LogicalKeyboardKey key, {required bool onPages})? onKey;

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
    // On Windows the fit is only a zoom, except one page at a time.
    final fitted = !onWindows || mode == ScrollMode.paged;
    // Changing these repaints the pages; it doesn't need a new viewer.
    final pageColour = ref.watch(pageColourProvider);
    return _ViewerInstance(
      // A new key makes a new viewer with its own controller. pdfrx detaches
      // a controller when its old viewer is disposed, so one controller
      // can't be handed from viewer to viewer.
      key: ValueKey((mode, fitted ? fit : null, turns, twoPages)),
      document: document,
      documentRef: documentRef,
      controllerSlot: controllerSlot,
      onLinkTap: onLinkTap,
      onViewChanged: onViewChanged,
      takeZoomToRestore: takeZoomToRestore,
      paintSearchMatches: paintSearchMatches,
      paintAnnotations: paintAnnotations,
      onMarkText: onMarkText,
      buildPageOverlays: buildPageOverlays,
      onPageTap: onPageTap,
      isSigning: isSigning,
      onKey: onKey,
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
    required this.paintAnnotations,
    required this.onMarkText,
    required this.buildPageOverlays,
    required this.onPageTap,
    required this.isSigning,
    required this.onKey,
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

  /// Draws the highlights, underlines, strikethroughs and pen strokes on
  /// each page.
  final PdfViewerPagePaintCallback paintAnnotations;

  /// Marks the selected text (a menu item was chosen).
  final MarkTextCallback onMarkText;

  /// Widgets on each page, such as sticky notes.
  final PdfPageOverlaysBuilder buildPageOverlays;

  /// A tap on a page (not on a link or a note). Returns true when the screen
  /// used it, for example to place a note; otherwise the bars toggle.
  final PageTapCallback onPageTap;

  /// Whether something is being placed on the pages to sign them: a tap on
  /// a link then counts as a tap on the page, and selected text has no menu.
  final bool Function() isSigning;
  final bool Function(LogicalKeyboardKey key, {required bool onPages})? onKey;
  final ScrollMode mode;
  final ReaderFit fit;
  final bool twoPages;
  final PageColour pageColour;
  final int initialPage;

  @override
  ConsumerState<_ViewerInstance> createState() => _ViewerInstanceState();
}

typedef _Selected = (PdfTextSelectionPoint, PdfTextSelectionPoint);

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

  /// Since the view last moved.
  final _sinceMoved = Stopwatch();

  /// Fingers on the screen.
  int _fingers = 0;

  /// The latest touch landed on pages that were still moving on their own (a
  /// fling), which it stops: like in a list, that touch does nothing else.
  bool _touchStoppedMotion = false;

  /// Windows: the text selected when the button went down, so that letting go
  /// tells a new selection from an old one.
  _Selected? _selectedAtDown;

  /// Windows: what the latest click highlighted. A double click tells of its
  /// word twice.
  _Selected? _marked;

  /// Windows: the open menu, for what's selected (nothing at a right-click on
  /// the paper), and where that is on the pages. pdfrx opens its own only at
  /// the right button or after a handle was dragged, and only a click on the
  /// pages closes it (docs/gotchas.md).
  ({_Selected? selected, Offset at})? _flyout;

  /// From where to where text is selected.
  _Selected? get _selected {
    final range = _controller.textSelectionDelegate.textSelectionPointRange;
    return range == null ? null : (range.start, range.end);
  }

  void _onPointerDown(PointerDownEvent event) {
    _lastDown = event.position;
    if (onWindows && _controller.isReady) _selectedAtDown = _selected;
    _marked = null;
    // Moved within the last frame or so, with no finger down: still gliding.
    _touchStoppedMotion =
        _fingers == 0 &&
        _sinceMoved.isRunning &&
        _sinceMoved.elapsedMilliseconds < 50;
    // pdfrx stops a glide at a touch only with scroll physics.
    if (_touchStoppedMotion) _controller.stopInteractiveViewerAnimation();
    _fingers++;
  }

  void _onPointerUp(PointerEvent event) {
    if (_fingers > 0) _fingers--;
    if (!onWindows) return;
    // Once pdfrx has seen it too.
    Timer(const Duration(milliseconds: 50), () {
      if (!mounted || !_controller.isReady) return;
      final at = _controller.globalToDocument(event.position);
      if (at != null && _selected != _selectedAtDown) _onTextSelected(at);
    });
  }

  /// Windows: text was selected, up to [at] on the pages. With Highlight on
  /// it's highlighted; otherwise its menu opens there.
  void _onTextSelected(Offset at) {
    if (!mounted || !_controller.isReady) return;
    final selection = _controller.textSelectionDelegate;
    final selected = _selected;
    if (!selection.hasSelectedText || selected == null) return;
    if (ref.read(readerProvider(widget.document)).marking) {
      if (selected == _marked) return;
      _marked = selected;
      widget.onMarkText(selection, AnnotationKind.highlight);
    } else {
      _setFlyout((selected: selected, at: Offset(at.dx, _under(selected, at))));
    }
  }

  /// How far down the line of [selected] text at [at] goes.
  double _under(_Selected selected, Offset at) {
    for (final PdfTextSelectionPoint(:text, :index) in [
      selected.$1,
      selected.$2,
    ]) {
      final letter = _controller.calcRectForRectInsidePage(
        pageNumber: text.pageNumber,
        rect: text.charRects[index],
      );
      if (letter.top <= at.dy && at.dy <= letter.bottom) return letter.bottom;
    }
    return at.dy;
  }

  void _setFlyout(({_Selected? selected, Offset at})? flyout) {
    if (_flyout == flyout) return;
    _flyout = flyout;
    if (_controller.isReady) _controller.invalidate();
  }

  /// The menu, which moves with the pages. Gone at a click anywhere else, and
  /// as soon as something else is selected.
  List<Widget> _buildFlyout(BuildContext context, Size _, _) {
    final flyout = _flyout;
    if (flyout == null) return const [];
    if (flyout.selected != _selected) {
      _flyout = null;
      return const [];
    }
    return [
      ?_buildSelectionMenu(
        context,
        PdfViewerContextMenuBuilderParams(
          isTextSelectionEnabled: true,
          anchorA: _controller.documentToLocal(flyout.at),
          textSelectionDelegate: _controller.textSelectionDelegate,
          dismissContextMenu: () => _setFlyout(null),
          contextMenuFor: PdfViewerPart.selectedText,
        ),
      ),
    ];
  }

  /// On Windows, scrolling: the pages are at their own size, and any zoom
  /// will do (see [windowsPageLayout]).
  bool get _anyZoom => onWindows && widget.mode == ScrollMode.continuous;

  /// The zoom a PDF opens at in [_anyZoom], in a view of size [view]: its
  /// whole width in sight, but no larger than on paper.
  double _homeZoom(Size view) => widget.fit == ReaderFit.page
      ? fitPageZoom(_controller, view, page: widget.initialPage)
      : math.min(
          actualSizeZoom,
          fitWidthZoom(_controller, view, page: widget.initialPage),
        );

  /// For [_anyZoom], given to pdfrx.
  double? _initialZoom(PdfDocument _, PdfViewerController c, double _, _) =>
      _homeZoom(c.viewSize);

  /// The window, or a list beside the pages, changed size: pages that were
  /// fitted to it still are.
  void _onViewSizeChanged(Size view, Size? before, PdfViewerController c) {
    if (!_anyZoom || before == null || before == view || !c.isReady) return;
    bool was(double zoom) => (c.currentZoom / zoom - 1).abs() < 0.005;
    final double zoom;
    if (was(_homeZoom(before))) {
      zoom = _homeZoom(view);
    } else if (was(fitWidthZoom(c, before))) {
      zoom = fitWidthZoom(c, view);
    } else if (was(fitPageZoom(c, before))) {
      zoom = fitPageZoom(c, view);
    } else {
      return;
    }
    final top = c.visibleRect.topLeft;
    // It tells of the change in the middle of a frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && c.isReady) c.goToPosition(documentOffset: top, zoom: zoom);
    });
  }

  /// Every scroll or zoom: note the zoom relative to the fit, and let the
  /// screen schedule a save.
  void _onViewMatrixChanged() {
    _sinceMoved
      ..reset()
      ..start();
    if (!_controller.isReady) return;
    final home = _anyZoom
        ? _homeZoom(_controller.viewSize)
        : _controller.coverScale;
    if (home > 0) {
      ref.read(readerProvider(widget.document).notifier).zoomRatio =
          _controller.currentZoom / home;
    }
    widget.onViewChanged();
  }

  /// Zooms back in to the saved zoom once the first viewer is ready.
  void _onViewerReady(PdfDocument document, PdfViewerController controller) {
    final ratio = widget.takeZoomToRestore();
    // pdfrx starts with the page in the middle rather than its pair.
    if (_anyZoom && widget.twoPages) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !controller.isReady) return;
        controller.goToPosition(
          documentOffset: Offset(
            leftToShow(controller, widget.initialPage),
            controller.visibleRect.top,
          ),
          duration: Duration.zero,
        );
      });
    }
    if (ratio == null || (ratio < 1.05 && !(_anyZoom && ratio < 0.95))) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final size = controller.viewSize;
      controller.zoomOnLocalPosition(
        localPosition: Offset(size.width / 2, size.height / 2),
        newZoom: (_anyZoom ? _homeZoom(size) : controller.coverScale) * ratio,
        duration: Duration.zero,
      );
    });
  }

  /// Long-press selects text (pdfrx), and this is the menu it shows.
  Widget? _buildSelectionMenu(
    BuildContext context,
    PdfViewerContextMenuBuilderParams params,
  ) {
    if (widget.isSigning()) return null;
    if (ref.read(readerProvider(widget.document)).marking) return null;
    final selection = params.textSelectionDelegate;
    final hasSelection = selection.hasSelectedText;
    final allowsCopying = widget.document.pdf.allowsCopying;
    final onSelectAll = selection.isSelectingAllText
        ? null
        : selection.selectAllText;
    Future<void> copy() async {
      final text = await selection.getSelectedText();
      params.dismissContextMenu();
      if (text.isEmpty) return;
      await Clipboard.setData(ClipboardData(text: text));
      await selection.clearTextSelection();
    }

    Future<void> share() async {
      final text = await selection.getSelectedText();
      params.dismissContextMenu();
      if (text.trim().isEmpty) return;
      await SharePlus.instance.share(ShareParams(text: text));
    }

    void mark(AnnotationKind kind, {bool comment = false}) {
      params.dismissContextMenu();
      widget.onMarkText(selection, kind, comment: comment);
    }

    /// On Windows, whose menu goes with the selection it was opened for.
    Future<void> selectAll() async {
      final at = _controller.localToDocument(params.anchorA);
      await selection.selectAllText();
      _onTextSelected(at);
    }

    if (!hasSelection && onSelectAll == null) return null;
    // pdfrx takes the menu as it is, and adds no placing of its own, only
    // when it's an Align or a Positioned.
    if (onWindows) {
      return Align(
        alignment: Alignment.topLeft,
        child: SelectionFlyout(
          at: params.anchorA,
          onClose: params.dismissContextMenu,
          hasSelection: hasSelection,
          allowsCopying: allowsCopying,
          onSelectAll: onSelectAll == null ? null : selectAll,
          onCopy: copy,
          onShare: share,
          onMark: mark,
        ),
      );
    }
    return Align(
      alignment: Alignment.topLeft,
      child: ReaderSelectionMenu(
        document: widget.document,
        start: params.anchorA,
        end: params.anchorB ?? params.anchorA,
        dock: SelectionDock(
          hasSelection: hasSelection,
          allowsCopying: allowsCopying,
          onSelectAll: onSelectAll,
          onCopy: copy,
          onShare: share,
          onMark: mark,
        ),
      ),
    );
  }

  /// Ctrl+C on a keyboard. pdfrx's own reads the printing permission in
  /// place of the copying one (docs/gotchas.md). Null leaves the key to it.
  bool? _onKey(
    PdfViewerKeyHandlerParams params,
    LogicalKeyboardKey key,
    bool isRealKeyPress,
  ) {
    final keyboard = HardwareKeyboard.instance;
    // With text selected, Escape clears that, which closes the menu too.
    if (key == LogicalKeyboardKey.escape &&
        _flyout != null &&
        !_controller.textSelectionDelegate.hasSelectedText) {
      _setFlyout(null);
      return true;
    }
    if (widget.onKey?.call(key, onPages: true) ?? false) return true;
    if (key != LogicalKeyboardKey.keyC ||
        !(keyboard.isControlPressed || keyboard.isMetaPressed)) {
      return null;
    }
    if (widget.document.pdf.allowsCopying) unawaited(_copySelection());
    return true;
  }

  Future<void> _copySelection() async {
    if (!_controller.isReady) return;
    final text = await _controller.textSelectionDelegate.getSelectedText();
    if (text.isNotEmpty) await Clipboard.setData(ClipboardData(text: text));
  }

  /// Where the last finger came down on the viewer (global coordinates).
  Offset? _lastDown;

  /// pdfrx counts every annotation with a comment or a date as a link, even
  /// one that goes nowhere, such as a highlight made in another app
  /// (docs/gotchas.md). Only links that go somewhere are links here.
  static bool _goesSomewhere(PdfLink link) =>
      link.dest != null || link.url != null;

  /// Real links in the usual tint; the others aren't links.
  static void _paintLinks(
    Canvas canvas,
    Rect pageRect,
    PdfPage page,
    List<PdfLink> links,
  ) {
    final paint = Paint()..color = Colors.blue.withAlpha(50);
    for (final link in links) {
      if (!_goesSomewhere(link)) continue;
      for (final rect in link.rects) {
        canvas.drawRect(
          rect.toRectInDocument(page: page, pageRect: pageRect),
          paint,
        );
      }
    }
  }

  /// pdfrx takes a tap on any "link" for itself, so a tap on one that goes
  /// nowhere is passed on as a tap on the page.
  void _onLinkTap(PdfLink link) {
    if (_touchStoppedMotion) return;
    // While a note is being placed the tap is for the note, and with a mark
    // selected it lets go of the mark, as anywhere else on the page.
    final reader = ref.read(readerProvider(widget.document));
    final busy =
        widget.isSigning() || reader.placingNote || reader.selected != null;
    if (_goesSomewhere(link) && !busy) {
      return widget.onLinkTap(link);
    }
    final down = _lastDown;
    final position = down == null ? null : _controller.globalToDocument(down);
    if (position != null) _onPageTap(context, _controller, position);
  }

  bool _onTap(
    BuildContext context,
    PdfViewerController controller,
    PdfViewerGeneralTapHandlerDetails details,
  ) {
    switch (details.type) {
      case PdfViewerGeneralTapType.tap:
        if (_touchStoppedMotion) return true;
        return _onPageTap(context, controller, details.documentPosition);
      case PdfViewerGeneralTapType.doubleTap when onWindows:
        // As everywhere else there; the wheel and the toolbar zoom.
        if (!widget.isSigning()) {
          unawaited(
            controller.textSelectionDelegate
                .selectWord(details.documentPosition)
                .then((_) => _onTextSelected(details.documentPosition)),
          );
        }
        return true;
      case PdfViewerGeneralTapType.longPress
          when onWindows && details.tapOn == PdfViewerPart.nonSelectedText:
        // A finger: pdfrx selects the word, and letting go opens the menu.
        return false;
      case PdfViewerGeneralTapType.secondaryTap ||
              PdfViewerGeneralTapType.longPress
          when onWindows:
        _setFlyout((selected: _selected, at: details.documentPosition));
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

  bool _onPageTap(
    BuildContext context,
    PdfViewerController controller,
    Offset documentPosition,
  ) {
    // A tap with text selected only clears the selection (returning true
    // stops pdfrx doing it, so we do it here).
    final selection = controller.textSelectionDelegate;
    if (selection.hasSelectedText) {
      selection.clearTextSelection();
      return true;
    }
    if (widget.onPageTap(documentPosition, controller)) return true;
    // Links are handled before this is called, so a tap on a link never
    // toggles the bars. With TalkBack on the bars stay: tapping the page to
    // bring them back isn't something TalkBack users can easily do.
    // On Windows they always stay.
    if (onWindows || MediaQuery.accessibleNavigationOf(context)) return true;
    ref.read(readerProvider(widget.document).notifier).toggleBars();
    return true;
  }

  /// The page's outline, as thin at any zoom.
  void _paintPageEdge(Canvas canvas, Rect pageRect, Color colour) =>
      canvas.drawRect(
        pageRect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1 / _controller.currentZoom
          ..color = colour,
      );

  @override
  Widget build(BuildContext context) {
    final paged = widget.mode == ScrollMode.paged;
    final decor = PageWickDecor.of(context);
    // Room for the bars before the first page and after the last, so they
    // don't cover them.
    final bars = ReaderInsets.of(context);
    return Listener(
      onPointerDown: _onPointerDown,
      onPointerUp: _onPointerUp,
      onPointerCancel: _onPointerUp,
      child: PdfViewer(
        widget.documentRef,
        controller: _controller,
        initialPageNumber: widget.initialPage,
        params: PdfViewerParams(
          boundaryMargin: paged
              ? null
              : EdgeInsets.only(top: bars.top, bottom: bars.bottom),
          backgroundColor: decor.readerBackdrop,
          pageDropShadow: decor.pageShadow,
          scrollPhysics: paged || onWindows ? null : readerScrollPhysics,
          // A notch of the wheel is as much as in other Windows apps, and
          // glides there.
          scrollByMouseWheel: onWindows ? 1 : 0.2,
          interactionDelegateProvider: onWindows
              ? const PdfViewerScrollInteractionDelegateProviderPhysics()
              : const PdfViewerScrollInteractionDelegateProviderInstant(),
          sizeDelegateProvider: _anyZoom
              ? PdfViewerSizeDelegateProviderLegacy(
                  minScale: actualSizeZoom / 10,
                  useAlternativeFitScaleAsMinScale: false,
                  calculateInitialZoom: _initialZoom,
                )
              : null,
          onViewSizeChanged: _anyZoom ? _onViewSizeChanged : null,
          // The menu opens by itself in [_buildFlyout].
          textSelectionParams: onWindows
              ? const PdfTextSelectionParams(
                  showContextMenuAutomatically: false,
                )
              : null,
          viewerOverlayBuilder: onWindows ? _buildFlyout : null,
          pageImageColorFilter: widget.pageColour.filter,
          layoutStrategy: (onWindows ? windowsPageLayout : readerPageLayout)(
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
          onKey: _onKey,
          keyHandlerParams: PdfViewerKeyHandlerParams(
            // The arrow keys scroll from the start.
            autofocus: onWindows,
          ),
          onViewerReady: _onViewerReady,
          // Annotations first, so search matches show on top of them.
          pagePaintCallbacks: [
            // A dark page on a black desk would have no edge.
            if (decor.barLine case final line? when widget.pageColour.isDark)
              (canvas, pageRect, _) => _paintPageEdge(canvas, pageRect, line),
            widget.paintAnnotations,
            widget.paintSearchMatches,
          ],
          buildContextMenu: _buildSelectionMenu,
          pageOverlaysBuilder: widget.buildPageOverlays,
          linkHandlerParams: PdfLinkHandlerParams(
            onLinkTap: _onLinkTap,
            customPainter: _paintLinks,
          ),
        ),
      ),
    );
  }
}
