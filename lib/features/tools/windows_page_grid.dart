import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart' show SliverGridRegularTileLayout;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/parts/windows_parts.dart';
import '../../l10n/app_localizations.dart';
import 'page_tile.dart';

/// A page as [WindowsPageGrid] shows it: a [PageSheet], and what's said after
/// its number ("was 8"), also for a screen reader.
typedef GridPage = ({Widget sheet, String? note, String? noteLabel});

/// A page tool's pages on Windows, with the mouse and the keyboard as in
/// Explorer: a click selects one page, Ctrl adds and Shift takes every page
/// between; the arrow keys walk. The grid has the focus as a whole, since its
/// pages come and go as it scrolls.
class WindowsPageGrid<T extends Object> extends StatefulWidget {
  const WindowsPageGrid({
    super.key,
    required this.ids,
    required this.selected,
    required this.onSelect,
    required this.page,
    this.toggles = false,
    this.onMove,
    this.menu,
    this.maxPageWidth = 132,
    this.scroll,
  });

  /// Tells the pages apart, in their order.
  final List<T> ids;
  final Set<T> selected;

  /// These, and no others, are now selected.
  final ValueChanged<Set<T>> onSelect;
  final GridPage Function(int index) page;

  /// Whether a click adds a page or takes it off, for a tool that works on
  /// many at once.
  final bool toggles;

  /// Puts the pages in the set before the one that's now at the index;
  /// after them all for the number of pages. Without it nothing is dragged.
  final void Function(Set<T> group, int before)? onMove;

  /// What the right button offers for the pages selected.
  final ValueGetter<List<MenuChoice?>>? menu;
  final double maxPageWidth;

  /// Where the grid is scrolled to, for a tool that scrolls it itself.
  final ScrollController? scroll;

  @override
  State<WindowsPageGrid<T>> createState() => _WindowsPageGridState<T>();
}

class _WindowsPageGridState<T extends Object>
    extends State<WindowsPageGrid<T>> {
  final _focus = FocusNode(debugLabel: 'page grid');
  late final _scroll = widget.scroll ?? ScrollController();
  final _box = GlobalKey();

  /// The page the keyboard is on, and the one that Shift selects from.
  T? _cursor;
  T? _anchor;

  /// Whether the frame round [_cursor] shows: once a key was used, until the
  /// next click.
  bool _framed = false;

  /// The pages being dragged, and where the pointer is in the window.
  Set<T>? _dragged;
  final _pointer = ValueNotifier<Offset?>(null);
  EdgeDraggingAutoScroller? _scroller;

  static const _padding = EdgeInsets.fromLTRB(16, 12, 16, 16);

  @override
  void didUpdateWidget(WindowsPageGrid<T> old) {
    super.didUpdateWidget(old);
    if (_anchor != null && !widget.ids.contains(_anchor)) _anchor = null;
    final cursor = _cursor;
    if (cursor == null || widget.ids.contains(cursor)) return;
    // Deleted: what's in its place now.
    _cursor = widget.ids.isEmpty
        ? null
        : widget.ids[old.ids.indexOf(cursor).clamp(0, widget.ids.length - 1)];
  }

  @override
  void dispose() {
    _scroller?.stopAutoScroll();
    _focus.dispose();
    if (widget.scroll == null) _scroll.dispose();
    _pointer.dispose();
    super.dispose();
  }

  // ---- what's where ---------------------------------------------------------

  int get _count => widget.ids.length;

  int? get _at {
    final cursor = _cursor;
    final at = cursor == null ? -1 : widget.ids.indexOf(cursor);
    return at < 0 ? null : at;
  }

  PageGridDelegate get _delegate =>
      PageGridDelegate(context, maxPageWidth: widget.maxPageWidth);

  SliverGridRegularTileLayout get _layout {
    final box = _box.currentContext!.findRenderObject()! as RenderBox;
    return _delegate.layoutFor(box.size.width - _padding.horizontal);
  }

  /// Where the page at [row] and [column] is in all that scrolls.
  Rect _cell(SliverGridRegularTileLayout layout, int row, int column) =>
      Offset(
        _padding.left + column * layout.crossAxisStride,
        _padding.top + row * layout.mainAxisStride,
      ) &
      Size(layout.childCrossAxisExtent, layout.childMainAxisExtent);

  Rect _rect(int i) {
    final layout = _layout;
    final columns = layout.crossAxisCount;
    return _cell(layout, i ~/ columns, i % columns);
  }

  void _reveal(int i) {
    final position = _scroll.position;
    final rect = _rect(i).inflate(PageGridDelegate.gap);
    final least = math.min(rect.top, rect.bottom - position.viewportDimension);
    final to = position.pixels
        .clamp(least, rect.top)
        .clamp(0, position.maxScrollExtent)
        .toDouble();
    if (to != position.pixels) position.jumpTo(to);
  }

  // ---- selecting ------------------------------------------------------------

  void _toggle(int i) {
    final id = widget.ids[i];
    _anchor = id;
    widget.onSelect(
      widget.selected.contains(id)
          ? ({...widget.selected}..remove(id))
          : {...widget.selected, id},
    );
  }

  void _only(int i) {
    _anchor = widget.ids[i];
    widget.onSelect({widget.ids[i]});
  }

  /// Selects from where that began to [i].
  void _selectTo(int i) {
    final from = widget.ids.indexOf(_anchor ??= widget.ids[i]);
    widget.onSelect({
      if (widget.toggles) ...widget.selected,
      ...widget.ids.getRange(math.min(from, i), math.max(from, i) + 1),
    });
  }

  void _click(int i, {required bool finger}) {
    _focus.requestFocus();
    _anchor ??= _cursor;
    setState(() {
      _cursor = widget.ids[i];
      _framed = false;
    });
    final keyboard = HardwareKeyboard.instance;
    if (keyboard.isShiftPressed) return _selectTo(i);
    // A finger has no Ctrl key, and adds to what's selected.
    if (widget.toggles || finger || keyboard.isControlPressed) {
      return _toggle(i);
    }
    _only(i);
  }

  void _showMenu(int i, Offset at, {bool byKey = false}) {
    final menu = widget.menu;
    if (menu == null) return;
    _focus.requestFocus();
    setState(() {
      _cursor = widget.ids[i];
      _framed = byKey;
    });
    // About all that's selected, if it's part of that, or it alone.
    if (!widget.selected.contains(widget.ids[i])) _only(i);
    // Once the screen knows what's selected.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(showMenuAt(context, at, menu(), byKey: byKey));
    });
  }

  // ---- the keyboard ---------------------------------------------------------

  void _onFocus(bool on) => setState(() {
    if (!on ||
        !HardwareKeyboard.instance.isLogicalKeyPressed(
          LogicalKeyboardKey.tab,
        )) {
      return;
    }
    if (_at == null && _count > 0) _cursor = widget.ids.first;
    _framed = true;
  });

  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    final keyboard = HardwareKeyboard.instance;
    if (event is KeyUpEvent || keyboard.isAltPressed || _count == 0) {
      return KeyEventResult.ignored;
    }
    final at = _at;
    if (menuKeys.any((key) => key.accepts(event, keyboard))) {
      if (at == null) return KeyEventResult.ignored;
      _reveal(at);
      final box = _box.currentContext!.findRenderObject()! as RenderBox;
      final centre = _rect(at).center.translate(0, -_scroll.offset);
      _showMenu(at, box.localToGlobal(centre), byKey: true);
      return KeyEventResult.handled;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.keyA && keyboard.isControlPressed) {
      widget.onSelect({...widget.selected, ...widget.ids});
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.space || key == LogicalKeyboardKey.enter) {
      if (at == null) return KeyEventResult.ignored;
      if (event is KeyDownEvent) {
        setState(() => _framed = true);
        _toggle(at);
      }
      return KeyEventResult.handled;
    }
    final columns = _layout.crossAxisCount;
    final last = _count - 1;
    int rows(int at, int by) {
      final row = at ~/ columns;
      final to = (row + by).clamp(0, last ~/ columns);
      return to == row ? at : math.min(to * columns + at % columns, last);
    }

    int page() => math.max(
      1,
      _scroll.position.viewportDimension ~/ _layout.mainAxisStride,
    );
    final int Function(int at)? go = switch (key) {
      LogicalKeyboardKey.home => (_) => 0,
      LogicalKeyboardKey.end => (_) => last,
      LogicalKeyboardKey.arrowLeft => (at) => math.max(0, at - 1),
      LogicalKeyboardKey.arrowRight => (at) => math.min(last, at + 1),
      LogicalKeyboardKey.arrowUp => (at) => rows(at, -1),
      LogicalKeyboardKey.arrowDown => (at) => rows(at, 1),
      LogicalKeyboardKey.pageUp => (at) => rows(at, -page()),
      LogicalKeyboardKey.pageDown => (at) => rows(at, page()),
      _ => null,
    };
    if (go == null) return KeyEventResult.ignored;
    final to = key == LogicalKeyboardKey.end ? last : (at == null ? 0 : go(at));
    if (keyboard.isShiftPressed) _anchor ??= _cursor;
    setState(() {
      _cursor = widget.ids[to];
      _framed = true;
    });
    _reveal(to);
    if (keyboard.isShiftPressed) {
      _selectTo(to);
    } else if (!keyboard.isControlPressed && !widget.toggles) {
      _only(to);
    }
    return KeyEventResult.handled;
  }

  // ---- dragging -------------------------------------------------------------

  void _startDrag(T id) {
    final group = widget.selected.contains(id) ? widget.selected : {id};
    _focus.requestFocus();
    if (!widget.selected.contains(id)) _only(widget.ids.indexOf(id));
    setState(() {
      _cursor = id;
      _framed = false;
      _dragged = {...group};
    });
  }

  void _endDrag() {
    _scroller?.stopAutoScroll();
    if (!mounted) return;
    _pointer.value = null;
    setState(() => _dragged = null);
  }

  void _dragOver(Offset pointer) {
    _pointer.value = pointer;
    (_scroller ??= EdgeDraggingAutoScroller(
      _scroll.position.context as ScrollableState,
      velocityScalar: 30,
    )).startAutoScrollIfNecessary(
      Rect.fromCenter(center: pointer, width: 1, height: 80),
    );
  }

  /// The gap between two pages that the pointer is nearest to: the row, and
  /// the pages of it before the gap.
  (int, int)? get _drop {
    final pointer = _pointer.value;
    if (pointer == null || _count == 0) return null;
    final box = _box.currentContext!.findRenderObject()! as RenderBox;
    final at = box.globalToLocal(pointer).translate(0, _scroll.offset);
    final layout = _layout;
    final columns = layout.crossAxisCount;
    final row = ((at.dy - _padding.top) / layout.mainAxisStride).floor().clamp(
      0,
      (_count - 1) ~/ columns,
    );
    final column = ((at.dx - _padding.left) / layout.crossAxisStride)
        .round()
        .clamp(0, math.min<int>(columns, _count - row * columns));
    return (row, column);
  }

  void _dropped() {
    final (row, column) = _drop!;
    widget.onMove!(_dragged!, row * _layout.crossAxisCount + column);
  }

  /// The line where the pages being dragged would go.
  Widget _dropLine() => AnimatedBuilder(
    animation: Listenable.merge([_scroll, _pointer]),
    builder: (context, _) {
      final drop = _drop;
      if (drop == null) return const SizedBox.shrink();
      final cell = _cell(_layout, drop.$1, drop.$2);
      return Stack(
        children: [
          Positioned(
            left: cell.left - PageGridDelegate.gap / 2 - 1.5,
            top: cell.top - _scroll.offset,
            width: 3,
            height: cell.height,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primary,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
        ],
      );
    },
  );

  // ---- drawing --------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final cursor = _framed && _focus.hasFocus ? _at : null;
    final pages = CustomScrollView(
      controller: _scroll,
      slivers: [
        SliverPadding(
          padding: _padding,
          sliver: SliverGrid.builder(
            gridDelegate: _delegate,
            itemCount: _count,
            // A page keeps its picture as it moves, and its drag.
            findChildIndexCallback: (key) {
              final i = widget.ids.indexOf((key as ValueKey<T>).value);
              return i < 0 ? null : i;
            },
            itemBuilder: (context, i) => _tile(i, focused: i == cursor),
          ),
        ),
      ],
    );
    return Focus(
      focusNode: _focus,
      autofocus: true,
      // A page says that it has the focus.
      includeSemantics: false,
      onFocusChange: _onFocus,
      onKeyEvent: _onKey,
      child: KeyedSubtree(
        key: _box,
        child: widget.onMove == null
            ? pages
            : DragTarget<T>(
                onMove: (details) => _dragOver(details.offset),
                onLeave: (_) {
                  _scroller?.stopAutoScroll();
                  _pointer.value = null;
                },
                onAcceptWithDetails: (_) => _dropped(),
                builder: (context, _, _) => Stack(
                  fit: StackFit.expand,
                  children: [
                    pages,
                    IgnorePointer(child: _dropLine()),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _tile(int i, {required bool focused}) {
    final id = widget.ids[i];
    final page = widget.page(i);
    final selected = widget.selected.contains(id);
    final l10n = AppLocalizations.of(context);
    final position = l10n.pageOfCount(i + 1, _count);
    final faded = _dragged?.contains(id) ?? false;
    final tile = Semantics(
      button: true,
      excludeSemantics: true,
      selected: selected,
      focusable: true,
      focused: focused,
      label: page.noteLabel == null ? position : '$position, ${page.noteLabel}',
      onTap: () => _toggle(i),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: (details) =>
            _click(i, finger: details.kind == PointerDeviceKind.touch),
        onSecondaryTapUp: (details) => _showMenu(i, details.globalPosition),
        child: _Tile(
          page: page,
          number: i + 1,
          selected: selected,
          focused: focused,
          onTick: () => _toggle(i),
        ),
      ),
    );
    if (widget.onMove == null) {
      return KeyedSubtree(key: ValueKey(id), child: tile);
    }
    final dragged = _Dragged(
      sheet: page.sheet,
      count: selected ? widget.selected.length : 1,
      size: () => Size(
        _layout.childCrossAxisExtent - 2 * PageTile.cardMargin,
        _layout.childMainAxisExtent * .8,
      ),
    );
    return KeyedSubtree(
      key: ValueKey(id),
      child: _MouseDraggable<T>(
        data: id,
        feedback: dragged,
        onDragStarted: () => _startDrag(id),
        onDragCompleted: _endDrag,
        onDraggableCanceled: (_, _) => _endDrag(),
        dragAnchorStrategy: pointerDragAnchorStrategy,
        // A finger scrolls, so it holds the page first, as on a phone.
        child: _TouchDraggable<T>(
          data: id,
          feedback: dragged,
          onDragStarted: () => _startDrag(id),
          onDragCompleted: _endDrag,
          onDraggableCanceled: (_, _) => _endDrag(),
          dragAnchorStrategy: pointerDragAnchorStrategy,
          child: Opacity(opacity: faded ? .4 : 1, child: tile),
        ),
      ),
    );
  }
}

/// A page with its number, on grey with a frame when it's selected and a
/// tick box in the corner, which shows under the pointer too.
class _Tile extends StatefulWidget {
  const _Tile({
    required this.page,
    required this.number,
    required this.selected,
    required this.focused,
    required this.onTick,
  });

  final GridPage page;
  final int number;
  final bool selected;
  final bool focused;
  final VoidCallback onTick;

  @override
  State<_Tile> createState() => _TileState();
}

class _TileState extends State<_Tile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final selected = widget.selected;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: selected
              ? scheme.primaryContainer
              : _hovered
              ? theme.hoverColor
              : null,
          borderRadius: BorderRadius.circular(4),
        ),
        // Over the page, so that a wide one doesn't cover it.
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            border: selected
                ? Border.all(color: scheme.primary, width: 2)
                : null,
            borderRadius: BorderRadius.circular(4),
          ),
          child: Stack(
            children: [
              Positioned.fill(
                child: Padding(
                  padding: const EdgeInsets.all(PageTile.cardMargin),
                  child: Column(
                    children: [
                      Expanded(child: widget.page.sheet),
                      const SizedBox(height: PageTile.labelGap),
                      _number(theme),
                    ],
                  ),
                ),
              ),
              if (selected || _hovered)
                PositionedDirectional(
                  top: 0,
                  end: 0,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: widget.onTick,
                    child: Padding(
                      padding: const EdgeInsets.all(6),
                      child: WindowsTick(on: selected),
                    ),
                  ),
                ),
              if (widget.focused)
                Positioned.fill(
                  left: 3,
                  top: 3,
                  right: 3,
                  bottom: 3,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border.all(color: scheme.onSurface, width: 1.5),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _number(ThemeData theme) => Text.rich(
    TextSpan(
      text: '${widget.number}',
      children: [
        if (widget.page.note case final note?)
          TextSpan(
            text: '  $note',
            style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
          ),
      ],
    ),
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: theme.textTheme.bodySmall!.copyWith(
      height: 16 / 12,
      color: theme.colorScheme.onSurface,
    ),
  );
}

/// The pages under the pointer, and how many they are.
class _Dragged extends StatelessWidget {
  const _Dragged({
    required this.sheet,
    required this.count,
    required this.size,
  });

  final Widget sheet;
  final int count;

  /// Its size in the grid, once the drag has begun.
  final ValueGetter<Size> size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return FractionalTranslation(
      translation: const Offset(-.6, -.6),
      child: SizedBox.fromSize(
        size: size(),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            if (count > 1)
              Positioned.fill(
                left: 8,
                top: 8,
                right: -8,
                bottom: -8,
                child: Opacity(opacity: .7, child: sheet),
              ),
            Positioned.fill(child: sheet),
            if (count > 1)
              PositionedDirectional(
                top: -10,
                end: -10,
                child: Material(
                  color: scheme.primary,
                  shape: const StadiumBorder(),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minWidth: 24),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 3,
                      ),
                      child: Text(
                        '$count',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: scheme.onPrimary,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Dragged at once by a mouse or a pen, but only once it moves on purpose.
class _MouseDraggable<T extends Object> extends Draggable<T> {
  const _MouseDraggable({
    required super.child,
    required super.feedback,
    super.data,
    super.onDragStarted,
    super.onDragCompleted,
    super.onDraggableCanceled,
    super.dragAnchorStrategy,
  });

  @override
  MultiDragGestureRecognizer createRecognizer(
    GestureMultiDragStartCallback onStart,
  ) => _MouseDragRecognizer()..onStart = onStart;
}

class _MouseDragRecognizer extends MultiDragGestureRecognizer {
  _MouseDragRecognizer()
    : super(
        debugOwner: null,
        supportedDevices: const {
          PointerDeviceKind.mouse,
          PointerDeviceKind.stylus,
        },
        allowedButtonsFilter: (buttons) => buttons == kPrimaryButton,
      );

  @override
  MultiDragPointerState createNewPointerState(PointerDownEvent event) =>
      _MouseDragState(event.position, event.kind, gestureSettings);

  @override
  String get debugDescription => 'page drag';
}

class _MouseDragState extends MultiDragPointerState {
  _MouseDragState(super.initialPosition, super.kind, super.gestureSettings);

  @override
  void checkForResolutionAfterMove() {
    // Flutter's own starts after a single pixel, which a click can move.
    if (pendingDelta!.distance > 4) resolve(GestureDisposition.accepted);
  }

  @override
  void accepted(GestureMultiDragStartCallback starter) =>
      starter(initialPosition);
}

/// Dragged by a finger that has held it.
class _TouchDraggable<T extends Object> extends LongPressDraggable<T> {
  const _TouchDraggable({
    required super.child,
    required super.feedback,
    super.data,
    super.onDragStarted,
    super.onDragCompleted,
    super.onDraggableCanceled,
    super.dragAnchorStrategy,
  });

  @override
  DelayedMultiDragGestureRecognizer createRecognizer(
    GestureMultiDragStartCallback onStart,
  ) => DelayedMultiDragGestureRecognizer(
    supportedDevices: const {PointerDeviceKind.touch},
  )..onStart = onStart;
}
