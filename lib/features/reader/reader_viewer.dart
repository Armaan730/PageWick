import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/theme/app_theme.dart';
import '../../app/theme/page_colour.dart';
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
      paintAnnotations: paintAnnotations,
      onMarkText: onMarkText,
      buildPageOverlays: buildPageOverlays,
      onPageTap: onPageTap,
      isSigning: isSigning,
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

  /// Since the view last moved.
  final _sinceMoved = Stopwatch();

  /// Fingers on the screen.
  int _fingers = 0;

  /// The latest touch landed on pages that were still moving on their own (a
  /// fling), which it stops: like in a list, that touch does nothing else.
  bool _touchStoppedMotion = false;

  void _onPointerDown(PointerDownEvent event) {
    _lastDown = event.position;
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
  }

  /// Every scroll or zoom: note the zoom relative to the fit, and let the
  /// screen schedule a save.
  void _onViewMatrixChanged() {
    _sinceMoved
      ..reset()
      ..start();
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

  /// Long-press selects text (pdfrx), and this is the menu it shows.
  Widget? _buildSelectionMenu(
    BuildContext context,
    PdfViewerContextMenuBuilderParams params,
  ) {
    if (widget.isSigning()) return null;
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

    if (!hasSelection && onSelectAll == null) return null;
    // pdfrx takes the menu as it is, and adds no placing of its own, only
    // when it's an Align or a Positioned.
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
    if (MediaQuery.accessibleNavigationOf(context)) return true;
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
          scrollPhysics: paged ? null : readerScrollPhysics,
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
          onKey: _onKey,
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
