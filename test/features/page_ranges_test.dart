import 'package:flutter_test/flutter_test.dart';
import 'package:pagewick/features/combine/combine_screen.dart';
import 'package:pagewick/features/split/extract_pages_screen.dart';
import 'package:pagewick/features/split/page_ranges.dart';

void main() {
  group('parsePageRanges', () {
    test('reads single pages and ranges in the order typed', () {
      final parsed = parsePageRanges('1-3, 7, 10-12', 20);
      expect(parsed.isValid, isTrue);
      expect(parsed.ranges, [
        [1, 2, 3],
        [7],
        [10, 11, 12],
      ]);
      expect(parsed.pages, [1, 2, 3, 7, 10, 11, 12]);
    });

    test('takes semicolons, en and em dashes, and stray spaces', () {
      final parsed = parsePageRanges(' 2 – 4 ;5—6,, 9 ', 10);
      expect(parsed.ranges, [
        [2, 3, 4],
        [5, 6],
        [9],
      ]);
    });

    test('a range written backwards counts down', () {
      expect(parsePageRanges('5-3', 5).pages, [5, 4, 3]);
    });

    test('repeats are kept', () {
      expect(parsePageRanges('2, 2, 1-2', 3).pages, [2, 2, 1, 2]);
    });

    test('nothing typed is empty', () {
      expect(parsePageRanges('', 5).error, PageRangeError.empty);
      expect(parsePageRanges(' , ; ', 5).error, PageRangeError.empty);
    });

    test('anything else is not understood', () {
      for (final text in ['a', '1-', '-3', '1-2-3', '1.5', '3 4', '1 to 3']) {
        expect(
          parsePageRanges(text, 10).error,
          PageRangeError.notUnderstood,
          reason: text,
        );
      }
    });

    test('pages outside the document are out of range', () {
      expect(parsePageRanges('0', 5).error, PageRangeError.outOfRange);
      expect(parsePageRanges('4-6', 5).error, PageRangeError.outOfRange);
      expect(parsePageRanges('1, 6', 5).error, PageRangeError.outOfRange);
      expect(parsePageRanges('1-5', 5).isValid, isTrue);
    });

    test('a number too long for the app is out of range, not a crash', () {
      const huge = '99999999999999999999999';
      expect(parsePageRanges(huge, 5).error, PageRangeError.outOfRange);
      expect(parsePageRanges('1-$huge', 5).error, PageRangeError.outOfRange);
    });
  });

  group('everyNPages', () {
    test('runs of the size, the last one shorter', () {
      expect(everyNPages(7, 3), [
        [1, 2, 3],
        [4, 5, 6],
        [7],
      ]);
    });

    test('a size past the end is one run', () {
      expect(everyNPages(4, 10), [
        [1, 2, 3, 4],
      ]);
    });

    test('size one is a page each', () {
      expect(everyNPages(3, 1), [
        [1],
        [2],
        [3],
      ]);
    });
  });

  group('describePages', () {
    test('joins runs of following pages', () {
      expect(describePages([1, 2, 3, 7]), '1-3, 7');
      expect(describePages([4]), '4');
      expect(describePages([5, 4, 3]), '5, 4, 3');
      expect(describePages([1, 2, 2, 3]), '1-2, 2-3');
    });
  });

  group('file names', () {
    test('an extract names its pages', () {
      expect(
        extractedPdfName('Book.pdf', [1, 2, 3, 7]),
        'Book (pages 1-3, 7).pdf',
      );
      expect(extractedPdfName('Book', [2]), 'Book (page 2).pdf');
    });

    test('a long list of pages is shortened', () {
      final pages = [for (var page = 1; page <= 40; page += 2) page];
      expect(extractedPdfName('Book.pdf', pages), 'Book (selected pages).pdf');
    });

    test('a combined PDF is named after the time', () {
      expect(
        combinedPdfName(DateTime(2026, 12, 7, 9, 5)),
        'Combined 2026-12-07 09.05.pdf',
      );
    });
  });
}
