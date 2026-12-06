import 'dart:convert';
import 'dart:math' as math;

import 'package:pdfrx/pdfrx.dart';

/// Joins the boxes of marked text (one per word or run of letters) into one
/// box per line, so a highlight is a single band with no seams between words
/// (PLAN.md, Phase 9).
///
/// Boxes are on the same line when they overlap by more than half the
/// height of the shorter one. They join only when they are close: the two
/// columns of a page sit on the same lines but stay separate boxes.
List<PdfRect> mergeLineRects(Iterable<PdfRect> rects) {
  final boxes = rects.where((r) => r.width > 0 && r.height > 0).toList()
    // Top to bottom (PDF y grows upwards), then left to right.
    ..sort((a, b) {
      final byTop = b.top.compareTo(a.top);
      return byTop != 0 ? byTop : a.left.compareTo(b.left);
    });
  final lines = <PdfRect>[];
  for (final box in boxes) {
    final i = lines.indexWhere((line) => _joins(line, box));
    if (i < 0) {
      lines.add(box);
    } else {
      lines[i] = lines[i].merge(box);
    }
  }
  return lines;
}

bool _joins(PdfRect line, PdfRect box) {
  final overlap =
      math.min(line.top, box.top) - math.max(line.bottom, box.bottom);
  if (overlap <= 0.5 * math.min(line.height, box.height)) return false;
  final gap = math.max(box.left - line.right, line.left - box.right);
  return gap <= 1.5 * math.max(line.height, box.height);
}

/// Saves boxes for the `geometry` column: `[[left, top, right, bottom], …]`
/// in PDF points, to a hundredth of a point.
String encodeRects(List<PdfRect> rects) => jsonEncode([
  for (final r in rects)
    [
      for (final v in [r.left, r.top, r.right, r.bottom]) _round(v),
    ],
]);

/// Reads boxes saved by [encodeRects]. Anything else gives no boxes, so one
/// damaged row can't stop a document from opening.
List<PdfRect> decodeRects(String geometry) {
  try {
    final decoded = jsonDecode(geometry);
    if (decoded is! List) return const [];
    return [
      for (final box in decoded)
        if (box is List && box.length == 4 && box.every((v) => v is num))
          PdfRect(
            (box[0] as num).toDouble(),
            (box[1] as num).toDouble(),
            (box[2] as num).toDouble(),
            (box[3] as num).toDouble(),
          ),
    ];
  } on FormatException {
    return const [];
  }
}

num _round(double v) {
  final r = (v * 100).round() / 100;
  return r == r.roundToDouble() ? r.round() : r;
}

/// Saves a point for the `geometry` column of a note: `[x, y]` in PDF
/// points, to a hundredth of a point.
String encodePoint(PdfPoint point) =>
    jsonEncode([_round(point.x), _round(point.y)]);

/// Reads a point saved by [encodePoint], or null when it isn't one.
PdfPoint? decodePoint(String geometry) {
  try {
    final decoded = jsonDecode(geometry);
    if (decoded is List &&
        decoded.length == 2 &&
        decoded.every((v) => v is num)) {
      return PdfPoint(
        (decoded[0] as num).toDouble(),
        (decoded[1] as num).toDouble(),
      );
    }
  } on FormatException {
    // Falls through: not a point.
  }
  return null;
}
