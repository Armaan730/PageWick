import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

/// The scroll bar beside the pages in the Windows reader: a thin line that
/// gets wider under the mouse. Drag it to move through the PDF, or click
/// above or below it for a screenful. For the mouse only: the page box and
/// the keyboard do the same.
class WindowsScrollBar extends StatefulWidget {
  const WindowsScrollBar({
    super.key,
    required this.controller,
    required this.view,
    required this.onDragStart,
  });

  final ValueListenable<PdfViewerController?> controller;

  /// Says when the pages moved on screen.
  final Listenable view;

  /// Before a drag moves the pages, so that Back can return.
  final VoidCallback onDragStart;

  static const width = 14.0;

  @override
  State<WindowsScrollBar> createState() => _WindowsScrollBarState();
}

class _WindowsScrollBarState extends State<WindowsScrollBar> {
  bool _over = false;
  bool _dragging = false;

  /// Between the top of the thumb and where it's held.
  double _held = 0;

  PdfViewerController? get _viewer {
    final viewer = widget.controller.value;
    return viewer != null && viewer.isReady ? viewer : null;
  }

  /// Where the thumb is on a bar [height] high; null when everything is in
  /// sight.
  static ({double top, double length})? _thumb(
    PdfViewerController viewer,
    double height,
  ) {
    final visible = viewer.visibleRect;
    final all = viewer.documentSize.height;
    if (visible.height >= all - 1 || height <= 0) return null;
    final length = math.max(
      math.min(32.0, height),
      height * visible.height / all,
    );
    final way = (visible.top / (all - visible.height)).clamp(0.0, 1.0);
    return (top: (height - length) * way, length: length);
  }

  void _down(Offset at, double height) {
    final viewer = _viewer;
    final thumb = viewer == null ? null : _thumb(viewer, height);
    if (viewer == null || thumb == null) return;
    final from = at.dy - thumb.top;
    if (from >= 0 && from <= thumb.length) {
      _held = from;
      widget.onDragStart();
      setState(() => _dragging = true);
      return;
    }
    final visible = viewer.visibleRect;
    viewer.goToPosition(
      documentOffset: visible.topLeft.translate(
        0,
        visible.height * (from < 0 ? -0.9 : 0.9),
      ),
      duration: const Duration(milliseconds: 120),
    );
  }

  void _move(Offset at, double height) {
    final viewer = _viewer;
    final thumb = viewer == null ? null : _thumb(viewer, height);
    if (!_dragging || viewer == null || thumb == null) return;
    final free = height - thumb.length;
    if (free <= 0) return;
    final visible = viewer.visibleRect;
    final way = ((at.dy - _held) / free).clamp(0.0, 1.0);
    viewer.goToPosition(
      documentOffset: Offset(
        visible.left,
        way * (viewer.documentSize.height - visible.height),
      ),
    );
  }

  void _up() {
    if (_dragging) setState(() => _dragging = false);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final height = constraints.maxHeight;
        return MouseRegion(
          onEnter: (_) => setState(() => _over = true),
          onExit: (_) => setState(() => _over = false),
          child: Listener(
            behavior: HitTestBehavior.translucent,
            onPointerDown: (event) => _down(event.localPosition, height),
            onPointerMove: (event) => _move(event.localPosition, height),
            onPointerUp: (_) => _up(),
            onPointerCancel: (_) => _up(),
            // Its own gesture: a drag here doesn't drag the pages too.
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              onVerticalDragStart: (_) {},
              onHorizontalDragStart: (_) {},
              onTap: () {},
              child: CustomPaint(
                size: Size.infinite,
                painter: _BarPainter(
                  thumb: (height) => switch (_viewer) {
                    null => null,
                    final viewer => _thumb(viewer, height),
                  },
                  wide: _over || _dragging,
                  colour: scheme.onSurfaceVariant,
                  view: widget.view,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _BarPainter extends CustomPainter {
  _BarPainter({
    required this.thumb,
    required this.wide,
    required this.colour,
    required Listenable view,
  }) : super(repaint: view);

  final ({double top, double length})? Function(double height) thumb;
  final bool wide;
  final Color colour;

  @override
  void paint(Canvas canvas, Size size) {
    final at = thumb(size.height);
    if (at == null) return;
    final width = wide ? 8.0 : 3.0;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(size.width - width - 3, at.top, width, at.length),
        Radius.circular(width / 2),
      ),
      Paint()..color = colour.withValues(alpha: 0.8),
    );
  }

  @override
  bool shouldRepaint(_BarPainter old) =>
      wide != old.wide || colour != old.colour;
}
