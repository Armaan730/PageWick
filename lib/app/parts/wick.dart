import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';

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
  });

  /// 0 to 1.
  final double value;

  /// The part that's read, then the part that isn't.
  final Color colour;
  final Color track;

  /// For a dock, under the page number.
  final bool small;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size(double.infinity, small ? 18 : 26),
    painter: _WickPainter(
      value: value.clamp(0, 1),
      colour: colour,
      track: track,
      small: small,
      rightToLeft: Directionality.of(context) == TextDirection.rtl,
    ),
  );
}

class _WickPainter extends CustomPainter {
  const _WickPainter({
    required this.value,
    required this.colour,
    required this.track,
    required this.small,
    required this.rightToLeft,
  });

  final double value;
  final Color colour;
  final Color track;
  final bool small;
  final bool rightToLeft;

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
    final waves = math.max(1, (room * value / halfWave).floor());
    final wave = Path()..moveTo(2, y);
    for (var i = 0; i < waves; i++) {
      wave.relativeQuadraticBezierTo(
        halfWave / 2,
        i.isEven ? -rise : rise,
        halfWave,
        0,
      );
    }
    final end = 2 + waves * halfWave;
    final rest = end + 16 * flame;
    if (rest < size.width - 2) {
      canvas.drawLine(
        Offset(rest, y),
        Offset(size.width - 2, y),
        line..color = track,
      );
    }
    canvas
      ..drawPath(wave, line..color = colour)
      ..translate(end + 4 * flame, y + 3)
      ..scale(flame)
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
      old.rightToLeft != rightToLeft;
}
