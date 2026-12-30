import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:pagewick/core/storage/tables.dart';
import 'package:pagewick/features/reader/page_layouts.dart';
import 'package:pagewick/features/reader/reader_controller.dart';

/// An A4 page (595 × 842 points), or any other size.
class _Page extends Fake implements PdfPage {
  _Page([this.width = 595, this.height = 842]);

  @override
  final double width;

  @override
  final double height;
}

PdfPageLayout _resolve(int pageCount, Size viewport) =>
    const SidewaysSpreadsLayout().resolve(
      PdfPageLayoutContext(
        pages: [for (var i = 0; i < pageCount; i++) _Page()],
        viewport: viewport,
        paged: true,
      ),
    );

void main() {
  test('wide means wider than tall', () {
    expect(isWideWindow(const Size(915, 412)), isTrue);
    expect(isWideWindow(const Size(412, 915)), isFalse);
    expect(isWideWindow(const Size(500, 500)), isFalse);
  });

  test('pages pair up like a book: the cover alone, then 2–3, 4–5 …', () {
    String pairs(int n) =>
        SidewaysSpreadsLayout.bookSpreads(n)
            .map((s) => s.pageNumbers.join('-'))
            .join(' ');
    expect(pairs(1), '1');
    expect(pairs(4), '1 2-3 4');
    expect(pairs(5), '1 2-3 4-5');
    expect(pairs(0), '');
  });

  group('the layout for each way of reading', () {
    test('without pairs, as before: a column, or a row to swipe', () {
      final scroll = readerPageLayout(
        ScrollMode.continuous,
        ReaderFit.width,
        twoPages: false,
      );
      expect(scroll, const SequentialPagesLayout(fitMode: PdfFitMode.fill));
      final paged = readerPageLayout(
        ScrollMode.paged,
        ReaderFit.page,
        twoPages: false,
      );
      expect(
        paged,
        const SequentialPagesLayout(
          scrollDirection: Axis.horizontal,
          fitMode: PdfFitMode.fit,
        ),
      );
    });

    test('with pairs: facing pages when scrolling, sideways when paged', () {
      expect(
        readerPageLayout(
          ScrollMode.continuous,
          ReaderFit.width,
          twoPages: true,
        ),
        const FacingPagesLayout(fitMode: PdfFitMode.fill),
      );
      expect(
        readerPageLayout(ScrollMode.paged, ReaderFit.page, twoPages: true),
        const SidewaysSpreadsLayout(),
      );
    });
  });

  test('on Windows scrolled pages have their own size, for any zoom', () {
    PdfPageLayoutStrategy layout(ScrollMode mode, {required bool pairs}) =>
        windowsPageLayout(mode, ReaderFit.width, twoPages: pairs);
    expect(
      layout(ScrollMode.continuous, pairs: false),
      const SequentialPagesLayout(),
    );
    expect(
      layout(ScrollMode.continuous, pairs: true),
      const FacingPagesLayout(),
    );
    expect(
      layout(ScrollMode.paged, pairs: true),
      const SidewaysSpreadsLayout(),
    );
  });

  test('the zoom buttons go to the next step, up to the last one', () {
    expect(nextZoomPercent(100, up: true), 110);
    expect(nextZoomPercent(100, up: false), 90);
    // From between two steps, as after the wheel or a fit.
    expect(nextZoomPercent(131, up: true), 150);
    expect(nextZoomPercent(131, up: false), 125);
    expect(nextZoomPercent(600, up: true), 600);
    expect(nextZoomPercent(10, up: false), 10);
  });

  group('SidewaysSpreadsLayout', () {
    const view = Size(900, 400);
    final layout = _resolve(5, view);

    test('each pair has a slot the size of the view, in a row', () {
      expect(layout.documentSize, const Size(900.0 * 3, 400));
      expect(layout.primaryAxis, Axis.horizontal);
      expect(layout.spreads.map((s) => s.pageNumbers.toList()), [
        [1],
        [2, 3],
        [4, 5],
      ]);
    });

    test('the cover sits alone in the middle; then even pages on the left', () {
      final cover = layout.pageLayouts[0];
      expect(cover.center.dx, closeTo(450, 0.001));
      expect(
        _resolve(4, view).pageLayouts[3].center.dx,
        closeTo(2 * 900 + 450, 0.001),
        reason: 'an even last page is alone too',
      );
      final left = layout.pageLayouts[1];
      final right = layout.pageLayouts[2];
      expect(left.right, lessThan(900 + 450));
      expect(right.left, greaterThan(900 + 450));
      expect(left.top, right.top);
    });

    test('every page fits inside its slot, centred top to bottom', () {
      for (final (i, rect) in layout.pageLayouts.indexed) {
        final slot = [0, 1, 1, 2, 2][i];
        expect(rect.left, greaterThanOrEqualTo(slot * 900 + 8));
        expect(rect.right, lessThanOrEqualTo((slot + 1) * 900 - 8));
        expect(rect.top, greaterThanOrEqualTo(8));
        expect(rect.bottom, lessThanOrEqualTo(400 - 8));
        expect(rect.top, closeTo(400 - rect.bottom, 0.001));
      }
    });

    test('a landscape page beside a portrait one is fitted on its own', () {
      final mixed = const SidewaysSpreadsLayout().resolve(
        PdfPageLayoutContext(
          pages: [_Page(), _Page(), _Page(842, 595)],
          viewport: view,
          paged: true,
        ),
      );
      final portrait = mixed.pageLayouts[1];
      final landscape = mixed.pageLayouts[2];
      expect(landscape.width, greaterThan(landscape.height));
      expect(landscape.right, lessThanOrEqualTo(2 * 900 - 8));
      expect(portrait.height, greaterThan(landscape.height));
    });

    test('before the view has a size, pages keep their own size', () {
      final early = _resolve(3, Size.zero);
      expect(early.pageLayouts[1].size, const Size(595, 842));
      expect(early.spreads, hasLength(2));
    });
  });
}
