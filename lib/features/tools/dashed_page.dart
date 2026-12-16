import 'package:material_ui/material_ui.dart';

/// A page that isn't there yet, drawn with a dashed edge: where the tools'
/// Add buttons go.
class DashedPage extends StatelessWidget {
  const DashedPage({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => CustomPaint(
    foregroundPainter: _Dashes(Theme.of(context).colorScheme.outline),
    child: child,
  );
}

class _Dashes extends CustomPainter {
  const _Dashes(this.colour);

  final Color colour;

  static const _dash = 4.0;
  static const _space = 3.0;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = colour
      ..strokeWidth = 1;
    final box = (Offset.zero & size).deflate(0.5);
    for (final (from, to) in [
      (box.topLeft, box.topRight),
      (box.topRight, box.bottomRight),
      (box.bottomLeft, box.bottomRight),
      (box.topLeft, box.bottomLeft),
    ]) {
      final length = (to - from).distance;
      if (length <= 0) continue;
      final step = (to - from) / length;
      for (var at = 0.0; at < length; at += _dash + _space) {
        canvas.drawLine(
          from + step * at,
          from + step * (at + _dash).clamp(0, length),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_Dashes old) => old.colour != colour;
}
