import 'dart:ui' show Rect;

import 'package:flutter_test/flutter_test.dart';
import 'package:pagewick/features/annotations/annotation_geometry.dart';
import 'package:pagewick/features/annotations/text_marks.dart';
import 'package:pdfrx/pdfrx.dart';

/// Marking text a PDF stores sideways or upside down, with a page rotation
/// that shows it upright (test_assets/turned-text.pdf).
void main() {
  late PdfDocument document;

  setUp(() async {
    await pdfrxInitialize();
    document = await PdfDocument.openFile('test_assets/turned-text.pdf');
  });
  tearDown(() => document.dispose());

  /// The lines of [words] on page [number], as selecting them gives them.
  Future<List<TextLine>> linesOf(int number, String words) async {
    final text = await document.pages[number - 1].loadStructuredText();
    final start = text.fullText.indexOf(words);
    expect(start, isNonNegative, reason: '"$words" is on page $number');
    return textLinesOf(
      PdfPageTextRange(pageText: text, start: start, end: start + words.length),
    );
  }

  /// [box] as the page shows it, y down.
  Rect shown(int number, PdfRect box) =>
      box.toRect(page: document.pages[number - 1]);

  for (final (number, stored, turns) in [
    (1, 'anticlockwise', 1),
    (2, 'upside down', 2),
    (3, 'clockwise', 3),
  ]) {
    test('text stored $stored: the lines run under and through it', () async {
      final line = (await linesOf(number, 'text that reads upright')).single;
      expect(line.turns, turns);

      final text = shown(number, line.box);
      expect(text.width, greaterThan(100), reason: 'one line, shown upright');
      expect(text.height, lessThan(20));

      final under = shown(number, underlineOf(line));
      expect(under.left, closeTo(text.left, 0.01));
      expect(under.right, closeTo(text.right, 0.01));
      expect(under.bottom, closeTo(text.bottom, 0.01));
      expect(under.height, closeTo(text.height * 0.07, 0.01));

      final through = shown(number, strikeoutOf(line));
      expect(through.width, closeTo(text.width, 0.01));
      expect(through.center.dy, closeTo(text.center.dy, 0.01));
    });
  }

  test('a single letter reads the way its line does', () async {
    // The 1 of "Line 1".
    expect((await linesOf(1, '1')).single.turns, 1);
    expect((await linesOf(2, '1')).single.turns, 2);
  });

  test('a label up the margin of an ordinary page', () async {
    final line = (await linesOf(4, 'running up')).single;
    expect(line.turns, 1);
    // Read with the head tilted left, under it is the right side.
    final under = underlineOf(line);
    expect(under.right, closeTo(line.box.right, 0.01));
    expect(under.height, closeTo(line.box.height, 0.01));
  });

  test(
    'ordinary text is as it was, on a page turned on its side too',
    () async {
      for (final number in [4, 5]) {
        final line = (await linesOf(number, 'text that reads')).single;
        expect(line.turns, 0);
        expect(underlineOf(line).bottom, line.box.bottom);
      }
    },
  );

  group('letters that read to the left', () {
    /// A word whose letters go from [x1],[y1] to [x2],[y2].
    int turnsOf(String word, double x1, double y1, double x2, double y2) {
      final n = word.length;
      final rects = [
        for (var i = 0; i < n; i++)
          () {
            final x = x1 + (x2 - x1) * i / (n - 1);
            final y = y1 + (y2 - y1) * i / (n - 1);
            return PdfRect(x - 5, y + 5, x + 5, y - 5);
          }(),
      ];
      final fragments = <PdfPageTextFragment>[];
      final page = PdfPageText(
        pageNumber: 1,
        fullText: word,
        charRects: rects,
        fragments: fragments,
      );
      fragments.add(
        PdfPageTextFragment(
          pageText: page,
          index: 0,
          length: n,
          bounds: rects.reduce((a, b) => a.merge(b)),
          charRects: rects,
          direction: PdfTextDirection.rtl,
        ),
      );
      return textLinesOf(PdfPageTextRange(pageText: page, start: 0, end: n))
          .single
          .turns;
    }

    test('Hebrew and Arabic across the page are upright', () {
      expect(turnsOf('שלום', 200, 100, 150, 100), 0);
      expect(turnsOf('سلام', 200, 100, 150, 100), 0);
      // Kept backwards by some PDFs.
      expect(turnsOf('שלום', 150, 100, 200, 100), 0);
    });

    test('and down the page they are turned anticlockwise', () {
      expect(turnsOf('שלום', 100, 200, 100, 150), 1);
      expect(turnsOf('hello', 100, 200, 100, 150), 3);
    });
  });
}
