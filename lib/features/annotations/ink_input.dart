import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import 'ink.dart';
import 'pen.dart';

/// Lies over the viewer while drawing and takes every touch: one finger
/// draws (or erases), two fingers scroll and zoom the viewer.
///
/// pdfrx can turn off one-finger scrolling, but its two-finger gesture then
/// only zooms; so the viewer gets no touches at all here and is moved
/// through its controller instead.
class InkInputLayer extends StatefulWidget {
  const InkInputLayer({
    super.key,
    required this.controller,
    required this.pen,
    required this.onDrawing,
    required this.onDrawn,
    required this.onErase,
    required this.onEraseEnd,
    required this.onTouch,
  });

  /// The viewer's controller (replaced when the viewer is).
  final ValueListenable<PdfViewerController?> controller;
  final Pen pen;

  /// The stroke being drawn on [page] so far; null when it's dropped (a
  /// second finger came down, so it was the start of a pinch).
  final void Function(int page, InkStroke? stroke) onDrawing;

  /// A finished stroke on [page].
  final void Function(int page, InkStroke stroke) onDrawn;

  /// The eraser touched [point] on [page]; anything within [radius] (both
  /// in PDF points) goes when the sweep ends, if it's kept.
  final void Function(int page, PdfPoint point, double radius) onErase;

  /// An eraser sweep ended: kept when the finger lifted, not when a second
  /// finger came down (it was the start of a pinch) or the touch was
  /// cancelled. Like a pen stroke, nothing is final until then.
  final void Function({required bool keep}) onEraseEnd;

  /// Any finger came down.
  final VoidCallback onTouch;

  /// How far a finger moves (logical pixels) before the stroke gets a new
  /// point; closer points only add wobble.
  static const step = 1.5;

  /// The eraser's reach around the finger, in logical pixels.
  static const eraserRadius = 14.0;

  @override
  State<InkInputLayer> createState() => _InkInputLayerState();
}

class _InkInputLayerState extends State<InkInputLayer> {
  /// Where each finger on the screen is.
  final _fingers = <int, Offset>{};

  _Stroke? _stroke;
  _Pinch? _pinch;

  /// After a pinch, nothing is drawn until every finger has lifted.
  bool _waitForLift = false;

  PdfViewerController? get _viewer {
    final viewer = widget.controller.value;
    return viewer != null && viewer.isReady ? viewer : null;
  }

  void _down(PointerDownEvent event) {
    _fingers[event.pointer] = event.localPosition;
    widget.onTouch();
    if (_fingers.length == 1 && !_waitForLift) {
      _startStroke(event.localPosition);
    } else if (_fingers.length >= 2 && _pinch == null) {
      _dropStroke();
      _startPinch();
    }
  }

  void _move(PointerMoveEvent event) {
    if (!_fingers.containsKey(event.pointer)) return;
    _fingers[event.pointer] = event.localPosition;
    if (_pinch != null) {
      _updatePinch();
    } else if (_stroke != null) {
      _extendStroke(event.localPosition);
    }
  }

  void _up(PointerEvent event, {required bool cancelled}) {
    if (_fingers.remove(event.pointer) == null) return;
    final stroke = _stroke;
    if (stroke != null && _fingers.isEmpty) {
      _stroke = null;
      if (stroke.tool == PenTool.eraser) {
        widget.onEraseEnd(keep: !cancelled);
      } else if (cancelled) {
        widget.onDrawing(stroke.pageNumber, null);
      } else if (stroke.ink != null) {
        widget.onDrawn(stroke.pageNumber, stroke.ink!);
      }
    }
    final pinch = _pinch;
    if (pinch != null && !_fingers.keys.toSet().containsAll(pinch.fingers)) {
      _pinch = null;
      _waitForLift = _fingers.isNotEmpty;
    }
    if (_fingers.isEmpty) _waitForLift = false;
  }

  // ---- drawing and erasing --------------------------------------------------

  void _startStroke(Offset local) {
    final viewer = _viewer;
    if (viewer == null) return;
    final at = _onPage(viewer, local);
    if (at == null) return; // between pages
    final (page, pageRect, point) = at;
    final stroke = _Stroke(widget.pen.tool, page, pageRect, local);
    _stroke = stroke;
    _apply(viewer, stroke, point);
  }

  void _extendStroke(Offset local) {
    final stroke = _stroke!;
    if ((local - stroke.last).distance < InkInputLayer.step) return;
    final viewer = _viewer;
    if (viewer == null) return;
    stroke.last = local;
    if (stroke.tool == PenTool.eraser) {
      // The eraser isn't held to the page it started on.
      final at = _onPage(viewer, local);
      if (at == null) return;
      final (page, pageRect, point) = at;
      stroke
        ..page = page
        ..pageRect = pageRect;
      _apply(viewer, stroke, point);
    } else {
      // The pen is: a line running off the page stops at its edge.
      final doc = viewer.localToDocument(local);
      final inside = Offset(
        doc.dx.clamp(stroke.pageRect.left, stroke.pageRect.right),
        doc.dy.clamp(stroke.pageRect.top, stroke.pageRect.bottom),
      );
      _apply(viewer, stroke, _toPdf(stroke.page, stroke.pageRect, inside));
    }
  }

  void _apply(PdfViewerController viewer, _Stroke stroke, PdfPoint point) {
    final pen = widget.pen;
    if (stroke.tool == PenTool.eraser) {
      // The reach is the same on screen at any zoom.
      final pdfPerPixel =
          stroke.page.width / stroke.pageRect.width / viewer.currentZoom;
      widget.onErase(
        stroke.pageNumber,
        point,
        InkInputLayer.eraserRadius * pdfPerPixel,
      );
      return;
    }
    stroke.ink =
        stroke.ink?.withPoint(point) ??
        InkStroke(
          color: pen.colour.color,
          width: pen.width.points,
          points: [point],
        );
    widget.onDrawing(stroke.pageNumber, stroke.ink);
  }

  void _dropStroke() {
    final stroke = _stroke;
    if (stroke == null) return;
    _stroke = null;
    if (stroke.tool == PenTool.eraser) {
      widget.onEraseEnd(keep: false);
    } else if (stroke.ink != null) {
      widget.onDrawing(stroke.pageNumber, null);
    }
  }

  /// The page under [local], its place in the document, and the PDF point.
  (PdfPage, Rect, PdfPoint)? _onPage(PdfViewerController viewer, Offset local) {
    final doc = viewer.localToDocument(local);
    final hit = viewer.getPdfPageHitTestResult(
      doc,
      useDocumentLayoutCoordinates: true,
    );
    if (hit == null) return null;
    final pageRect = viewer.layout.pageLayouts[hit.page.pageNumber - 1];
    return (hit.page, pageRect, hit.offset);
  }

  PdfPoint _toPdf(PdfPage page, Rect pageRect, Offset doc) =>
      (doc - pageRect.topLeft).toPdfPoint(
        page: page,
        scaledPageSize: pageRect.size,
      );

  // ---- two fingers: scroll and zoom ---------------------------------------

  void _startPinch() {
    final viewer = _viewer;
    if (viewer == null) return;
    final [a, b] = _fingers.keys.take(2).toList();
    final pa = _fingers[a]!, pb = _fingers[b]!;
    _pinch = _Pinch(
      fingers: {a, b},
      start: viewer.value.clone(),
      focus: (pa + pb) / 2,
      span: (pa - pb).distance,
    );
  }

  void _updatePinch() {
    final viewer = _viewer;
    final pinch = _pinch!;
    if (viewer == null) return;
    final [a, b] = pinch.fingers.toList();
    final pa = _fingers[a]!, pb = _fingers[b]!;
    final focus = (pa + pb) / 2;
    final span = (pa - pb).distance;
    final startZoom = pinch.start.getMaxScaleOnAxis();
    var zoom = pinch.span < 1 ? startZoom : startZoom * span / pinch.span;
    zoom = zoom.clamp(viewer.minScale, viewer.maxScale);
    final k = zoom / startZoom;
    // The point that was under the fingers' middle stays under it, at the
    // new zoom.
    final matrix = Matrix4.translationValues(focus.dx, focus.dy, 0)
      ..multiply(Matrix4.diagonal3Values(k, k, 1))
      ..multiply(Matrix4.translationValues(-pinch.focus.dx, -pinch.focus.dy, 0))
      ..multiply(pinch.start);
    viewer.goTo(matrix, duration: Duration.zero);
  }

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.opaque,
    onPointerDown: _down,
    onPointerMove: _move,
    onPointerUp: (event) => _up(event, cancelled: false),
    onPointerCancel: (event) => _up(event, cancelled: true),
    // A mouse's wheel still scrolls the pages.
    onPointerSignal: (event) => GestureBinding.instance.pointerSignalResolver
        .register(event, (event) => _viewer?.handlePointerSignalEvent(event)),
  );
}

class _Stroke {
  _Stroke(this.tool, this.page, this.pageRect, this.last);

  /// Pen or eraser, as when the finger came down.
  final PenTool tool;
  PdfPage page;
  Rect pageRect;

  /// Where the finger was when the last point was added.
  Offset last;
  InkStroke? ink;

  int get pageNumber => page.pageNumber;
}

class _Pinch {
  _Pinch({
    required this.fingers,
    required this.start,
    required this.focus,
    required this.span,
  });

  final Set<int> fingers;
  final Matrix4 start;
  final Offset focus;
  final double span;
}
