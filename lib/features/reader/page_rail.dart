import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';
import '../../l10n/app_localizations.dart';

/// A tab on the right edge for moving through a long document: drag it and
/// a bubble shows the page you'd land on, with a small preview.
///
/// It knows nothing about the viewer. It shows [pageNumber] and reports
/// where the user drags to: [onScrub] at most every [throttle] while
/// dragging (PDFium renders one page at a time, so jumping on every pixel
/// would leave the pages blank), and once more on release.
///
/// It sits on top of the pages but only the tab takes touches, so the rest
/// of the edge still scrolls the document. It shows while [barsVisible],
/// while dragging, and for a moment after the page changes.
class PageRail extends StatefulWidget {
  const PageRail({
    super.key,
    required this.pageCount,
    required this.pageNumber,
    required this.barsVisible,
    required this.onScrubStart,
    required this.onScrub,
    required this.preview,
    this.onDarkPages = false,
    this.throttle = const Duration(milliseconds: 200),
  });

  final int pageCount;
  final int pageNumber;
  final bool barsVisible;

  /// A drag starts (the reader remembers the place, for Back).
  final VoidCallback onScrubStart;

  /// Go to this page.
  final ValueChanged<int> onScrub;

  /// A small picture of a page, for the bubble.
  final Widget Function(BuildContext context, int page) preview;

  /// The pages are dark (Night or Black), which the dark tab needs an
  /// outline on.
  final bool onDarkPages;

  final Duration throttle;

  /// The touch area of the tab (at least 48 dp each way).
  static const handleHeight = 56.0;
  static const handleWidth = 48.0;

  /// Room needed beside the tab for the bubble.
  static const width = 200.0;

  @override
  State<PageRail> createState() => _PageRailState();
}

class _PageRailState extends State<PageRail> {
  static const _tabWidth = 20.0;
  static const _tabHeight = 44.0;
  static const _bubbleWidth = 112.0;
  static const _previewHeight = 104.0;

  /// The page under the finger, while dragging.
  int? _dragPage;

  /// Where on the tab the finger went down, so the tab doesn't jump.
  double _grab = 0;

  bool _recentlyMoved = false;
  Timer? _hideTimer;

  Timer? _throttleTimer;
  int? _pending;
  int? _lastSent;

  bool get _dragging => _dragPage != null;
  int get _shownPage => _dragPage ?? widget.pageNumber;

  @override
  void didUpdateWidget(PageRail old) {
    super.didUpdateWidget(old);
    if (old.pageNumber != widget.pageNumber && !_dragging) _showForAMoment();
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _throttleTimer?.cancel();
    super.dispose();
  }

  void _showForAMoment() {
    _hideTimer?.cancel();
    if (!_recentlyMoved) setState(() => _recentlyMoved = true);
    _hideTimer = Timer(Tokens.railHideDelay, () {
      if (mounted) setState(() => _recentlyMoved = false);
    });
  }

  double _travel(double height) =>
      (height - PageRail.handleHeight).clamp(0, double.infinity);

  double _topFor(int page, double height) => widget.pageCount < 2
      ? 0
      : _travel(height) * (page - 1) / (widget.pageCount - 1);

  int _pageAt(double handleTop, double height) {
    final travel = _travel(height);
    if (travel == 0) return 1;
    final fraction = (handleTop / travel).clamp(0.0, 1.0);
    return 1 + (fraction * (widget.pageCount - 1)).round();
  }

  // ---- Dragging ------------------------------------------------------

  void _start(DragStartDetails details) {
    _grab = details.localPosition.dy;
    _lastSent = widget.pageNumber;
    widget.onScrubStart();
    setState(() => _dragPage = widget.pageNumber);
  }

  void _update(DragUpdateDetails details, double height) {
    final railBox = context.findRenderObject()! as RenderBox;
    final y = railBox.globalToLocal(details.globalPosition).dy - _grab;
    final page = _pageAt(y, height);
    if (page == _dragPage) return;
    setState(() => _dragPage = page);
    _pending = page;
    if (!(_throttleTimer?.isActive ?? false)) _flush();
  }

  /// Sends the latest page, then waits [PageRail.throttle] before the next.
  void _flush() {
    final page = _pending;
    _pending = null;
    if (page == null || page == _lastSent) return;
    _lastSent = page;
    widget.onScrub(page);
    _throttleTimer = Timer(widget.throttle, _flush);
  }

  void _end() {
    _throttleTimer?.cancel();
    final page = _dragPage;
    if (page != null && page != _lastSent) widget.onScrub(page);
    _pending = null;
    setState(() => _dragPage = null);
    _showForAMoment();
  }

  // ---- Drawing -------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    if (widget.pageCount < 2) return const SizedBox.shrink();
    final decor = PageWickDecor.of(context);
    final l10n = AppLocalizations.of(context);
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final visible = widget.barsVisible || _dragging || _recentlyMoved;
    final page = _shownPage;

    return LayoutBuilder(
      builder: (context, constraints) {
        final height = constraints.maxHeight;
        final top = _topFor(page, height);
        final bubbleHeight = _bubbleHeight(context);
        return IgnorePointer(
          ignoring: !visible,
          child: AnimatedOpacity(
            opacity: visible ? 1 : 0,
            duration: still ? Duration.zero : Tokens.railFade,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                if (_dragging)
                  Positioned(
                    right: _tabWidth + Tokens.space3,
                    top: (top + PageRail.handleHeight / 2 - bubbleHeight / 2)
                        .clamp(0.0, math.max(0.0, height - bubbleHeight)),
                    child: IgnorePointer(child: _bubble(context, page)),
                  ),
                AnimatedPositioned(
                  duration: _dragging || still
                      ? Duration.zero
                      : const Duration(milliseconds: 120),
                  curve: Curves.easeOut,
                  right: 0,
                  top: top,
                  width: PageRail.handleWidth,
                  height: PageRail.handleHeight,
                  child: Semantics(
                    slider: true,
                    label: l10n.railLabel,
                    value: l10n.pageOfCount(page, widget.pageCount),
                    increasedValue: page < widget.pageCount
                        ? l10n.pageOfCount(page + 1, widget.pageCount)
                        : null,
                    decreasedValue: page > 1
                        ? l10n.pageOfCount(page - 1, widget.pageCount)
                        : null,
                    onIncrease: page < widget.pageCount
                        ? () => widget.onScrub(page + 1)
                        : null,
                    onDecrease: page > 1
                        ? () => widget.onScrub(page - 1)
                        : null,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onVerticalDragStart: _start,
                      onVerticalDragUpdate: (d) => _update(d, height),
                      onVerticalDragEnd: (_) => _end(),
                      onVerticalDragCancel: _end,
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: _tab(decor),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// A small tab on the edge, with a grip line.
  Widget _tab(PageWickDecor decor) => Container(
    key: const ValueKey('page-rail-tab'),
    width: _tabWidth,
    height: _tabHeight,
    decoration: BoxDecoration(
      color: decor.railTab,
      border: widget.onDarkPages ? Border.all(color: decor.railGrip) : null,
      borderRadius: const BorderRadius.horizontal(left: Radius.circular(8)),
      boxShadow: const [
        BoxShadow(
          color: Color(0x33000000),
          blurRadius: 2,
          offset: Offset(0, 1),
        ),
      ],
    ),
    alignment: Alignment.center,
    child: Container(
      width: 2,
      height: _dragging ? 24 : 18,
      decoration: BoxDecoration(
        color: decor.railGrip,
        borderRadius: BorderRadius.circular(1),
      ),
    ),
  );

  /// The bubble's label style. Its height grows with the text size.
  TextStyle? _labelStyle(BuildContext context) =>
      Theme.of(context).textTheme.labelMedium
          ?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]);

  /// The preview, the gaps and one line of label at the user's text size
  /// (200% doubles the line).
  double _bubbleHeight(BuildContext context) {
    final style = _labelStyle(context);
    final fontSize = style?.fontSize ?? 12;
    final line =
        MediaQuery.textScalerOf(context).scale(fontSize) *
        (style?.height ?? 1.4);
    return _previewHeight + Tokens.space2 * 2 + Tokens.space1 + line.ceil() + 2;
  }

  Widget _bubble(BuildContext context, int page) {
    final theme = Theme.of(context);
    return Material(
      key: const ValueKey('page-rail-bubble'),
      color: theme.colorScheme.surfaceContainerLowest,
      elevation: 3,
      shape: RoundedRectangleBorder(
        side: PageWickDecor.of(context).barEdge,
        borderRadius: BorderRadius.circular(Tokens.radiusSmall),
      ),
      // At least the preview's width; wider when large text needs it, so
      // "Page 57 of 120" is never cut off.
      child: ConstrainedBox(
        constraints: BoxConstraints.tightFor(height: _bubbleHeight(context))
            .copyWith(minWidth: _bubbleWidth),
        child: Padding(
          padding: const EdgeInsets.all(Tokens.space2),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // PdfPageView draws the page with its own shadow.
              SizedBox(
                width: _bubbleWidth - Tokens.space2 * 2,
                height: _previewHeight,
                child: widget.preview(context, page),
              ),
              const SizedBox(height: Tokens.space1),
              Text(
                AppLocalizations.of(context)
                    .pageOfCount(page, widget.pageCount),
                maxLines: 1,
                softWrap: false,
                style: _labelStyle(context),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
