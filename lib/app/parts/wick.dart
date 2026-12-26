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
    final shine = light == null
        ? null
        : (Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = line.strokeWidth
            ..strokeCap = StrokeCap.round
            ..shader = ui.Gradient.linear(
              Offset(light - 26, 0),
              Offset(light + 26, 0),
              const [Color(0x00FFFFFF), Color(0xFFFFFFFF), Color(0x00FFFFFF)],
              const [0, 0.5, 1],
            ));

    final rest = end + 16 * flame;
    if (rest < size.width - 2) {
      final from = Offset(rest, y), to = Offset(size.width - 2, y);
      canvas.drawLine(from, to, line..color = track);
      if (shine != null) {
        canvas.drawLine(from, to, shine..color = const Color(0x8CFFFFFF));
      }
    }

    // While it burns, the last wave is cut off under the flame.
    canvas
      ..save()
      ..clipRect(Rect.fromLTRB(-4, -20, end + 2, size.height + 4))
      ..drawPath(wave, line..color = colour);
    if (shine != null) {
      canvas.drawPath(wave, shine..color = const Color(0xFFFFFFFF));
    }
    canvas.restore();

    final glow = math.max(now.glow, 0.45 * near);
    if (glow > 0) {
      final centre = Offset(end + 4 * flame, y - 4);
      canvas.drawCircle(
        centre,
        22,
        Paint()
          ..shader = ui.Gradient.radial(centre, 22, [
            colour.withValues(alpha: glow.clamp(0, 1)),
            colour.withValues(alpha: 0),
          ]),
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

  @override
  bool shouldRepaint(_WickPainter old) =>
      old.value != value ||
      old.colour != colour ||
      old.track != track ||
      old.small != small ||
      old.rightToLeft != rightToLeft ||
      old.motion != motion;
}
