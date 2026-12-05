import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../core/storage/tables.dart';
import 'reader_controller.dart';

/// Two pages side by side when the window is wider than it is tall.
bool isWideWindow(Size size) => size.width > size.height;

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
