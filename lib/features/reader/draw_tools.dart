import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';
import '../../core/storage/database.dart';
import '../../l10n/app_localizations.dart';
import '../annotations/annotation_history.dart';
import '../annotations/annotation_list.dart';
import '../annotations/annotations_repository.dart';
import '../annotations/mark_colours.dart';
import '../annotations/pen.dart';
import '../annotations/text_marks.dart';

/// The bottom bar's row while drawing: pen and eraser, the pen's colour and
/// width, Undo and Redo, and Done.
class DrawTools extends ConsumerWidget {
  const DrawTools({
    super.key,
    required this.history,
    required this.onUndo,
    required this.onRedo,
    required this.onDone,
  });

  final AnnotationHistory history;
  final VoidCallback onUndo;
  final VoidCallback onRedo;
  final VoidCallback onDone;

  /// Seven buttons and the bar's edges.
  static const _fullWidth = 7 * 48.0 + 2 * Tokens.space1;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final decor = PageWickDecor.of(context);
    final pen = ref.watch(penProvider);
    final pens = ref.read(penProvider.notifier);
    final mark = decor.barMark;
    final tools = [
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
    ];
    final choices = [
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
    ];
    final undoRedo = UndoRedoButtons(
      history: history,
      onUndo: onUndo,
      onRedo: onRedo,
    );
    return LayoutBuilder(
      builder: (context, box) => Row(
        children: [
          const SizedBox(width: Tokens.space1),
          if (box.maxWidth >= _fullWidth) ...[
            ...tools,
            const Spacer(),
            ...choices,
            const Spacer(),
            undoRedo,
          ] else
            // A narrow screen: the tools slide sideways, Done stays put.
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: [...tools, ...choices, undoRedo]),
              ),
            ),
          IconButton(
            icon: const Icon(Icons.check),
            tooltip: l10n.drawDone,
            onPressed: onDone,
          ),
          const SizedBox(width: Tokens.space1),
        ],
      ),
    );
  }
}

/// Undo and Redo, each greyed out while there's nothing to take back or
/// make again.
class UndoRedoButtons extends StatelessWidget {
  const UndoRedoButtons({
    super.key,
    required this.history,
    required this.onUndo,
    required this.onRedo,
  });

  final AnnotationHistory history;
  final VoidCallback onUndo;
  final VoidCallback onRedo;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ListenableBuilder(
      listenable: history,
      builder: (context, _) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            icon: const Icon(Icons.undo),
            tooltip: l10n.undo,
            onPressed: history.canUndo ? onUndo : null,
          ),
          IconButton(
            icon: const Icon(Icons.redo),
            tooltip: l10n.redo,
            onPressed: history.canRedo ? onRedo : null,
          ),
        ],
      ),
    );
  }
}

/// The bottom bar's row while a highlight, underline, strikethrough or pen
/// stroke is selected: what it is, its colour, its comment (marked text
/// only), Delete and Done. Follows the row in the database, so a change
/// shows here as soon as it's saved.
class SelectionTools extends ConsumerWidget {
  const SelectionTools({
    super.key,
    required this.documentHash,
    required this.id,
    required this.onColour,
    required this.onComment,
    required this.onDelete,
    required this.onDone,
  });

  final String documentHash;
  final int id;
  final void Function(Annotation row, Color colour) onColour;
  final ValueChanged<Annotation> onComment;
  final ValueChanged<Annotation> onDelete;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final decor = PageWickDecor.of(context);
    final row = ref
        .watch(annotationsProvider(documentHash))
        .value
        ?.where((a) => a.id == id)
        .firstOrNull;
    // Deleted (or undone) a moment ago: the reader is about to deselect it.
    if (row == null) return const SizedBox.shrink();
    final listed = coloursFor(row.kind);
    final current = listed
        .where((c) => c.color.toARGB32() == row.color)
        .firstOrNull;
    // A colour that isn't on the list is shown as it is, and can be left.
    final colours = [
      if (current == null) NamedColour(Color(row.color), (l) => l.colourOther),
      ...listed,
    ];
    final hasComment = row.note?.trim().isNotEmpty ?? false;
    return Row(
      children: [
        const SizedBox(width: Tokens.space4),
        Expanded(
          child: Text(
            annotationKindName(l10n, row.kind),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleSmall
                ?.copyWith(color: decor.onBar),
          ),
        ),
        if (colours.length > 1)
          _Choice<NamedColour>(
            tooltip: l10n.annotationColour(colourName(l10n, Color(row.color))),
            values: colours,
            selected: current ?? colours.first,
            label: (c) => c.name(l10n),
            picture: (c, outline) => _Swatch(color: c.color, outline: outline),
            onSelected: (c) => onColour(row, c.color),
          ),
        if (textMarkKinds.contains(row.kind))
          IconButton(
            icon: Icon(
              hasComment ? Icons.comment_outlined : Icons.add_comment_outlined,
            ),
            tooltip: hasComment ? l10n.commentEdit : l10n.commentAdd,
            onPressed: () => onComment(row),
          ),
        IconButton(
          icon: const Icon(Icons.delete_outline),
          tooltip: l10n.noteDelete,
          onPressed: () => onDelete(row),
        ),
        IconButton(
          icon: const Icon(Icons.check),
          tooltip: l10n.selectionDone,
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
