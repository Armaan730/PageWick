import 'package:flutter_test/flutter_test.dart';
import 'package:pagewick/features/thumbnails/thumbnails_screen.dart';

void main() {
  group('ThumbnailGrid.columnsFor', () {
    test('about three columns on a phone, more on wider screens', () {
      expect(ThumbnailGrid.columnsFor(411), 3); // typical phone portrait
      expect(ThumbnailGrid.columnsFor(900), 7); // landscape or tablet
    });

    test('always at least one column', () {
      expect(ThumbnailGrid.columnsFor(50), 1);
    });
  });

  group('thumbnailScrollOffset', () {
    test('page 1 needs no scrolling', () {
      expect(thumbnailScrollOffset(pageNumber: 1, gridWidth: 411), 0);
    });

    test('pages in the same row share an offset', () {
      final a = thumbnailScrollOffset(pageNumber: 4, gridWidth: 411);
      final b = thumbnailScrollOffset(pageNumber: 6, gridWidth: 411);
      expect(a, b); // row 2 (pages 4 to 6) in three columns
      expect(a, greaterThan(0));
    });

    test('each row further down adds the same amount', () {
      final row2 = thumbnailScrollOffset(pageNumber: 4, gridWidth: 411);
      final row3 = thumbnailScrollOffset(pageNumber: 7, gridWidth: 411);
      expect(row3, closeTo(2 * row2, 0.001));
    });
  });
}
