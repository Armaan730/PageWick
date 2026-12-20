import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import 'annotation_geometry.dart';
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
    for (final TextLine(box: line) in mark.lines) {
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
      return mark.lines.map((line) => line.box).reduce((a, b) => a.merge(b));
    }
  }
  return null;
}

/// Draws the selection outline round [area]: a rounded box of [colour], the
/// same thickness at any [zoom], with an [outlineHalo] either side of it.
void paintSelectionOutline(
  Canvas canvas,
  Rect area, {
  required Color colour,
  required double zoom,
}) {
  final box = RRect.fromRectAndRadius(
    area.inflate(4 / zoom),
    Radius.circular(4 / zoom),
  );
  Paint line(Color colour, double width) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = width / zoom
    ..color = colour;
  canvas
    ..drawRRect(box, line(outlineHalo(colour), 4))
    ..drawRRect(box, line(colour, 2));
}

/// White round a dark outline, black round a light one (dark mode's), so one
/// of the two shows on any page colour.
Color outlineHalo(Color colour) =>
    colour.computeLuminance() > 0.3 ? Colors.black : Colors.white;
