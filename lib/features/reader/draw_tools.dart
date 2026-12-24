import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/parts/floating_dock.dart';
import '../../app/parts/floating_panel.dart';
import '../../app/parts/large_app_bar.dart' show isShortScreen;
import '../../app/parts/pressed_shape.dart';
import '../../app/parts/shape_badge.dart';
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
    required this.optionsOpen,
    required this.onUndo,
    required this.onRedo,
    required this.onDone,
  });

  final AnnotationHistory history;

  /// Whether the colours and widths stand over the dock, where bars float.
  /// The reader folds them away when the page is touched, and the pen
  /// brings them back.
  final ValueNotifier<bool> optionsOpen;
  final VoidCallback onUndo;
  final VoidCallback onRedo;
  final VoidCallback onDone;

  Widget _dock(
    BuildContext context,
    AppLocalizations l10n,
    Pen pen,
    PenController pens,
  ) => ValueListenableBuilder(
    valueListenable: optionsOpen,
    builder: (context, open, _) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // The eraser has neither colour nor width.
        AnimatedSwitcher(
          duration: pressDuration(context),
          child: open && pen.tool == PenTool.pen
              ? _PenOptions(pen: pen, pens: pens)
              : const SizedBox(width: double.infinity),
        ),
        ListenableBuilder(
          listenable: history,
          builder: (context, _) => FloatingDock(
            label: l10n.drawToolsLabel,
            tools: [
              DockTool(
                icon: const Icon(Icons.edit),
                label: l10n.penTool,
                chosen: pen.tool == PenTool.pen,
                onPressed: () {
                  optionsOpen.value = pen.tool != PenTool.pen || !open;
                  pens.setTool(PenTool.pen);
                },
              ),
              DockTool(
                icon: const EraserIcon(),
                label: l10n.eraserTool,
                chosen: pen.tool == PenTool.eraser,
                onPressed: () => pens.setTool(PenTool.eraser),
              ),
              DockTool(
                icon: const Icon(Icons.undo),
                label: l10n.undo,
                onPressed: history.canUndo ? onUndo : null,
              ),
              DockTool(
                icon: const Icon(Icons.redo),
                label: l10n.redo,
                onPressed: history.canRedo ? onRedo : null,
              ),
            ],
            button: MainButton(
              icon: Icons.check,
              label: l10n.selectionDone,
              name: MainButtonName.under,
              round: true,
              onPressed: onDone,
            ),
          ),
        ),
      ],
    ),
  );

  /// Seven buttons and the bar's edges.
  static const _fullWidth = 7 * 48.0 + 2 * Tokens.space1;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final decor = PageWickDecor.of(context);
    final pen = ref.watch(penProvider);
    final pens = ref.read(penProvider.notifier);
    if (decor.floatingBars) return _dock(context, l10n, pen, pens);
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

/// The pen's widths, standing over its colours at the end of the dock, or
/// beside them on a phone on its side.
class _PenOptions extends StatelessWidget {
  const _PenOptions({required this.pen, required this.pens});

  final Pen pen;
  final PenController pens;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final beside = isShortScreen(context);
    // The thickest at the top, like a pen lifted off the page.
    final widths = [
      for (final width in PenWidth.values.reversed)
        IconButton(
          isSelected: width == pen.width,
          tooltip: l10n.penWidthLabel(width.label(l10n)),
          style: IconButton.styleFrom(
            backgroundColor: width == pen.width
                ? scheme.primaryContainer
                : null,
          ),
          icon: _Line(
            width: width,
            color: width == pen.width
                ? scheme.onPrimaryContainer
                : scheme.onSurface,
          ),
          onPressed: () => pens.setWidth(width),
        ),
    ];
    final panels = [
      FloatingPanel(
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Flex(
            direction: beside ? Axis.horizontal : Axis.vertical,
            mainAxisSize: MainAxisSize.min,
            children: widths,
          ),
        ),
      ),
      FloatingPanel(
        child: _ColourDots(
          colours: lineColours,
          selected: pen.colour.color,
          label: l10n.penColourLabel,
          onSelected: (colour) => pens.setColour(
            PenColour.values.firstWhere((c) => c.color == colour),
          ),
        ),
      ),
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Tokens.space3),
      child: Align(
        alignment: AlignmentDirectional.bottomEnd,
        heightFactor: 1,
        child: beside
            ? Row(
                mainAxisSize: MainAxisSize.min,
                spacing: Tokens.space2,
                children: panels,
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                spacing: Tokens.space2,
                children: panels,
              ),
      ),
    );
  }
}

/// Colours in a row, each a dot; the one in use is bigger, on a shape of
/// its own, with a tick.
class _ColourDots extends StatelessWidget {
  const _ColourDots({
    required this.colours,
    required this.selected,
    required this.label,
    required this.onSelected,
  });

  final List<NamedColour> colours;
  final Color selected;

  /// What TalkBack says for a colour's name.
  final String Function(String name) label;
  final ValueChanged<Color> onSelected;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.all(6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final colour in colours)
            Flexible(
              child: IconButton(
                isSelected: colour.color == selected,
                tooltip: label(colour.name(l10n)),
                padding: EdgeInsets.zero,
                icon: colour.color == selected
                    ? _ChosenDot(colour.color)
                    : Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          color: colour.color,
                          shape: BoxShape.circle,
                          // Black ink on a dark panel, yellow on a pale one.
                          border: Border.all(color: scheme.outline),
                        ),
                      ),
                onPressed: () => onSelected(colour.color),
              ),
            ),
        ],
      ),
    );
  }
}

class _ChosenDot extends StatelessWidget {
  const _ChosenDot(this.color);

  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 42,
    child: DecoratedBox(
      decoration: ShapeDecoration(
        color: color,
        shape: cookieShape(
          side: BorderSide(color: Theme.of(context).colorScheme.outline),
        ),
      ),
      child: Icon(
        Icons.check,
        size: 22,
        color: ThemeData.estimateBrightnessForColor(color) == Brightness.dark
            ? Colors.white
            : Colors.black87,
      ),
    ),
  );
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
    if (decor.floatingBars) {
      return FloatingDock(
        label: annotationKindName(l10n, row.kind),
        tools: [
          if (colours.length > 1)
            DockTool(
              icon: Builder(
                builder: (context) => _Swatch(
                  color: Color(row.color),
                  outline: IconTheme.of(context).color ?? decor.onBar,
                ),
              ),
              label: l10n.dockColour,
              onPressed: () => showAboveDock<void>(
                context,
                builder: (panel) => _ColourDots(
                  colours: colours,
                  selected: Color(row.color),
                  label: l10n.annotationColour,
                  onSelected: (colour) {
                    Navigator.of(panel).pop();
                    onColour(row, colour);
                  },
                ),
              ),
            ),
          if (textMarkKinds.contains(row.kind))
            DockTool(
              icon: Icon(
                hasComment
                    ? Icons.comment_outlined
                    : Icons.add_comment_outlined,
              ),
              label: l10n.commentTitle,
              onPressed: () => onComment(row),
            ),
          DockTool(
            icon: const Icon(Icons.delete_outline),
            label: l10n.noteDelete,
            onPressed: () => onDelete(row),
          ),
        ],
        button: MainButton(
          icon: Icons.check,
          label: l10n.selectionDone,
          name: MainButtonName.under,
          round: true,
          onPressed: onDone,
        ),
      );
    }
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
  const EraserIcon({super.key, this.color, this.filled = false});

  /// The [IconTheme]'s when null.
  final Color? color;
  final bool filled;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: const Size.square(24),
    painter: _EraserPainter(
      color ?? IconTheme.of(context).color ?? const Color(0xFF000000),
      filled: filled,
    ),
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
