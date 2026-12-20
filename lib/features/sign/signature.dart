import 'dart:convert';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../annotations/ink.dart' show smoothPath;

enum SignatureKind { signature, initials }

/// A signature (or initials) as drawn on the pad. The numbers are the pad's
/// own: y runs down and is 0 on the pad's line, so the signature can sit on
/// the line in a PDF the way it sat on that one. Only the proportions
/// matter; it's scaled to the page when it's placed.
@immutable
class Signature {
  Signature({
    required this.id,
    required this.kind,
    required this.color,
    required this.width,
    required this.strokes,
  });

  final String id;
  final SignatureKind kind;
  final Color color;

  /// The pen's width.
  final double width;

  /// The pen strokes, none of them empty.
  final List<List<Offset>> strokes;

  /// What the ink covers, the pen's width included.
  late final Rect bounds = () {
    var box = Rect.fromPoints(strokes.first.first, strokes.first.first);
    for (final point in strokes.expand((stroke) => stroke)) {
      box = Rect.fromLTRB(
        math.min(box.left, point.dx),
        math.min(box.top, point.dy),
        math.max(box.right, point.dx),
        math.max(box.bottom, point.dy),
      );
    }
    return box.inflate(width / 2);
  }();

  Map<String, Object> toJson() => {
    'id': id,
    'kind': kind.name,
    'color': color.toARGB32(),
    'width': _round(width),
    'strokes': [
      for (final stroke in strokes)
        [
          for (final point in stroke) ...[_round(point.dx), _round(point.dy)],
        ],
    ],
  };

  /// Null when [json] isn't a signature this version can read.
  static Signature? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'], color = json['color'], width = json['width'];
    final kind = SignatureKind.values.asNameMap()[json['kind']];
    final lines = json['strokes'];
    if (id is! String || kind == null || color is! int) return null;
    if (width is! num || width <= 0 || lines is! List) return null;
    final strokes = <List<Offset>>[];
    for (final line in lines) {
      if (line is! List || line.isEmpty || line.length.isOdd) return null;
      if (line.any((v) => v is! num)) return null;
      strokes.add([
        for (var i = 0; i < line.length; i += 2)
          Offset((line[i] as num).toDouble(), (line[i + 1] as num).toDouble()),
      ]);
    }
    if (strokes.isEmpty) return null;
    return Signature(
      id: id,
      kind: kind,
      color: Color(color),
      width: width.toDouble(),
      strokes: strokes,
    );
  }
}

/// Saved signatures as text, and back. One that can't be read is left out;
/// throws [FormatException] when none of it makes sense.
String encodeSignatures(List<Signature> signatures) =>
    jsonEncode([for (final s in signatures) s.toJson()]);

List<Signature> decodeSignatures(String text) {
  final json = jsonDecode(text);
  if (json is! List) throw const FormatException('Not a list of signatures');
  return [for (final one in json) ?Signature.fromJson(one)];
}

num _round(double v) {
  final r = (v * 100).round() / 100;
  return r == r.roundToDouble() ? r.toInt() : r;
}

/// Draws [strokes] with a round pen.
void paintPenStrokes(
  Canvas canvas,
  Iterable<List<Offset>> strokes, {
  required Color color,
  required double width,
}) {
  final pen = Paint()
    ..color = color
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..style = PaintingStyle.stroke;
  final dot = Paint()..color = color;
  for (final stroke in strokes) {
    if (stroke.isEmpty) continue;
    if (stroke.length == 1) {
      canvas.drawCircle(stroke.single, width / 2, dot);
    } else {
      canvas.drawPath(smoothPath(stroke), pen);
    }
  }
}
