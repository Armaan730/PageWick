import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';
import 'wick_motion.dart';

/// How far a PDF has been read, as a wick: wavy up to the flame, straight
/// after it. As wide as it's allowed to be. Decoration, so the page number
/// goes beside it in words.
class Wick extends StatelessWidget {
  const Wick({
    super.key,
    required this.value,
    required this.colour,
    required this.track,
    this.small = false,
    this.motion,
  });

  /// 0 to 1. A wick with [motion] takes it from there.
  final double value;

  /// The part that's read, then the part that isn't.
  final Color colour;
  final Color track;

  /// For a dock, under the page number.
  final bool small;

  /// Moves it: see [BurningWick]. Still without it.
  final ValueListenable<WickFrame>? motion;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size(double.infinity, small ? 18 : 26),
    painter: _WickPainter(
      value: value.clamp(0, 1),
      colour: colour,
      track: track,
      small: small,
      rightToLeft: Directionality.of(context) == TextDirection.rtl,
      motion: motion,
    ),
  );
}

class _WickPainter extends CustomPainter {
  _WickPainter({
    required this.value,
    required this.colour,
    required this.track,
    required this.small,
    required this.rightToLeft,
    this.motion,
  }) : super(repaint: motion);

  final double value;
  final Color colour;
  final Color track;
  final bool small;
  final bool rightToLeft;
  final ValueListenable<WickFrame>? motion;

  @override
  void paint(Canvas canvas, Size size) {
    if (rightToLeft) {
      canvas
        ..translate(size.width, 0)
        ..scale(-1, 1);
    }
    final flame = small ? 0.66 : 1.0; // the flame's size
    final halfWave = small ? 4.5 : 9.0;
    final rise = small ? 4.4 : 6.4;
    final y = size.height - (small ? 6 : 8);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = small ? 3 : 4
      ..strokeCap = StrokeCap.round;

    // Whole half-waves only, and always one, so the flame stands on a wick.
    final room = size.width - 2 - 13 * flame;
    double burntTo(double value) =>
        2 + math.max(1, (room * value / halfWave).floor()) * halfWave;
    final now = motion?.value ?? WickFrame(from: value);
    final end = ui.lerpDouble(burntTo(now.from), burntTo(now.to), now.burnt)!;
    final wave = Path()..moveTo(2, y);
    for (var i = 0; i < (end - 2) / halfWave; i++) {
      wave.relativeQuadraticBezierTo(
        halfWave / 2,
        i.isEven ? -rise : rise,
        halfWave,
        0,
      );
    }
    // Where the light is, and how brightly the flame answers as it goes by.
    const before = -30.0;
    final after = size.width + 30;
    final light = switch (now) {
      WickFrame(:final pass?) => ui.lerpDouble(before, after, pass)!,
      WickFrame(:final sweep?) when sweep < 1 => ui.lerpDouble(
        before,
        end,
        sweep,
      )!,
      WickFrame(:final sweep?) => ui.lerpDouble(end, after, sweep - 1)!,
      _ => null,
    };
    final near = now.pass == null || light == null
        ? 0.0
        : math.exp(-math.pow((light - end) / 15, 2));

    final rest = end + 16 * flame;
    if (rest < size.width - 2) {
      final from = Offset(rest, y), to = Offset(size.width - 2, y);
      canvas.drawLine(from, to, line..color = track);
      if (light != null) {
        _drawLight(canvas, light, from.dx, to.dx, line.strokeWidth, 0.55, y);
      }
    }

    // While it burns, the last wave is cut off under the flame.
    canvas
      ..save()
      ..clipRect(Rect.fromLTRB(-4, -20, end + 2, size.height + 4))
      ..drawPath(wave, line..color = colour);
    if (light != null) {
      _drawLight(canvas, light, 2, end, line.strokeWidth, 1, y, (x) {
        final waves = (x - 2) / halfWave;
        final along = waves - waves.floor();
        final bend = 2 * along * (1 - along) * rise;
        return waves.floor().isEven ? -bend : bend;
      });
    }
    canvas.restore();

    final glow = math.max(now.glow, 0.45 * near);
    if (glow > 0) {
      final centre = Offset(end + 4 * flame, y - 4);
      canvas.drawVertices(
        ui.Vertices(
          VertexMode.triangleFan,
          [
            centre,
            for (var i = 0; i <= 32; i++)
              centre + Offset.fromDirection(i * math.pi / 16, 22),
          ],
          colors: [
            colour.withValues(alpha: glow.clamp(0, 1)),
            for (var i = 0; i <= 32; i++) colour.withValues(alpha: 0),
          ],
        ),
        BlendMode.dst,
        Paint(),
      );
    }
    final grow = now.grow + 0.16 * near;
    canvas
      ..translate(end + 4 * flame, y + 3)
      ..skew(math.tan(-now.lean * math.pi / 180), 0)
      ..scale(flame * (1 + (grow - 1) / 2), flame * grow)
      ..drawPath(
        Path()
          ..moveTo(0, 5)
          ..relativeCubicTo(-5, 0, -7, -3.4, -7, -6.6)
          ..relativeCubicTo(0, -4.4, 4.6, -6.6, 5.6, -12.4)
          ..relativeCubicTo(5, 3, 8.4, 7.6, 8.4, 12.4)
          ..relativeCubicTo(0, 3.6, -2.6, 6.6, -7, 6.6)
          ..close(),
        Paint()..color = Tokens.flame,
      );
  }

  /// The part of the light at [light] that falls between [from] and [to]:
  /// white, fading out to both sides, along a line [thick] that is [rise]
  /// away from [y].
  ///
  /// Triangles with a colour at each corner, like the glow, because a phone
  /// that draws with OpenGL may have no room for a gradient's shader. The
  /// gradient is then left out, and so is all that's drawn after it
  /// (docs/gotchas.md).
  static void _drawLight(
    Canvas canvas,
    double light,
    double from,
    double to,
    double thick,
    double alpha,
    double y, [
    double Function(double x)? rise,
  ]) {
    const reach = 26.0, step = 2.0;
    final start = math.max(from, light - reach);
    final stop = math.min(to, light + reach);
    if (start >= stop) return;
    Offset at(double x) => Offset(x, y + (rise?.call(x) ?? 0));
    final corners = <Offset>[];
    final colours = <Color>[];
    final steps = ((stop - start) / step).ceil();
    for (var i = 0; i <= steps; i++) {
      final x = ui.lerpDouble(start, stop, i / steps)!;
      final way = at(x + 0.1) - at(x - 0.1);
      final side = Offset(-way.dy, way.dx) / way.distance * (thick / 2);
      final colour = Colors.white.withValues(
        alpha: alpha * (1 - (x - light).abs() / reach).clamp(0, 1),
      );
      corners
        ..add(at(x) + side)
        ..add(at(x) - side);
      colours
        ..add(colour)
        ..add(colour);
    }
    canvas.drawVertices(
      ui.Vertices(VertexMode.triangleStrip, corners, colors: colours),
      BlendMode.dst,
      Paint(),
    );
  }

  @override
  bool shouldRepaint(_WickPainter old) =>
      old.value != value ||
      old.colour != colour ||
      old.track != track ||
      old.small != small ||
      old.rightToLeft != rightToLeft ||
      old.motion != motion;
}
