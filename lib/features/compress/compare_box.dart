import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_theme.dart';
import '../../app/windows_icons.dart';
import '../../core/pdf/pdf_service.dart';
import '../../core/platform/on_windows.dart';
import '../../l10n/app_localizations.dart';

/// A piece of a page as it is now on the left and at [level] on the right,
/// with a line between them to drag.
class CompareBox extends StatefulWidget {
  const CompareBox({super.key, required this.sample, required this.level});

  final ShrinkSample sample;
  final ShrinkLevel level;

  @override
  State<CompareBox> createState() => _CompareBoxState();
}

class _CompareBoxState extends State<CompareBox> {
  ui.Image? _before;
  ui.Image? _after;

  /// Where the line is, out of 1.
  double _at = 0.5;

  @override
  void initState() {
    super.initState();
    _show(widget.sample.before, (image) {
      _before?.dispose();
      _before = image;
    });
    _showAfter();
  }

  @override
  void didUpdateWidget(CompareBox old) {
    super.didUpdateWidget(old);
    if (old.level != widget.level) _showAfter();
  }

  @override
  void dispose() {
    _before?.dispose();
    _after?.dispose();
    super.dispose();
  }

  void _showAfter() {
    final level = widget.level;
    _show(widget.sample.after[level]!, (image) {
      _after?.dispose();
      _after = image;
    }, stillWanted: () => widget.level == level);
  }

  Future<void> _show(
    Uint8List jpeg,
    void Function(ui.Image image) keep, {
    bool Function()? stillWanted,
  }) async {
    final image = await decodeImageFromList(jpeg);
    if (!mounted || !(stillWanted?.call() ?? true)) return image.dispose();
    setState(() => keep(image));
  }

  void _moveTo(double at) => setState(() => _at = at.clamp(0.0, 1.0));

  @override
  Widget build(BuildContext context) {
    final decor = PageWickDecor.of(context);
    final scheme = Theme.of(context).colorScheme;
    final handle = onWindows ? 32.0 : 44.0;
    String percent(double at) => '${(at.clamp(0, 1) * 100).round()}%';
    return Semantics(
      container: true,
      slider: true,
      label: AppLocalizations.of(context).compressCompare,
      value: percent(_at),
      increasedValue: percent(_at + 0.1),
      decreasedValue: percent(_at - 0.1),
      onIncrease: () => _moveTo(_at + 0.1),
      onDecrease: () => _moveTo(_at - 0.1),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          return GestureDetector(
            excludeFromSemantics: true,
            onTapUp: (tap) => _moveTo(tap.localPosition.dx / width),
            onHorizontalDragUpdate: (drag) =>
                _moveTo(drag.localPosition.dx / width),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(onWindows ? 6 : 36),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  CustomPaint(
                    painter: _ComparePainter(
                      before: _before,
                      after: _after,
                      sample: widget.sample,
                      at: _at,
                      line: onWindows ? scheme.primary : decor.barBackground,
                    ),
                  ),
                  Positioned(
                    left: width * _at - handle / 2,
                    // Below the sizes at the top.
                    top: constraints.maxHeight / 2 - 8,
                    child: Container(
                      width: handle,
                      height: handle,
                      decoration: BoxDecoration(
                        color: onWindows
                            ? scheme.surfaceContainerLowest
                            : decor.barBackground,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: onWindows ? scheme.primary : Colors.white,
                          width: 2,
                        ),
                      ),
                      child: onWindows
                          ? Icon(
                              WindowsIcons.compare,
                              size: 16,
                              color: scheme.primary,
                            )
                          : Icon(Icons.swap_horiz, color: decor.onBar),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _ComparePainter extends CustomPainter {
  const _ComparePainter({
    required this.before,
    required this.after,
    required this.sample,
    required this.at,
    required this.line,
  });

  /// The piece now; null while it's being read.
  final ui.Image? before;

  /// The whole image it's from, made smaller.
  final ui.Image? after;
  final ShrinkSample sample;
  final double at;
  final Color line;

  @override
  void paint(Canvas canvas, Size size) {
    final box = Offset.zero & size;
    canvas.drawRect(box, Paint()..color = Colors.white);
    if (after case final after?) {
      final piece = sample.piece;
      _draw(
        canvas,
        size,
        after,
        Rect.fromLTRB(
          piece.left * after.width,
          piece.top * after.height,
          piece.right * after.width,
          piece.bottom * after.height,
        ),
      );
    }
    final middle = size.width * at;
    if (before case final before?) {
      canvas
        ..save()
        ..clipRect(Rect.fromLTWH(0, 0, middle, size.height));
      _draw(
        canvas,
        size,
        before,
        Rect.fromLTWH(0, 0, before.width.toDouble(), before.height.toDouble()),
      );
      canvas.restore();
    }
    canvas.drawRect(
      onWindows
          ? Rect.fromLTWH(middle - 1, 0, 2, size.height)
          : Rect.fromLTWH(middle - 2, 0, 4, size.height),
      Paint()..color = line,
    );
  }

  /// Fills the box with [from] of [image], turned as it is on the page.
  void _draw(Canvas canvas, Size size, ui.Image image, Rect from) {
    final to = sample.quarterTurns.isOdd ? size.flipped : size;
    final shown = applyBoxFit(BoxFit.cover, from.size, to).source;
    canvas
      ..save()
      ..translate(size.width / 2, size.height / 2)
      ..rotate(sample.quarterTurns * math.pi / 2)
      ..drawImageRect(
        image,
        Alignment.center.inscribe(shown, from),
        Rect.fromCenter(
          center: Offset.zero,
          width: to.width,
          height: to.height,
        ),
        Paint()..filterQuality = FilterQuality.medium,
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_ComparePainter old) =>
      old.before != before ||
      old.after != after ||
      old.at != at ||
      old.line != line;
}
