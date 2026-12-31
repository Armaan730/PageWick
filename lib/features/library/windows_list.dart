import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/parts/windows_parts.dart';
import '../../app/theme/tokens.dart';
import '../../core/platform/document_source.dart';
import '../../core/storage/database.dart';
import 'all_pdfs.dart' show libraryRowFor;
import 'folder_overview.dart';
import 'home_cards.dart' show CardProgress;
import 'pdf_grid.dart';
import 'pdf_selection.dart';
import 'pdf_table.dart';

/// What a row or card of [WindowsList] does.
typedef ListItem = ({
  /// The keyboard is on it.
  bool focused,
  VoidCallback onTap,
  VoidCallback onLongPress,

  /// The right mouse button, and where in the window.
  ValueChanged<Offset> onMenu,
});

/// What a place in the Windows library holds, as a table or a grid, with the
/// mouse and the keyboard as in Explorer. The list has the focus as a whole:
/// its rows come and go as it scrolls, so it remembers itself which one the
/// keyboard is on.
class WindowsList extends ConsumerStatefulWidget {
  const WindowsList({
    super.key,
    required this.folders,
    required this.pdfs,
    required this.library,
    required this.grid,
    this.startOn,
    required this.onOpenFolder,
    required this.menu,
  });

  /// First, then the [pdfs].
  final List<PdfFolder> folders;
  final List<PdfFileInfo> pdfs;

  /// See `libraryByPathProvider`.
  final Map<String, List<Document>> library;
  final bool grid;

  /// The path the keyboard starts on: the folder that was left for this one.
  final String? startOn;
  final ValueChanged<String> onOpenFolder;

  /// What the right button offers for a folder, or for the PDFs selected.
  final List<MenuChoice?> Function(PdfFolder? folder) menu;

  @override
  ConsumerState<WindowsList> createState() => WindowsListState();
}

class WindowsListState extends ConsumerState<WindowsList> {
  final _focus = FocusNode(debugLabel: 'library list');
  final _scroll = ScrollController();

  /// Paths, since sorting or a change on disk puts them elsewhere: the one
  /// the keyboard is on, and the one that Shift selects from.
  late String? _cursor = widget.startOn;
  String? _anchor;

  /// Whether the frame round [_cursor] shows: once a key was used, until the
  /// next click.
  late bool _framed = widget.startOn != null;

  @override
  void initState() {
    super.initState();
    if (_cursor == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_at case final at? when mounted) _reveal(at);
    });
  }

  @override
  void didUpdateWidget(WindowsList oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Moved or deleted: what's in its place now.
    if (_cursor == null || _at != null) return;
    final was = _indexIn(oldWidget, _cursor);
    _cursor = was == null || _count == 0
        ? null
        : _path(math.min(was, _count - 1));
  }

  @override
  void dispose() {
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  // ---- what's where ---------------------------------------------------------

  int get _folders => widget.folders.length;
  int get _count => _folders + widget.pdfs.length;

  String _path(int i) =>
      i < _folders ? widget.folders[i].path : widget.pdfs[i - _folders].path;

  int? get _at => _indexIn(widget, _cursor);

  static int? _indexIn(WindowsList list, String? path) {
    if (path == null) return null;
    final folder = list.folders.indexWhere((folder) => folder.path == path);
    if (folder >= 0) return folder;
    final pdf = list.pdfs.indexWhere((pdf) => pdf.path == path);
    return pdf < 0 ? null : list.folders.length + pdf;
  }

  /// Room for the frame round a selected card.
  static const _cardFrame = 4.0;

  GridMetrics _metrics(double width) => GridMetrics(
    width: width - 2 * _cardFrame,
    scaler: MediaQuery.textScalerOf(context),
    progress: CardProgress.height,
  );

  /// Cards beside each other; the table has one row under another.
  int get _columns => widget.grid ? _metrics(context.size!.width).columns : 1;

  /// Where item [i] is in all that scrolls.
  Rect _rect(int i) {
    final width = context.size!.width;
    final row = PdfTable.rowHeight(context);
    if (!widget.grid || i < _folders) {
      return Rect.fromLTWH(0, i * row, width, row);
    }
    final metrics = _metrics(width);
    final card = i - _folders;
    return Rect.fromLTWH(
      _cardFrame +
          (card % metrics.columns) * (metrics.cardWidth + GridMetrics.gap),
      _folders * row + Tokens.space3 + metrics.rowTop(card),
      metrics.cardWidth,
      metrics.cardHeight,
    );
  }

  void _reveal(int i) {
    if (!_scroll.hasClients) return;
    final position = _scroll.position;
    final rect = _rect(i);
    // The whole of it, or its top where it's higher than the list.
    final least = math.min(
      rect.top,
      rect.bottom + _cardFrame - position.viewportDimension,
    );
    final to = position.pixels
        .clamp(least, rect.top)
        .clamp(0, position.maxScrollExtent)
        .toDouble();
    if (to != position.pixels) position.jumpTo(to);
  }

  // ---- the keyboard ---------------------------------------------------------

  /// Puts the keyboard on the first one, from the search box.
  void start() {
    if (_count == 0) return;
    _focus.requestFocus();
    _moveTo(0);
  }

  void _onFocus(bool on) => setState(() {
    if (!on ||
        !HardwareKeyboard.instance.isLogicalKeyPressed(
          LogicalKeyboardKey.tab,
        )) {
      return;
    }
    if (_at == null && _count > 0) _cursor = _path(0);
    _framed = true;
  });

  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    final keyboard = HardwareKeyboard.instance;
    if (event is KeyUpEvent || keyboard.isAltPressed || _count == 0) {
      return KeyEventResult.ignored;
    }
    if (menuKeys.any((key) => key.accepts(event, keyboard))) {
      _menuByKey();
      return KeyEventResult.handled;
    }
    final at = _at;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      if (at == null) return KeyEventResult.ignored;
      if (event is KeyDownEvent) _open(at);
      return KeyEventResult.handled;
    }
    final control = keyboard.isControlPressed;
    if (key == LogicalKeyboardKey.space) {
      if (at == null) return KeyEventResult.ignored;
      if (event is KeyDownEvent) _pick(at, toggle: control);
      return KeyEventResult.handled;
    }
    final to = _next(key, at);
    if (to == null) return KeyEventResult.ignored;
    _moveTo(to, extend: keyboard.isShiftPressed, select: !control);
    return KeyEventResult.handled;
  }

  /// Where [key] goes from [at]; the first one from nowhere. Null for a key
  /// that goes nowhere.
  int? _next(LogicalKeyboardKey key, int? at) {
    final last = _count - 1;
    int page() =>
        math.max(1, _scroll.position.viewportDimension ~/ _rect(last).height);
    final int Function(int at)? go = switch (key) {
      LogicalKeyboardKey.home => (_) => 0,
      LogicalKeyboardKey.end => (_) => last,
      LogicalKeyboardKey.arrowUp => (at) => _down(at, -1),
      LogicalKeyboardKey.arrowDown => (at) => _down(at, 1),
      LogicalKeyboardKey.pageUp => (at) => _down(at, -page()),
      LogicalKeyboardKey.pageDown => (at) => _down(at, page()),
      // In the table they stay, rather than leave the list.
      LogicalKeyboardKey.arrowLeft => (
        at,
      ) => widget.grid ? math.max(0, at - 1) : at,
      LogicalKeyboardKey.arrowRight => (
        at,
      ) => widget.grid ? math.min(last, at + 1) : at,
      _ => null,
    };
    if (go == null) return null;
    return key == LogicalKeyboardKey.end ? last : (at == null ? 0 : go(at));
  }

  /// The item [rows] under [at]. A folder has a row to itself.
  int _down(int at, int rows) {
    final columns = _columns;
    final cards = at - _folders;
    final row = cards < 0 ? at : _folders + cards ~/ columns;
    final last = _folders + (widget.pdfs.length / columns).ceil() - 1;
    final to = (row + rows).clamp(0, last);
    if (to == row) return at;
    if (to < _folders) return to;
    final column = cards < 0 ? 0 : cards % columns;
    return math.min(_folders + (to - _folders) * columns + column, _count - 1);
  }

  /// Puts the keyboard on [i] and selects it: with [extend] everything from
  /// where that began, without [select] nothing (Ctrl).
  void _moveTo(int i, {bool extend = false, bool select = true}) {
    if (extend) _anchor ??= _cursor;
    setState(() {
      _cursor = _path(i);
      _framed = true;
    });
    _reveal(i);
    if (extend) {
      _selectTo(i);
    } else if (select) {
      _pick(i);
    }
  }

  void _pick(int i, {bool toggle = false}) {
    _anchor = _path(i);
    final selection = ref.read(pdfSelectionProvider.notifier);
    // Folders can't be selected.
    if (i < _folders) return toggle ? null : selection.clear();
    final pdf = widget.pdfs[i - _folders];
    toggle ? selection.toggle(pdf) : selection.only([pdf]);
  }

  /// Selects from [_anchor] to [i], and nothing else.
  void _selectTo(int i) {
    final from = _indexIn(widget, _anchor ??= _path(i)) ?? i;
    final first = math.max(math.min(from, i), _folders) - _folders;
    final end = math.max(from, i) + 1 - _folders;
    ref
        .read(pdfSelectionProvider.notifier)
        .only(end > first ? widget.pdfs.sublist(first, end) : const []);
  }

  void _open(int i) => i < _folders
      ? widget.onOpenFolder(_path(i))
      : unawaited(openPdfAt(context, _path(i)));

  void _menuByKey() {
    final at = _at;
    if (at == null) return;
    // On what the keyboard is on, wherever it has been scrolled to.
    _reveal(at);
    _choose(at);
    final list =
        _scroll.position.context.storageContext.findRenderObject()!
            as RenderBox;
    final rect = _rect(at).translate(0, -_scroll.offset);
    _showMenu(
      at,
      list.localToGlobal(Offset(rect.left + 24, rect.center.dy)),
      byKey: true,
    );
  }

  // ---- the mouse ------------------------------------------------------------

  void _click(int i) {
    if (i < _folders) return _open(i);
    _focus.requestFocus();
    final extend = HardwareKeyboard.instance.isShiftPressed;
    if (extend) _anchor ??= _cursor;
    setState(() {
      _cursor = _path(i);
      _framed = false;
    });
    if (extend) return _selectTo(i);
    _anchor = _cursor;
    ref
        .read(pdfSelectionProvider.notifier)
        .click(widget.pdfs[i - _folders], open: () => _open(i));
  }

  void _rightClick(int i, Offset at) {
    _focus.requestFocus();
    setState(() {
      _cursor = _path(i);
      _framed = false;
    });
    _choose(i);
    _showMenu(i, at);
  }

  /// What a menu on [i] is about: all that's selected, if it's part of that,
  /// or it alone.
  void _choose(int i) {
    if (i < _folders ||
        !ref.read(pdfSelectionProvider).contains(widget.pdfs[i - _folders])) {
      _pick(i);
    }
  }

  void _showMenu(int i, Offset at, {bool byKey = false}) => unawaited(
    showMenuAt(
      context,
      at,
      widget.menu(i < _folders ? widget.folders[i] : null),
      byKey: byKey,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final cursor = _framed && _focus.hasFocus ? _at : null;
    ListItem item(int i) => (
      focused: i == cursor,
      onTap: () => _click(i),
      // A finger adds to what's selected.
      onLongPress: () {
        if (i >= _folders) _pick(i, toggle: true);
      },
      onMenu: (at) => _rightClick(i, at),
    );
    return widget.grid
        ? _keys(_grid(item))
        : PdfTable(
            folders: widget.folders,
            pdfs: widget.pdfs,
            library: widget.library,
            scroll: _scroll,
            item: item,
            keys: _keys,
          );
  }

  Widget _keys(Widget rows) => Focus(
    focusNode: _focus,
    autofocus: true,
    // A row says that it has the focus.
    includeSemantics: false,
    onFocusChange: _onFocus,
    onKeyEvent: _onKey,
    child: rows,
  );

  /// First pages, as All PDFs' grid on a phone, with subfolders above them.
  Widget _grid(ListItem Function(int i) item) => LayoutBuilder(
    builder: (context, constraints) {
      final metrics = _metrics(constraints.maxWidth);
      return CustomScrollView(
        controller: _scroll,
        slivers: [
          SliverFixedExtentList.builder(
            itemExtent: PdfTable.rowHeight(context),
            itemCount: _folders,
            itemBuilder: (context, i) =>
                FolderTableRow(folder: widget.folders[i], item: item(i)),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(
              _cardFrame,
              Tokens.space3,
              _cardFrame,
              Tokens.space4,
            ),
            sliver: SliverGrid(
              gridDelegate: metrics.delegate,
              delegate: SliverChildBuilderDelegate(
                (context, i) => PdfGridCard(
                  pdf: widget.pdfs[i],
                  document: libraryRowFor(widget.library, widget.pdfs[i]),
                  metrics: metrics,
                  item: item(_folders + i),
                ),
                childCount: widget.pdfs.length,
              ),
            ),
          ),
        ],
      );
    },
  );
}
