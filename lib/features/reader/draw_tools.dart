import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';
import '../../l10n/app_localizations.dart';
import '../annotations/pen.dart';

/// The bottom bar's row while drawing: pen and eraser, the pen's colour and
/// width, and Done.
class DrawTools extends ConsumerWidget {
  const DrawTools({super.key, required this.onDone});

  final VoidCallback onDone;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final decor = PageWickDecor.of(context);
    final pen = ref.watch(penProvider);
    final pens = ref.read(penProvider.notifier);
    final mark = decor.barMark;
    return Row(
      children: [
        const SizedBox(width: Tokens.space1),
        IconButton(
          isSelected: pen.tool == PenTool.pen,
          icon: const Icon(Icons.edit_outlined),
          selectedIcon: Icon(Icons.edit, color: mark),
          tooltip: l10n.penTool,
          onPressed: () => pens.setTool(PenTool.pen),
        ),
        IconButton(
          isSelected: pen.tool == PenTool.eraser,
          icon: EraserIcon(color: decor.onBar),
          selectedIcon: EraserIcon(color: mark, filled: true),
          tooltip: l10n.eraserTool,
          onPressed: () => pens.setTool(PenTool.eraser),
        ),
        const Spacer(),
        _Choice<PenColour>(
          tooltip: l10n.penColourLabel(pen.colour.label(l10n)),
          values: PenColour.values,
          selected: pen.colour,
          label: (c) => c.label(l10n),
          picture: (c, outline) => _Swatch(color: c.color, outline: outline),
          onSelected: pens.setColour,
        ),
        _Choice<PenWidth>(
          tooltip: l10n.penWidthLabel(pen.width.label(l10n)),
          values: PenWidth.values,
          selected: pen.width,
          label: (w) => w.label(l10n),
          picture: (w, outline) => _Line(width: w, color: outline),
          onSelected: pens.setWidth,
        ),
        const Spacer(),
        IconButton(
          icon: const Icon(Icons.check),
          tooltip: l10n.drawDone,
          onPressed: onDone,
        ),
        const SizedBox(width: Tokens.space1),
      ],
    );
  }
}

/// A button showing the current choice that opens a menu of all of them.
class _Choice<T> extends StatelessWidget {
  const _Choice({
    required this.tooltip,
    required this.values,
    required this.selected,
    required this.label,
    required this.picture,
    required this.onSelected,
  });

  final String tooltip;
  final List<T> values;
  final T selected;
  final String Function(T) label;

  /// The choice drawn small, in [ink] where it needs one (against the bar
  /// or the menu).
  final Widget Function(T value, Color ink) picture;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    final onBar = PageWickDecor.of(context).onBar;
    final onMenu = Theme.of(context).colorScheme.onSurface;
    return MenuAnchor(
      menuChildren: [
        for (final value in values)
          MenuItemButton(
            leadingIcon: picture(value, onMenu),
            trailingIcon: value == selected ? const Icon(Icons.check) : null,
            onPressed: () => onSelected(value),
            child: Text(label(value)),
          ),
      ],
      builder: (context, menu, _) => IconButton(
        icon: picture(selected, onBar),
        tooltip: tooltip,
        onPressed: () => menu.isOpen ? menu.close() : menu.open(),
      ),
    );
  }
}

/// A dot of the pen's colour, ringed so dark ink shows on the dark bar.
class _Swatch extends StatelessWidget {
  const _Swatch({required this.color, required this.outline});

  final Color color;
  final Color outline;

  @override
  Widget build(BuildContext context) => Container(
    width: 22,
    height: 22,
    decoration: BoxDecoration(
      color: color,
      shape: BoxShape.circle,
      border: Border.all(color: outline, width: 2),
    ),
  );
}

/// A short line as thick as the pen draws (at the page's usual size).
class _Line extends StatelessWidget {
  const _Line({required this.width, required this.color});

  final PenWidth width;
  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 24,
    height: 24,
    child: Center(
      child: Container(
        width: 22,
        height: switch (width) {
          PenWidth.fine => 2,
          PenWidth.medium => 4,
          PenWidth.bold => 7,
        },
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(4),
        ),
      ),
    ),
  );
}

/// An eraser, tilted, with its band: Material's icons have none.
class EraserIcon extends StatelessWidget {
  const EraserIcon({super.key, required this.color, this.filled = false});

  final Color color;
  final bool filled;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: const Size.square(24),
    painter: _EraserPainter(color, filled: filled),
  );
}

class _EraserPainter extends CustomPainter {
  _EraserPainter(this.color, {required this.filled});

  final Color color;
  final bool filled;

  @override
  void paint(Canvas canvas, Size size) {
    final unit = size.width / 24;
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2 * unit
      ..strokeJoin = StrokeJoin.round;
    canvas
      ..save()
      ..translate(12 * unit, 11 * unit)
      ..rotate(-0.785); // 45° up to the right
    final body = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset.zero, width: 18 * unit, height: 9 * unit),
      Radius.circular(2 * unit),
    );
    if (filled) {
      // The working end (left) solid.
      canvas
        ..save()
        ..clipRect(Rect.fromLTRB(-9 * unit, -5 * unit, -2 * unit, 5 * unit))
        ..drawRRect(body, Paint()..color = color)
        ..restore();
    }
    canvas
      ..drawRRect(body, line)
      ..drawLine(
        Offset(-2 * unit, -4.5 * unit),
        Offset(-2 * unit, 4.5 * unit),
        line,
      )
      ..restore()
      // The line it leaves on the page.
      ..drawLine(
        Offset(4 * unit, 21 * unit),
        Offset(21 * unit, 21 * unit),
        line,
      );
  }

  @override
  bool shouldRepaint(_EraserPainter old) =>
      old.color != color || old.filled != filled;
}
