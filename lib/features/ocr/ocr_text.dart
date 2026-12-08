import 'package:material_ui/material_ui.dart' show Rect;
import 'package:pdfrx/pdfrx.dart';

import 'recognised_page.dart';

/// [recognised] as a page text like the one pdfrx reads from a PDF's own
/// text layer, so that search can find and highlight recognised words the
/// same way: the words of a line with a space between them, a line break
/// between lines and a blank line between blocks, as in
/// [RecognisedPage.text].
///
/// The recogniser gives each word's box but not each letter's, so a word's
/// box is shared out evenly between its letters, along the line as it reads
/// on screen (on a turned page that runs up or down the stored page). A
/// space covers the gap to the next word; a line break sits at the end of
/// its line, with no width.
PdfPageText ocrPageText(RecognisedPage recognised, PdfPage page) {
  final text = StringBuffer();
  final charRects = <PdfRect>[];
  final lines = <({int index, int length, PdfRect bounds})>[];
  // Filled in once the page text exists: a fragment points back to it.
  final fragments = <PdfPageTextFragment>[];

  // Boxes as they are on screen (y down, the page turned upright), and back.
  Rect upright(PdfRect box) => box.toRect(page: page);
  PdfRect stored(Rect box) => box.toPdfRect(page: page);

  int? block;
  Rect? lineEnd; // the last word of the line before
  for (final line in recognised.lines) {
    if (lineEnd case final end?) {
      final breaks = line.block == block ? '\n' : '\n\n';
      for (var i = 0; i < breaks.length; i++) {
        text.write('\n');
        charRects.add(
          stored(Rect.fromLTRB(end.right, end.top, end.right, end.bottom)),
        );
      }
    }
    block = line.block;
    final start = text.length;
    Rect? previous;
    for (final word in line.words) {
      final box = upright(word.box);
      if (previous != null) {
        text.write(' ');
        final left = previous.right;
        final right = box.left > left ? box.left : left;
        charRects.add(
          stored(Rect.fromLTRB(left, previous.top, right, previous.bottom)),
        );
      }
      text.write(word.text);
      final n = word.text.length;
      for (var i = 0; i < n; i++) {
        charRects.add(
          stored(
            Rect.fromLTRB(
              box.left + box.width * i / n,
              box.top,
              box.left + box.width * (i + 1) / n,
              box.bottom,
            ),
          ),
        );
      }
      previous = box;
    }
    lineEnd = previous;
    lines.add((
      index: start,
      length: text.length - start,
      bounds: charRects.boundingRect(start: start, end: text.length),
    ));
  }

  final full = PdfPageText(
    pageNumber: page.pageNumber,
    fullText: text.toString(),
    charRects: charRects,
    fragments: fragments,
  );
  for (final (i, line) in lines.indexed) {
    // Every character must be in a fragment: a line's fragment takes the
    // breaks after it too.
    final end = i + 1 < lines.length
        ? lines[i + 1].index
        : full.fullText.length;
    fragments.add(
      PdfPageTextFragment(
        pageText: full,
        index: line.index,
        length: end - line.index,
        bounds: line.bounds,
        charRects: charRects.sublist(line.index, end),
        direction: PdfTextDirection.ltr,
      ),
    );
  }
  return full;
}
