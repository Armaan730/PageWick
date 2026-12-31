import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';
import '../../core/platform/on_windows.dart';
import 'signature.dart';

/// White paper with a line to sign on. The strokes are measured from the
/// middle of that line, so they keep their place when the phone is turned
/// and the pad changes shape.
class SignaturePad extends StatefulWidget {
  const SignaturePad({
    super.key,
    required this.strokes,
    required this.color,
    required this.penWidth,
    required this.label,
    required this.hint,
    required this.onStroke,
  });

  final List<List<Offset>> strokes;
  final Color color;
  final double penWidth;

  /// What TalkBack calls it.
  final String label;

  /// Shown on the pad while it's empty.
  final String hint;

  /// A finished stroke.
  final ValueChanged<List<Offset>> onStroke;

  /// Where the line is, as a share of the pad's height.
  static const line = 0.76;

  /// How far a finger moves (logical pixels) before the stroke gets a new
  /// point; closer points only add wobble.
  static const step = 1.5;

  @override
  State<SignaturePad> createState() => _SignaturePadState();
}

class _SignaturePadState extends State<SignaturePad> {
  /// The stroke being drawn, and the finger drawing it.
  List<Offset>? _live;
  int? _finger;

  Size _size = Size.zero;

  /// Below 1 when the pad became too small for what was drawn on it.
  double _scale = 1;

  /// The middle of the line.
  Offset get _origin =>
      Offset(_size.width / 2, _size.height * SignaturePad.line);

  /// Only when the pad changes shape, so nothing moves while drawing.
  void _fit(Size size) {
    if (size == _size) return;
    _size = size;
    _scale = 1;
    for (final point in widget.strokes.expand((stroke) => stroke)) {
      final across = (size.width / 2 - 6) / point.dx.abs();
      final room = point.dy < 0
          ? size.height * SignaturePad.line
          : size.height * (1 - SignaturePad.line);
      final down = (room - 6) / point.dy.abs();
      if (across < _scale) _scale = across;
      if (down < _scale) _scale = down;
    }
  }

  Offset _onPaper(Offset local) =>
      (Offset(local.dx.clamp(0, _size.width), local.dy.clamp(0, _size.height)) -
          _origin) /
      _scale;

  void _down(PointerDownEvent event) {
    if (_finger != null) return;
    setState(() {
      _finger = event.pointer;
      _live = [_onPaper(event.localPosition)];
    });
  }

  void _move(PointerMoveEvent event) {
    final live = _live;
    if (event.pointer != _finger || live == null) return;
    final point = _onPaper(event.localPosition);
    if ((point - live.last).distance * _scale < SignaturePad.step) return;
    setState(() => _live = [...live, point]);
  }

  void _up(PointerEvent event, {required bool keep}) {
    final live = _live;
    if (event.pointer != _finger || live == null) return;
    setState(() {
      _finger = null;
      _live = null;
    });
    if (keep) widget.onStroke(live);
  }

  @override
  Widget build(BuildContext context) {
    final decor = PageWickDecor.of(context);
    final radius = BorderRadius.circular(onWindows ? 8 : 28);
    return Semantics(
      container: true,
      image: true,
      label: widget.label,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(color: Colors.white, borderRadius: radius),
        foregroundDecoration: BoxDecoration(
          border: Border.all(color: decor.thumbnailBorder),
          borderRadius: radius,
        ),
        child: LayoutBuilder(
          builder: (context, box) {
            _fit(box.biggest);
            final live = _live;
            return RawGestureDetector(
              // Takes every touch on the pad at once, so a stroke never
              // scrolls the screen around it.
              gestures: {
                EagerGestureRecognizer:
                    GestureRecognizerFactoryWithHandlers<
                      EagerGestureRecognizer
                    >(EagerGestureRecognizer.new, (_) {}),
              },
              child: Listener(
                behavior: HitTestBehavior.opaque,
                onPointerDown: _down,
                onPointerMove: _move,
                onPointerUp: (event) => _up(event, keep: true),
                // Android took the touch (its Back gesture, for example).
                onPointerCancel: (event) => _up(event, keep: false),
                child: CustomPaint(
                  painter: _PadPainter(
                    strokes: [...widget.strokes, ?live],
                    color: widget.color,
                    width: widget.penWidth,
                    origin: _origin,
                    scale: _scale,
                  ),
                  child: SizedBox.expand(
                    child: widget.strokes.isEmpty && live == null
                        ? Align(
                            alignment: const Alignment(0, -0.15),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: Tokens.space4,
                              ),
                              child: Text(
                                widget.hint,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 16,
                                  color: Color(0xFF5D5D57),
                                ),
                              ),
                            ),
                          )
                        : null,
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _PadPainter extends CustomPainter {
  const _PadPainter({
    required this.strokes,
    required this.color,
    required this.width,
    required this.origin,
    required this.scale,
  });

  final List<List<Offset>> strokes;
  final Color color;
  final double width;
  final Offset origin;
  final double scale;

  @override
  void paint(Canvas canvas, Size size) {
    const edge = Tokens.space6;
    canvas.drawLine(
      Offset(edge, origin.dy),
      Offset(size.width - edge, origin.dy),
      Paint()..color = const Color(0xFF8F8F88),
    );
    // The cross that says "sign here" on paper forms.
    final cross = Paint()
      ..color = const Color(0xFF6B6B65)
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    final box = Offset(edge + 2, origin.dy - 20) & const Size.square(12);
    canvas
      ..drawLine(box.topLeft, box.bottomRight, cross)
      ..drawLine(box.bottomLeft, box.topRight, cross)
      ..save()
      ..translate(origin.dx, origin.dy)
      ..scale(scale);
    paintPenStrokes(canvas, strokes, color: color, width: width);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PadPainter old) => true;
}
