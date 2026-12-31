import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show clampDouble;
import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:material_ui/material_ui.dart';

import '../../app/parts/floating_dock.dart';
import '../../app/parts/large_app_bar.dart';
import '../../app/theme/tokens.dart';
import '../../core/platform/on_windows.dart';
import '../../l10n/app_localizations.dart';
import '../tools/windows_tool.dart';
import 'page_setup.dart';

part 'crop_windows.dart';

/// Opens [CropScreen] for [page]. Returns the crop chosen (see
/// [PhotoPage.crop]), or null if the user went back without choosing one.
/// It's photo [number] of [total].
Future<Rect?> cropPhoto(
  BuildContext context,
  PhotoPage page, {
  required int number,
  required int total,
}) => Navigator.of(context).push<Rect>(
  MaterialPageRoute(
    builder: (_) => CropScreen(page: page, number: number, total: total),
  ),
);

/// Shows a photo as it will stand on its page (turned as the user chose)
/// with a frame to drag: its corners and edges resize it, and dragging
/// inside it moves it. With TalkBack, each edge is a control to adjust.
class CropScreen extends StatefulWidget {
  const CropScreen({
    super.key,
    required this.page,
    this.number = 1,
    this.total = 1,
  });

  final PhotoPage page;
  final int number;
  final int total;

  /// The longest side the photo is decoded at: sharp on a tablet, without
  /// holding a 50-megapixel photo in memory.
  static const decodeSide = 1600;

  /// How far one TalkBack adjustment moves an edge, as a part of the photo.
  static const step = 0.02;

  /// The smallest the frame can get, in logical pixels on screen.
  static const minSide = 48.0;

  /// Room round the photo, so the handles on its edges can be grabbed, clear
  /// of Android's back gesture at the sides of the screen.
  static const margin = 32.0;

  @override
  State<CropScreen> createState() => _CropScreenState();
}

/// The part of the frame a drag started on.
enum _Grip {
  topLeft,
  top,
  topRight,
  right,
  bottomRight,
  bottom,
  bottomLeft,
  left,
  inside;

  bool get movesLeft => this == topLeft || this == left || this == bottomLeft;
  bool get movesRight =>
      this == topRight || this == right || this == bottomRight;
  bool get movesTop => this == topLeft || this == top || this == topRight;
  bool get movesBottom =>
      this == bottomLeft || this == bottom || this == bottomRight;
}

/// One edge of the frame, for TalkBack.
enum _Edge { top, right, bottom, left }

class _CropScreenState extends State<CropScreen> {
  int get _turns => widget.page.quarterTurns;

  /// The frame in fractions of the photo as shown, that is turned. Turned
  /// back when it's handed over.
  late Rect _crop = turnPart(widget.page.crop, _turns);

  ImageStream? _stream;
  late final _listener = ImageStreamListener(
    (info, _) => setState(() {
      _image?.dispose();
      _image = info;
    }),
    onError: (_, _) => setState(() => _failed = true),
  );
  ImageInfo? _image;
  bool _failed = false;

  /// Where the photo is on screen, as last laid out.
  Rect _photo = Rect.zero;

  _Grip? _grip;
  Rect _dragStartCrop = Rect.zero;
  Offset _dragStart = Offset.zero;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_stream != null) return;
    _stream = ResizeImage(
      FileImage(File(widget.page.path)),
      width: CropScreen.decodeSide,
      height: CropScreen.decodeSide,
      policy: ResizeImagePolicy.fit,
    ).resolve(createLocalImageConfiguration(context))..addListener(_listener);
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    _image?.dispose();
    super.dispose();
  }

  Rect _onScreen(Rect part) => partOf(_photo.size, part).shift(_photo.topLeft);

  /// The smallest frame, as parts of the photo.
  Size get _minPart => Size(
    math.min(1, CropScreen.minSide / math.max(1, _photo.width)),
    math.min(1, CropScreen.minSide / math.max(1, _photo.height)),
  );

  /// Which part of the frame [frame] is under [point], if any. Edges and
  /// corners reach a little past the frame's lines, so a finger finds them.
  static _Grip? _gripAt(Offset point, Rect frame) {
    final reach = math.min(24.0, frame.shortestSide / 4);
    if (!frame.inflate(reach).contains(point)) return null;
    final toLeft = (point.dx - frame.left).abs();
    final toRight = (point.dx - frame.right).abs();
    final toTop = (point.dy - frame.top).abs();
    final toBottom = (point.dy - frame.bottom).abs();
    // On a narrow frame both sides may be in reach: the nearer one wins.
    final left = toLeft <= reach && toLeft <= toRight;
    final right = toRight <= reach && !left;
    final top = toTop <= reach && toTop <= toBottom;
    final bottom = toBottom <= reach && !top;
    return switch ((left, right, top, bottom)) {
      (true, _, true, _) => _Grip.topLeft,
      (_, true, true, _) => _Grip.topRight,
      (true, _, _, true) => _Grip.bottomLeft,
      (_, true, _, true) => _Grip.bottomRight,
      (true, _, _, _) => _Grip.left,
      (_, true, _, _) => _Grip.right,
      (_, _, true, _) => _Grip.top,
      (_, _, _, true) => _Grip.bottom,
      _ => frame.contains(point) ? _Grip.inside : null,
    };
  }

  void _startDrag(DragStartDetails details) {
    _grip = _gripAt(details.localPosition, _onScreen(_crop));
    _dragStartCrop = _crop;
    _dragStart = details.localPosition;
    if (_grip != null) setState(() {});
  }

  void _drag(DragUpdateDetails details) {
    final grip = _grip;
    if (grip == null || _photo.isEmpty) return;
    final moved = details.localPosition - _dragStart;
    final dx = moved.dx / _photo.width;
    final dy = moved.dy / _photo.height;
    final from = _dragStartCrop;
    if (grip == _Grip.inside) {
      setState(
        () => _crop = from.shift(
          Offset(
            _clamp(dx, -from.left, 1 - from.right),
            _clamp(dy, -from.top, 1 - from.bottom),
          ),
        ),
      );
      return;
    }
    final min = _minPart;
    setState(
      () => _crop = Rect.fromLTRB(
        grip.movesLeft
            ? _clamp(from.left + dx, 0, from.right - min.width)
            : from.left,
        grip.movesTop
            ? _clamp(from.top + dy, 0, from.bottom - min.height)
            : from.top,
        grip.movesRight
            ? _clamp(from.right + dx, from.left + min.width, 1)
            : from.right,
        grip.movesBottom
            ? _clamp(from.bottom + dy, from.top + min.height, 1)
            : from.bottom,
      ),
    );
  }

  void _endDrag() {
    if (_grip == null) return;
    setState(() => _grip = null);
  }

  /// [value] kept between [low] and [high]; [low] wins if they cross.
  static double _clamp(double value, double low, double high) =>
      high < low ? low : clampDouble(value, low, high);

  /// How much of the photo [edge] of [crop] cuts off, 0–1.
  static double _cut(_Edge edge, Rect crop) => switch (edge) {
    _Edge.top => crop.top,
    _Edge.right => 1 - crop.right,
    _Edge.bottom => 1 - crop.bottom,
    _Edge.left => crop.left,
  };

  /// [_crop] with [edge] moved in (positive [by]) or out, as parts of the
  /// photo, as far as it can go.
  Rect _cutBy(_Edge edge, double by) {
    final c = _crop;
    final min = _minPart;
    return switch (edge) {
      _Edge.top => Rect.fromLTRB(
        c.left,
        _clamp(c.top + by, 0, c.bottom - min.height),
        c.right,
        c.bottom,
      ),
      _Edge.bottom => Rect.fromLTRB(
        c.left,
        c.top,
        c.right,
        _clamp(c.bottom - by, c.top + min.height, 1),
      ),
      _Edge.left => Rect.fromLTRB(
        _clamp(c.left + by, 0, c.right - min.width),
        c.top,
        c.right,
        c.bottom,
      ),
      _Edge.right => Rect.fromLTRB(
        c.left,
        c.top,
        _clamp(c.right - by, c.left + min.width, 1),
        c.bottom,
      ),
    };
  }

  void _set(Rect crop) => setState(() => _crop = crop);

  void _done() => Navigator.of(context).pop(turnPart(_crop, 4 - _turns));

  @override
  Widget build(BuildContext context) {
    if (onWindows) return _buildWindows(context);
    final l10n = AppLocalizations.of(context);
    final reset = _crop == PhotoPage.fullCrop
        ? null
        : () => _set(PhotoPage.fullCrop);
    return Scaffold(
      appBar: titleAppBar(context, l10n.cropTitle),
      body: _photoArea(l10n),
      bottomNavigationBar: FloatingDock(
        label: l10n.cropTitle,
        tools: [
          DockTool(
            icon: const Icon(Icons.crop_free),
            label: l10n.cropReset,
            roomy: true,
            onPressed: reset,
          ),
        ],
        button: MainButton(
          icon: Icons.check,
          label: l10n.selectionDone,
          name: MainButtonName.under,
          round: true,
          onPressed: _image == null ? null : _done,
        ),
      ),
    );
  }

  /// The photo with the frame on it.
  Widget _photoArea(AppLocalizations l10n) {
    final image = _image?.image;
    return _failed
        ? Center(
            child: Padding(
              padding: const EdgeInsets.all(Tokens.space6),
              child: Text(l10n.cropUnreadable, textAlign: TextAlign.center),
            ),
          )
        : image == null
        ? const SizedBox.expand()
        : LayoutBuilder(
            builder: (context, box) {
              final upright = Size(
                image.width.toDouble(),
                image.height.toDouble(),
              );
              final shown = _turns.isOdd ? upright.flipped : upright;
              final room = (Offset.zero & box.biggest).deflate(
                math.min(CropScreen.margin, box.biggest.shortestSide / 4),
              );
              final fitted = applyBoxFit(
                BoxFit.contain,
                shown,
                room.size,
              ).destination;
              _photo = Alignment.center.inscribe(fitted, room);
              final frame = _onScreen(_crop);
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                // From where the finger landed, not where it had moved
                // far enough to count as a drag: that picks the handle,
                // and the frame keeps up with the finger.
                dragStartBehavior: DragStartBehavior.down,
                onPanStart: _startDrag,
                onPanUpdate: _drag,
                onPanEnd: (_) => _endDrag(),
                onPanCancel: _endDrag,
                child: Stack(
                  children: [
                    Positioned.fromRect(
                      rect: _photo,
                      child: RotatedBox(
                        quarterTurns: _turns,
                        child: RawImage(image: image, fit: BoxFit.fill),
                      ),
                    ),
                    Positioned.fill(
                      child: CustomPaint(
                        painter: _FramePainter(
                          photo: _photo,
                          frame: frame,
                          dragging: _grip != null || onWindows,
                          handles: _handleColour(context),
                        ),
                      ),
                    ),
                    // On Windows there are boxes for them at the side.
                    if (!onWindows)
                      for (final edge in _Edge.values)
                        _edgeControl(l10n, edge, frame),
                  ],
                ),
              );
            },
          );
  }

  /// A colour that stands out on white paper: the dark themes' primary is
  /// light, so their inverse.
  static Color _handleColour(BuildContext context) {
    final colours = Theme.of(context).colorScheme;
    return colours.brightness == Brightness.dark
        ? colours.inversePrimary
        : colours.primary;
  }

  static String _edgeName(AppLocalizations l10n, _Edge edge) => switch (edge) {
    _Edge.top => l10n.cropTopEdge,
    _Edge.right => l10n.cropRightEdge,
    _Edge.bottom => l10n.cropBottomEdge,
    _Edge.left => l10n.cropLeftEdge,
  };

  /// A TalkBack control on the middle of [edge]: "Top edge, 10% cut off";
  /// swiping up or down moves it in or out. Fingers drag it as before: it
  /// takes no touches itself.
  Widget _edgeControl(AppLocalizations l10n, _Edge edge, Rect frame) {
    final centre = switch (edge) {
      _Edge.top => frame.topCenter,
      _Edge.right => frame.centerRight,
      _Edge.bottom => frame.bottomCenter,
      _Edge.left => frame.centerLeft,
    };
    String percent(Rect crop) =>
        l10n.cropEdgeValue((_cut(edge, crop) * 100).round());

    final label = _edgeName(l10n, edge);
    final more = _cutBy(edge, CropScreen.step);
    final less = _cutBy(edge, -CropScreen.step);
    return Positioned.fromRect(
      rect: Rect.fromCenter(center: centre, width: 48, height: 48),
      child: Semantics(
        label: label,
        value: percent(_crop),
        increasedValue: percent(more),
        decreasedValue: percent(less),
        onIncrease: more == _crop ? null : () => setState(() => _crop = more),
        onDecrease: less == _crop ? null : () => setState(() => _crop = less),
        child: const SizedBox.expand(),
      ),
    );
  }
}

/// Shades the photo outside [frame] and draws the frame with its handles,
/// and while [dragging], lines at thirds to line things up by.
class _FramePainter extends CustomPainter {
  const _FramePainter({
    required this.photo,
    required this.frame,
    required this.dragging,
    required this.handles,
  });

  final Rect photo;
  final Rect frame;
  final bool dragging;

  /// The handles' colour, with a white rim: it shows on white paper, which
  /// is what most photos here are of, and the rim on dark photos.
  final Color handles;

  /// Long enough to see and aim for, short enough to stay out of the way.
  static const handle = 20.0;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(photo)
        ..addRect(frame),
      Paint()..color = Colors.black.withValues(alpha: 0.55),
    );
    if (dragging) {
      final thirds = Paint()
        ..color = Colors.white.withValues(alpha: 0.6)
        ..strokeWidth = 1;
      for (final i in [1, 2]) {
        final x = frame.left + frame.width * i / 3;
        final y = frame.top + frame.height * i / 3;
        canvas
          ..drawLine(Offset(x, frame.top), Offset(x, frame.bottom), thirds)
          ..drawLine(Offset(frame.left, y), Offset(frame.right, y), thirds);
      }
    }
    // The frame: white over a dark line, so it shows on any photo.
    for (final (colour, width) in [
      (Colors.black.withValues(alpha: 0.35), 3.5),
      (Colors.white, 1.5),
    ]) {
      canvas.drawRect(
        frame,
        Paint()
          ..color = colour
          ..style = PaintingStyle.stroke
          ..strokeWidth = width,
      );
    }
    if (onWindows) return _paintWindowsHandles(canvas);
    final h = math.min(handle, frame.shortestSide / 3);
    final grips = Path();
    for (final (corner, sx, sy) in [
      (frame.topLeft, 1.0, 1.0),
      (frame.topRight, -1.0, 1.0),
      (frame.bottomLeft, 1.0, -1.0),
      (frame.bottomRight, -1.0, -1.0),
    ]) {
      grips
        ..moveTo(corner.dx + h * sx, corner.dy)
        ..lineTo(corner.dx, corner.dy)
        ..lineTo(corner.dx, corner.dy + h * sy);
    }
    for (final (middle, horizontal) in [
      (frame.topCenter, true),
      (frame.bottomCenter, true),
      (frame.centerLeft, false),
      (frame.centerRight, false),
    ]) {
      final half = horizontal ? Offset(h / 2, 0) : Offset(0, h / 2);
      grips
        ..moveTo(middle.dx - half.dx, middle.dy - half.dy)
        ..lineTo(middle.dx + half.dx, middle.dy + half.dy);
    }
    // The handles: the colour over a white rim.
    for (final (colour, width) in [(Colors.white, 7.0), (handles, 4.0)]) {
      canvas.drawPath(
        grips,
        Paint()
          ..color = colour
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.square
          ..strokeJoin = StrokeJoin.miter
          ..strokeWidth = width,
      );
    }
  }

  /// A ring on each corner, and a short bar on each edge.
  void _paintWindowsHandles(Canvas canvas) {
    final fill = Paint()..color = Colors.white;
    final line = Paint()
      ..color = handles
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    for (final (centre, size) in [
      (frame.topCenter, const Size(26, 8)),
      (frame.bottomCenter, const Size(26, 8)),
      (frame.centerLeft, const Size(8, 26)),
      (frame.centerRight, const Size(8, 26)),
      (frame.topLeft, const Size.square(16)),
      (frame.topRight, const Size.square(16)),
      (frame.bottomLeft, const Size.square(16)),
      (frame.bottomRight, const Size.square(16)),
    ]) {
      final shape = RRect.fromRectAndRadius(
        Rect.fromCenter(center: centre, width: size.width, height: size.height),
        Radius.circular(size.shortestSide / 2),
      );
      canvas
        ..drawRRect(shape, fill)
        ..drawRRect(shape, line);
    }
  }

  @override
  bool shouldRepaint(_FramePainter old) =>
      old.photo != photo ||
      old.frame != frame ||
      old.dragging != dragging ||
      old.handles != handles;
}
