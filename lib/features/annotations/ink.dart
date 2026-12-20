import 'dart:convert';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../app/theme/page_colour.dart';
import '../../core/storage/database.dart';
import '../../core/storage/tables.dart';

/// One stroke of the pen, in PDF page coordinates.
class InkStroke {
  const InkStroke({
    this.id,
    required this.color,
    required this.width,
    required this.points,
  });

  InkStroke.of(Annotation annotation, InkShape shape)
    : this(
        id: annotation.id,
        color: Color(annotation.color),
        width: shape.width,
        points: shape.points,
      );

  /// Null while it's still being drawn.
  final int? id;
  final Color color;

  /// The line's width in PDF points, so it grows with the page as it's
  /// zoomed, like ink on paper.
  final double width;
  final List<PdfPoint> points;

  InkStroke withPoint(PdfPoint point) =>
      InkStroke(color: color, width: width, points: [...points, point]);
}

/// What a stroke's `geometry` holds: its width and its points.
class InkShape {
  const InkShape(this.width, this.points);

  final double width;
  final List<PdfPoint> points;
}

/// `{"w":3,"p":[x1,y1,x2,y2,…]}`, to a hundredth of a point.
String encodeInk(double width, List<PdfPoint> points) => jsonEncode({
  'w': _round(width),
  'p': [
    for (final p in points) ...[_round(p.x), _round(p.y)],
  ],
});

/// Null when [geometry] isn't a stroke.
InkShape? decodeInk(String geometry) {
  try {
    final json = jsonDecode(geometry);
    if (json is! Map) return null;
    final width = json['w'];
    final flat = json['p'];
    if (width is! num || width <= 0 || flat is! List || flat.length < 2) {
      return null;
    }
    if (flat.length.isOdd || flat.any((v) => v is! num)) return null;
    return InkShape(width.toDouble(), [
      for (var i = 0; i < flat.length; i += 2)
        PdfPoint((flat[i] as num).toDouble(), (flat[i + 1] as num).toDouble()),
    ]);
  } on FormatException {
    return null;
  }
}

num _round(double v) {
  final r = (v * 100).round() / 100;
  return r == r.roundToDouble() ? r.toInt() : r;
}

/// The strokes of a document, by page. One that can't be read is left out.
Map<int, List<InkStroke>> inkByPage(Iterable<Annotation> annotations) {
  final byPage = <int, List<InkStroke>>{};
  for (final annotation in annotations) {
    if (annotation.kind != AnnotationKind.ink) continue;
    final shape = decodeInk(annotation.geometry);
    if (shape == null) continue;
    (byPage[annotation.page] ??= []).add(InkStroke.of(annotation, shape));
  }
  return byPage;
}

/// What a stroke covers, line width included.
PdfRect inkBounds(InkShape shape) {
  var left = double.infinity, right = -double.infinity;
  var bottom = double.infinity, top = -double.infinity;
  for (final p in shape.points) {
    left = math.min(left, p.x);
    right = math.max(right, p.x);
    bottom = math.min(bottom, p.y);
    top = math.max(top, p.y);
  }
  final half = shape.width / 2;
  return PdfRect(left - half, top + half, right + half, bottom - half);
}

/// Fewer points for the same line: drops points that lie within
/// [tolerance] (PDF points) of the line through their neighbours
/// (Ramer–Douglas–Peucker). The ends are always kept.
List<PdfPoint> simplifyStroke(List<PdfPoint> points, double tolerance) {
  if (points.length < 3) return points;
  final keep = List.filled(points.length, false)
    ..[0] = true
    ..[points.length - 1] = true;
  final spans = <(int, int)>[(0, points.length - 1)];
  while (spans.isNotEmpty) {
    final (first, last) = spans.removeLast();
    var farthest = -1;
    var distance = tolerance;
    for (var i = first + 1; i < last; i++) {
      final d = _toSegment(points[i], points[first], points[last]);
      if (d > distance) {
        distance = d;
        farthest = i;
      }
    }
    if (farthest < 0) continue;
    keep[farthest] = true;
    spans
      ..add((first, farthest))
      ..add((farthest, last));
  }
  return [
    for (var i = 0; i < points.length; i++)
      if (keep[i]) points[i],
  ];
}

/// How far [p] is from the segment [a]–[b].
double _toSegment(PdfPoint p, PdfPoint a, PdfPoint b) {
  final dx = b.x - a.x, dy = b.y - a.y;
  final lengthSquared = dx * dx + dy * dy;
  var t = lengthSquared == 0
      ? 0.0
      : ((p.x - a.x) * dx + (p.y - a.y) * dy) / lengthSquared;
  t = t.clamp(0.0, 1.0);
  final x = a.x + t * dx - p.x, y = a.y + t * dy - p.y;
  return math.sqrt(x * x + y * y);
}

/// Whether the eraser at [point] with [radius] (PDF points) touches [stroke].
bool strokeTouches(InkStroke stroke, PdfPoint point, double radius) {
  final reach = radius + stroke.width / 2;
  final points = stroke.points;
  if (points.length == 1) {
    return _toSegment(point, points[0], points[0]) <= reach;
  }
  for (var i = 1; i < points.length; i++) {
    if (_toSegment(point, points[i - 1], points[i]) <= reach) return true;
  }
  return false;
}

/// A smooth line through [points] (two or more): a curve from the middle of
/// each segment to the next, bending at each point. `stamp_writer.dart`
/// writes the same curve into a PDF.
Path smoothPath(List<Offset> points) {
  final path = Path()..moveTo(points[0].dx, points[0].dy);
  for (var i = 1; i < points.length - 1; i++) {
    final mid = (points[i] + points[i + 1]) / 2;
    path.quadraticBezierTo(points[i].dx, points[i].dy, mid.dx, mid.dy);
  }
  return path..lineTo(points.last.dx, points.last.dy);
}

/// Draws [strokes] on a page shown at [pageRect] (the viewer's page paint
/// callback), as smooth lines ([smoothPath]).
///
/// The ink goes through the page's colour ([pageColour]) as if it were
/// printed on the page: black ink turns light on a Night page, and a red
/// line stays red.
void paintInk(
  Canvas canvas,
  Rect pageRect,
  PdfPage page,
  Iterable<InkStroke> strokes, {
  required PageColour pageColour,
}) {
  final scale = pageRect.width / page.width;
  Offset at(PdfPoint p) =>
      p.toOffset(page: page, scaledPageSize: pageRect.size) + pageRect.topLeft;
  for (final stroke in strokes) {
    if (stroke.points.isEmpty) continue;
    final paint = Paint()
      ..color = pageColour.apply(stroke.color)
      ..strokeWidth = stroke.width * scale
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    final points = stroke.points.map(at).toList();
    if (points.length == 1) {
      canvas.drawCircle(
        points.single,
        paint.strokeWidth / 2,
        paint..style = PaintingStyle.fill,
      );
      continue;
    }
    canvas.drawPath(smoothPath(points), paint);
  }
}
