import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show immutable;
import 'package:pdfrx/pdfrx.dart';

/// One line of marked text: its box on the unturned page (PDF coordinates),
/// and which way it reads there.
///
/// A PDF can store a page's text sideways or upside down and turn the page to
/// show it upright, so "under the text" isn't always the bottom of [box].
@immutable
class TextLine {
  const TextLine(this.box, [this.turns = 0]);

  final PdfRect box;

  /// Quarter turns anticlockwise from ordinary text: 0 reads to the right,
  /// 1 up the page, 2 to the left (upside down), 3 down the page.
  final int turns;

  /// [box] as it is once the text is turned to read to the right. Only for
  /// working things out: the page around it isn't turned with it.
  PdfRect get upright => _turn(box, 4 - turns);

  /// The line whose [upright] box is [upright].
  factory TextLine.fromUpright(PdfRect upright, int turns) =>
      TextLine(_turn(upright, turns), turns);

  @override
  bool operator ==(Object other) =>
      other is TextLine && other.box == box && other.turns == turns;

  @override
  int get hashCode => Object.hash(box, turns);

  @override
  String toString() => 'TextLine($box, $turns)';
}

/// [r] turned a number of quarter turns anticlockwise about 0,0.
PdfRect _turn(PdfRect r, int quarters) => switch (quarters % 4) {
  1 => PdfRect(-r.top, r.right, -r.bottom, r.left),
  2 => PdfRect(-r.right, -r.bottom, -r.left, -r.top),
  3 => PdfRect(r.bottom, -r.left, r.top, -r.right),
  _ => r,
};

/// The lines of text in [range], ready to mark.
List<TextLine> textLinesOf(PdfPageTextRange range) {
  final byTurns = <int, List<PdfRect>>{};
  for (final piece in range.enumerateFragmentBoundingRects()) {
    final turns = _turnsOf(piece.fragment);
    (byTurns[turns] ??= []).add(TextLine(piece.bounds, turns).upright);
  }
  return [
    for (final MapEntry(key: turns, value: boxes) in byTurns.entries)
      for (final line in mergeLineRects(boxes))
        TextLine.fromUpright(line, turns),
  ];
}

/// Hebrew and Arabic letters, which read to the left when upright.
final _rightToLeft = RegExp('[\u0590-\u08FF\uFB1D-\uFDFF\uFE70-\uFEFF]');

/// Which way [word] reads ([TextLine.turns]), from where its last letter is
/// seen from its first. One letter alone doesn't say, so then the whole line
/// it's on is asked.
int _turnsOf(PdfPageTextFragment word) {
  final page = word.pageText;
  var (start, end) = (word.index, word.end);
  var way = _way(page, start, end);
  if (way == null) {
    final text = page.fullText;
    start = start == 0 ? 0 : text.lastIndexOf('\n', start - 1) + 1;
    final lineEnd = text.indexOf('\n', end);
    end = lineEnd < 0 ? text.length : lineEnd;
    way = _way(page, start, end);
  }
  if (way == null) return 0;
  if (_rightToLeft.hasMatch(page.fullText.substring(start, end))) {
    // Across the page it's taken as upright: some PDFs keep these letters
    // backwards, so their order can't tell upside down from upright.
    return way.isEven ? 0 : (way + 2) % 4;
  }
  return way;
}

int? _way(PdfPageText page, int start, int end) {
  if (end - start < 2) return null;
  final first = page.charRects[start].center;
  final last = page.charRects[end - 1].center;
  final (dx, dy) = (last.x - first.x, last.y - first.y);
  if (math.max(dx.abs(), dy.abs()) < 0.01) return null;
  if (dx.abs() >= dy.abs()) return dx > 0 ? 0 : 2;
  return dy > 0 ? 1 : 3;
}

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

/// Saves lines for the `geometry` column: `[[left, top, right, bottom], …]`
/// in PDF points, to a hundredth of a point. Text that's turned on the page
/// has its [TextLine.turns] as a fifth number.
String encodeLines(List<TextLine> lines) => jsonEncode([
  for (final TextLine(box: r, :turns) in lines)
    [
      for (final v in [r.left, r.top, r.right, r.bottom]) _round(v),
      if (turns != 0) turns,
    ],
]);

/// Reads lines saved by [encodeLines]. Anything else gives no lines, so one
/// damaged row can't stop a document from opening.
List<TextLine> decodeLines(String geometry) {
  try {
    final decoded = jsonDecode(geometry);
    if (decoded is! List) return const [];
    return [
      for (final box in decoded)
        if (box is List &&
            (box.length == 4 || box.length == 5) &&
            box.every((v) => v is num))
          TextLine(
            PdfRect(
              (box[0] as num).toDouble(),
              (box[1] as num).toDouble(),
              (box[2] as num).toDouble(),
              (box[3] as num).toDouble(),
            ),
            box.length == 5 ? (box[4] as num).toInt() % 4 : 0,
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
