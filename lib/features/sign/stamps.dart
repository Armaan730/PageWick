import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../app/theme/page_colour.dart';
import '../../core/pdf/pdf_service.dart';
import 'signature.dart';

/// Something to put on a page: a signature, initials or the date. [size] and
/// [line] are its own measurements; it's scaled to the page when placed.
@immutable
sealed class Stamp {
  const Stamp();

  Size get size;

  /// How far down it meets the line it's written on, as a share of its
  /// height: 1 at the bottom.
  double get line;

  /// Draws it at its own [size], its top left at the origin, its ink as
  /// [pageColour] shows it.
  void paint(Canvas canvas, PageColour pageColour);
}

class SignatureStamp extends Stamp {
  const SignatureStamp(this.signature);

  final Signature signature;

  @override
  Size get size => signature.bounds.size;

  @override
  double get line =>
      (-signature.bounds.top / signature.bounds.height).clamp(0.0, 1.0);

  @override
  void paint(Canvas canvas, PageColour pageColour) {
    canvas
      ..save()
      ..translate(-signature.bounds.left, -signature.bounds.top);
    paintPenStrokes(
      canvas,
      signature.strokes,
      color: pageColour.apply(signature.color),
      width: signature.width,
    );
    canvas.restore();
  }
}

/// A line of text: typed onto a form that has no fields to fill in
/// ([fontSize] in points, as it's placed), or today's date ([DateStamp]).
class TextStamp extends Stamp {
  TextStamp(this.text, {this.fontSize = 11});

  final String text;

  /// Its own size, before it's scaled to the page.
  final double fontSize;

  static const color = Color(0xFF202124);

  TextPainter _layout(Color colour) => TextPainter(
    // The phone's own font, close to the Helvetica it's saved in. Nothing
    // typed yet still takes a little room, so it can be seen and tapped.
    text: TextSpan(
      text: text.isEmpty ? '\u2007\u2007' : text,
      style: TextStyle(fontSize: fontSize, color: colour, height: 1.2),
    ),
    textDirection: TextDirection.ltr,
    maxLines: 1,
  )..layout();

  late final (Size, double) _measured = () {
    final painter = _layout(color);
    final baseline = painter.computeDistanceToActualBaseline(
      TextBaseline.alphabetic,
    );
    final size = painter.size;
    painter.dispose();
    return (size, baseline);
  }();

  @override
  Size get size => _measured.$1;

  /// A little under the letters, so they don't touch the line.
  @override
  double get line => math.min(1, (_measured.$2 + 2) / size.height);

  /// The letters' own line, as a share of the height.
  double get baseline => _measured.$2 / size.height;

  /// The font's size, as a share of the height.
  double get fontShare => fontSize / size.height;

  /// The same text, changed to [text].
  TextStamp withText(String text) => TextStamp(text, fontSize: fontSize);

  @override
  void paint(Canvas canvas, PageColour pageColour) {
    if (text.isEmpty) return;
    final painter = _layout(pageColour.apply(color))
      ..paint(canvas, Offset.zero);
    painter.dispose();
  }
}

/// Today's date, as text.
class DateStamp extends TextStamp {
  DateStamp(super.text) : super(fontSize: 14);
}

/// A tick, for a box on a form that has no fields to fill in. Its own size
/// is a box of [side] points.
class TickStamp extends Stamp {
  const TickStamp();

  static const side = 12.0;

  @override
  Size get size => const Size.square(side);

  @override
  double get line => 0.5;

  /// The tick's three points in its box, and its pen's width.
  static const points = [Offset(2.2, 6.4), Offset(4.6, 8.8), Offset(9.6, 3.2)];
  static const width = 1.6;

  @override
  void paint(Canvas canvas, PageColour pageColour) => canvas.drawPath(
    Path()..addPolygon(points, false),
    Paint()
      ..color = pageColour.apply(TextStamp.color)
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round,
  );
}

/// A [stamp] on page [page]. [rect] is in points from the top left of the
/// page as it's shown (turned, if it is), which is how the user sees it; it
/// always has the stamp's proportions.
@immutable
class PlacedStamp {
  const PlacedStamp({
    required this.page,
    required this.stamp,
    required this.rect,
  });

  final int page;
  final Stamp stamp;
  final Rect rect;

  PlacedStamp at(Rect rect) =>
      PlacedStamp(page: page, stamp: stamp, rect: rect);
}

/// Kept between a stamp and the page's edge, as a share of the page.
const _margin = 0.015;

/// Where [stamp] goes on a page of [page] points when it's put at [tap]: on
/// the tapped line, its middle under the finger, and inside the page.
Rect stampRect(Stamp stamp, Size page, Offset tap) {
  final side = page.shortestSide;
  final size = stamp.size;
  // The largest it may be, as shares of the page's shorter side.
  final (wide, high) = switch (stamp) {
    SignatureStamp(:final signature) =>
      signature.kind == SignatureKind.signature ? (0.36, 0.2) : (0.15, 0.12),
    DateStamp() => (0.4, 0.028),
    // Typed text and ticks are placed at their own size.
    TextStamp() || TickStamp() => (double.infinity, double.infinity),
  };
  final scale = wide.isInfinite
      ? 1.0
      : math.min(side * wide / size.width, side * high / size.height);
  final placed = size * scale;
  return insidePage(
    Offset(tap.dx - placed.width / 2, tap.dy - placed.height * stamp.line) &
        placed,
    page,
  );
}

/// [rect] moved the least it takes to lie inside a page of [page] points.
Rect insidePage(Rect rect, Size page) {
  final gap = page.shortestSide * _margin;
  double fit(double start, double length, double whole) =>
      start.clamp(gap, math.max(gap, whole - gap - length)).toDouble();
  return Offset(
        fit(rect.left, rect.width, page.width),
        fit(rect.top, rect.height, page.height),
      ) &
      rect.size;
}

/// [rect] made larger or smaller by dragging its bottom right corner by
/// [by], its top left staying put and its proportions kept.
Rect resizedRect(Rect rect, Offset by, Size page) {
  final w = rect.width, h = rect.height;
  // The drag along the rectangle's diagonal.
  final scale = 1 + (by.dx * w + by.dy * h) / (w * w + h * h);
  return scaledRect(rect, scale, page);
}

/// [rect] scaled from its top left corner, kept on the page and large enough
/// to see.
Rect scaledRect(Rect rect, double scale, Size page) {
  final gap = page.shortestSide * _margin;
  final least = page.shortestSide * 0.04 / rect.longestSide;
  final most = math.min(
    (page.width - gap - rect.left) / rect.width,
    (page.height - gap - rect.top) / rect.height,
  );
  return rect.topLeft & (rect.size * scale.clamp(least, math.max(least, most)));
}

/// Draws [stamps] on their page, shown at [pageRect].
void paintStamps(
  Canvas canvas,
  Rect pageRect,
  Size page,
  Iterable<PlacedStamp> stamps, {
  required PageColour pageColour,
}) {
  final scale = pageRect.width / page.width;
  for (final placed in stamps) {
    final at = pageRect.topLeft + placed.rect.topLeft * scale;
    canvas
      ..save()
      ..translate(at.dx, at.dy)
      ..scale(scale * placed.rect.width / placed.stamp.size.width);
    placed.stamp.paint(canvas, pageColour);
    canvas.restore();
  }
}

/// [stamps] for `PdfService.writeStamped`. [pageOf] gives each page as it
/// was shown when they were placed.
Future<List<PdfStamp>> pdfStampsOf(
  Iterable<PlacedStamp> stamps,
  PdfPage Function(int page) pageOf,
) async => [
  for (final placed in stamps)
    switch (placed.stamp) {
      // Helvetica has no such letters, so they'd be left out.
      TextStamp(:final text) when latinText(text) != text => await _picture(
        placed,
        pageOf(placed.page),
      ),
      _ => _pdfStamp(placed, pageOf(placed.page)),
    },
];

/// [placed], drawn as a picture sharp enough to print.
Future<PdfStamp> _picture(PlacedStamp placed, PdfPage page) async {
  const pixelsPerPoint = 300 / 72;
  // Marks above and below some scripts' letters reach outside the line.
  final rect = placed.rect.inflate(placed.rect.height * 0.3);
  final width = (rect.width * pixelsPerPoint).ceil();
  final height = (rect.height * pixelsPerPoint).ceil();
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)
    ..scale(width / rect.width, height / rect.height)
    ..translate(
      placed.rect.left - rect.left,
      placed.rect.top - rect.top,
    )
    ..scale(placed.rect.width / placed.stamp.size.width);
  placed.stamp.paint(canvas, PageColour.normal);
  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  picture.dispose();
  final data = await image.toByteData(
    format: ui.ImageByteFormat.rawStraightRgba,
  );
  image.dispose();
  final pixels = Uint8List.fromList(data!.buffer.asUint8List());
  // PDFium wants blue first.
  for (var i = 0; i < pixels.length; i += 4) {
    final red = pixels[i];
    pixels[i] = pixels[i + 2];
    pixels[i + 2] = red;
  }
  return PdfPictureStamp(
    page: placed.page,
    pixels: pixels,
    width: width,
    height: height,
    corner: rect.bottomLeft.toPdfPoint(page: page),
    right: rect.bottomRight.toPdfPoint(page: page),
    top: rect.topLeft.toPdfPoint(page: page),
  );
}

PdfStamp _pdfStamp(PlacedStamp placed, PdfPage page) {
  final rect = placed.rect;
  final scale = rect.width / placed.stamp.size.width;
  PdfPoint at(Offset shown) => shown.toPdfPoint(page: page);
  switch (placed.stamp) {
    case SignatureStamp(:final signature):
      final origin = rect.topLeft - signature.bounds.topLeft * scale;
      return PdfInkStamp(
        page: placed.page,
        color: signature.color.toARGB32(),
        width: signature.width * scale,
        strokes: [
          for (final stroke in signature.strokes)
            [for (final point in stroke) at(origin + point * scale)],
        ],
      );
    case final TextStamp text:
      final line = rect.top + rect.height * text.baseline;
      return PdfTextStamp(
        page: placed.page,
        color: TextStamp.color.toARGB32(),
        text: text.text,
        start: at(Offset(rect.left, line)),
        end: at(Offset(rect.right, line)),
        size: rect.height * text.fontShare,
      );
    case TickStamp():
      return PdfInkStamp(
        page: placed.page,
        color: TextStamp.color.toARGB32(),
        width: TickStamp.width * scale,
        strokes: [
          [for (final point in TickStamp.points) at(rect.topLeft + point * scale)],
        ],
      );
  }
}

/// A stamp drawn as large as fits, in the middle: in the list of saved
/// signatures, and in the bar while it's waiting to be placed (always on
/// white paper, as on the page), or in a form's signature box, in the
/// page's colours ([pageColour]).
class StampPicture extends StatelessWidget {
  const StampPicture(
    this.stamp, {
    super.key,
    this.pageColour = PageColour.normal,
  });

  final Stamp stamp;
  final PageColour pageColour;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _StampPainter(stamp, pageColour),
    size: Size.infinite,
  );
}

class _StampPainter extends CustomPainter {
  const _StampPainter(this.stamp, this.pageColour);

  final Stamp stamp;
  final PageColour pageColour;

  @override
  void paint(Canvas canvas, Size size) {
    final own = stamp.size;
    final scale = math.min(size.width / own.width, size.height / own.height);
    final left = (size.width - own.width * scale) / 2;
    final top = (size.height - own.height * scale) / 2;
    canvas
      ..save()
      ..translate(left, top)
      ..scale(scale);
    stamp.paint(canvas, pageColour);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_StampPainter old) =>
      old.stamp != stamp || old.pageColour != pageColour;
}
