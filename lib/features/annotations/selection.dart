import 'package:pdfrx/pdfrx.dart';

import 'ink.dart';
import 'text_marks.dart';

/// How near a tap must land to a mark or stroke to pick it, in logical
/// pixels on screen (about a fingertip's slack).
const selectReach = 12.0;

/// What a tap at [point] (PDF coordinates) lands on: the id of the pen
/// stroke or text mark within [reach] PDF points of it. Strokes are drawn
/// over the marks, so they come first, and among each the newest wins (it's
/// drawn on top). Null when the tap is on neither.
int? annotationAt(
  PdfPoint point, {
  required List<TextMark> marks,
  required List<InkStroke> strokes,
  required double reach,
}) {
  for (final stroke in strokes.reversed) {
    final id = stroke.id;
    // strokeTouches adds the stroke's own half-width.
    if (id != null && strokeTouches(stroke, point, reach)) {
      return id;
    }
  }
  for (final mark in marks.reversed) {
    for (final line in mark.lines) {
      if (point.x >= line.left - reach &&
          point.x <= line.right + reach &&
          point.y >= line.bottom - reach &&
          point.y <= line.top + reach) {
        return mark.id;
      }
    }
  }
  return null;
}

/// What the selection outline goes round: every line of a text mark, or
/// the whole of a stroke. Null when [id] isn't among them.
PdfRect? selectionBounds(
  int id, {
  required List<TextMark> marks,
  required List<InkStroke> strokes,
}) {
  for (final stroke in strokes) {
    if (stroke.id == id) {
      return inkBounds(InkShape(stroke.width, stroke.points));
    }
  }
  for (final mark in marks) {
    if (mark.id == id && mark.lines.isNotEmpty) {
      return mark.lines.reduce((a, b) => a.merge(b));
    }
  }
  return null;
}
