import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../core/storage/tables.dart';
import 'reader_controller.dart';

/// Two pages side by side when the window is wider than it is tall.
bool isWideWindow(Size size) => size.width > size.height;

/// The zoom at which a page is as large as on paper: PDFs count 72 points
/// to an inch and Windows 96 pixels.
const actualSizeZoom = 96 / 72;

/// Where the Windows reader puts the pages while scrolling: at their own
/// size, so that they can be zoomed to any percentage, smaller than the
/// window too. Turning one page at a time is as on Android.
PdfPageLayoutStrategy windowsPageLayout(
  ScrollMode mode,
  ReaderFit fit, {
  required bool twoPages,
}) => switch ((mode, twoPages)) {
  (ScrollMode.continuous, false) => const SequentialPagesLayout(),
  (ScrollMode.continuous, true) => const FacingPagesLayout(),
  _ => readerPageLayout(mode, fit, twoPages: twoPages),
};

/// The zoom at which the page being read (or the pair it's in) is as wide as
/// [view]. Before there's one, it's [page].
double fitWidthZoom(PdfViewerController viewer, Size view, {int? page}) =>
    view.width / (_spreadRead(viewer, page).width + 2 * viewer.layout.margin);

/// The zoom at which the page being read (or the pair it's in) is whole in
/// [view].
double fitPageZoom(PdfViewerController viewer, Size view, {int? page}) {
  final rect = _spreadRead(viewer, page);
  final around = 2 * viewer.layout.margin;
  return min(
    view.width / (rect.width + around),
    view.height / (rect.height + around),
  );
}

/// How far to the right the view starts to show [page]: with the pair it's in
/// in the middle, or itself if the pair is too wide, or else as near as can be
/// to where the view is.
double leftToShow(PdfViewerController viewer, int page) {
  final visible = viewer.visibleRect;
  final layout = viewer.layout;
  final area = layout.pageLayouts[page - 1].inflate(layout.margin);
  for (final whole in [_spreadOf(layout, page).inflate(layout.margin), area]) {
    // Fitted to the width, it's as wide as the view but for rounding.
    if (whole.width <= visible.width + 1) {
      return whole.center.dx - visible.width / 2;
    }
  }
  return visible.left.clamp(area.left, area.right - visible.width);
}

/// The page being read, or the pair it's in.
Rect _spreadRead(PdfViewerController viewer, int? otherwise) =>
    _spreadOf(viewer.layout, viewer.pageNumber ?? otherwise ?? 1);

Rect _spreadOf(PdfPageLayout layout, int page) {
  final spread = layout.spreadIndexOf(page);
  return spread >= 0
      ? layout.spreadBounds[spread]
      : layout.pageLayouts[page - 1];
}

/// How large page [page] is shown, in percent of its size on paper.
int zoomPercent(PdfViewerController viewer, PdfPage page) =>
    (viewer.currentZoom / _paperZoom(viewer, page) * 100).round();

/// The zoom that shows [page] at [percent] of its size on paper.
double zoomForPercent(PdfViewerController viewer, PdfPage page, int percent) =>
    _paperZoom(viewer, page) * percent / 100;

/// A page fitted to the window has that in its layout, not in the zoom.
double _paperZoom(PdfViewerController viewer, PdfPage page) =>
    actualSizeZoom *
    page.width /
    viewer.layout.pageLayouts[page.pageNumber - 1].width;

/// The zoom of the next step up or down from [percent], for the zoom
/// buttons.
int nextZoomPercent(int percent, {required bool up}) => up
    ? _zoomSteps.firstWhere((s) => s > percent, orElse: () => _zoomSteps.last)
    : _zoomSteps.lastWhere((s) => s < percent, orElse: () => _zoomSteps.first);

const _zoomSteps = [
  ...[10, 25, 33, 50, 67, 75, 80, 90, 100, 110],
  ...[125, 150, 175, 200, 250, 300, 400, 500, 600],
];

/// Where the reader puts the pages for each way of reading.
///
/// - Scrolling: one column, top to bottom.
/// - One page at a time: pages in a row, swiped left and right.
/// - With [twoPages], pages in pairs like an open book (page 1 alone, as the
///   cover, then 2–3, 4–5 …): a column of pairs when scrolling, a row of
///   pairs, one at a time, otherwise.
PdfPageLayoutStrategy readerPageLayout(
  ScrollMode mode,
  ReaderFit fit, {
  required bool twoPages,
}) {
  final fitMode = fit == ReaderFit.width ? PdfFitMode.fill : PdfFitMode.fit;
  return switch ((mode, twoPages)) {
    (ScrollMode.continuous, false) => SequentialPagesLayout(fitMode: fitMode),
    (ScrollMode.paged, false) => SequentialPagesLayout(
      scrollDirection: Axis.horizontal,
      fitMode: fitMode,
    ),
    (ScrollMode.continuous, true) => FacingPagesLayout(fitMode: fitMode),
    (ScrollMode.paged, true) => const SidewaysSpreadsLayout(),
  };
}

/// Pairs of pages in a row, each pair fitted whole into the view, for turning
/// one pair at a time. pdfrx's [FacingPagesLayout] pages up and down; this
/// pages left and right, like one-page mode does.
@immutable
class SidewaysSpreadsLayout extends PdfPageLayoutStrategy {
  const SidewaysSpreadsLayout({this.margin = 8.0});

  /// Around the view, and between the two pages of a pair.
  final double margin;

  /// Page 1 alone (the cover), then 2–3, 4–5 …, so even pages are on the
  /// left as in a printed book.
  static List<PdfPageRange> bookSpreads(int pageCount) => [
    if (pageCount > 0) const PdfPageRange.single(1),
    for (var first = 2; first <= pageCount; first += 2)
      PdfPageRange(first, min(first + 1, pageCount)),
  ];

  @override
  PdfPageLayout resolve(PdfPageLayoutContext context) {
    final pages = context.pages;
    if (pages.isEmpty) {
      return PdfPageLayout(
        pageLayouts: const [],
        documentSize: Size.zero,
        margin: margin,
      );
    }
    final spreads = bookSpreads(pages.length);
    final viewport = context.viewport;
    final availWidth = viewport.width - margin * 2;
    final availHeight = viewport.height - margin * 2;
    final hasViewport = availWidth > margin && availHeight > 0;
    final halfWidth = (availWidth - margin) / 2;

    // Before the view has a size, native sizes; resolve runs again once it has.
    double scaleOf(PdfPage page) => hasViewport
        ? min(halfWidth / page.width, availHeight / page.height)
        : 1.0;
    final widest = pages.fold(0.0, (w, p) => max(w, p.width));
    final tallest = pages.fold(0.0, (h, p) => max(h, p.height));
    // Each pair gets a slot exactly the size of the view, so one shows at a
    // time at the home zoom.
    final slotWidth = hasViewport ? viewport.width : widest * 2 + margin * 3;
    final height = hasViewport ? viewport.height : tallest + margin * 2;

    final rects = List<Rect>.filled(pages.length, Rect.zero);
    var x = 0.0;
    for (final spread in spreads) {
      final spine = x + slotWidth / 2;
      // pdfrx centres a spread on screen when turning to it, so a page on
      // its own (the cover, or an even last page) sits in the middle.
      final alone = spread.firstPageNumber == spread.lastPageNumber;
      for (final n in spread.pageNumbers) {
        final page = pages[n - 1];
        final scale = scaleOf(page);
        final w = page.width * scale;
        final h = page.height * scale;
        final onLeft = n.isEven;
        rects[n - 1] = Rect.fromLTWH(
          alone
              ? spine - w / 2
              : onLeft
              ? spine - margin / 2 - w
              : spine + margin / 2,
          (height - h) / 2,
          w,
          h,
        );
      }
      x += slotWidth;
    }
    return PdfPageLayout(
      pageLayouts: rects,
      documentSize: Size(x, height),
      margin: margin,
      fitMode: PdfFitMode.fit,
      primaryAxis: Axis.horizontal,
      spreads: spreads,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is SidewaysSpreadsLayout && other.margin == margin;

  @override
  int get hashCode => margin.hashCode;
}
