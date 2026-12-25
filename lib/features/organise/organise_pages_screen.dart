import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:pdfrx/pdfrx.dart';

import '../../app/own_screen.dart';
import '../../app/parts/floating_dock.dart';
import '../../app/parts/floating_panel.dart';
import '../../app/parts/grouped_row.dart';
import '../../app/readable_width.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';
import '../../core/pdf/pdf_service.dart';
import '../../core/saving/document_saver.dart';
import '../../core/saving/page_map.dart';
import '../../core/util/logger.dart';
import '../../l10n/app_localizations.dart';
import '../opening/open_document.dart';
import '../tools/floating_tool.dart';
import '../tools/page_order.dart';
import '../tools/page_tile.dart';
import '../tools/tool_bar.dart';
import '../tools/tool_sheets.dart';

/// What became of the pages once [OrganisePagesScreen] closed.
sealed class OrganiseResult {
  const OrganiseResult(this.path);

  /// Where the saved PDF is.
  final String path;
}

/// The document's own file was replaced; the reader should open it again.
class OrganiseSaved extends OrganiseResult {
  const OrganiseSaved(super.path, this.hash);

  /// The saved file's fingerprint, when the library knows it.
  final String? hash;
}

/// A new PDF was saved in Documents/PageWick; the document is as it was.
class OrganiseCopied extends OrganiseResult {
  const OrganiseCopied(super.path);
}

/// Draws page [pageNumber] of [document] turned to [rotation], filling its
/// box. A provider so widget tests, which have no PDFium, can draw a stand-in.
typedef PageThumbnail = Widget Function(
  PdfDocument document,
  int pageNumber,
  PdfPageRotation rotation,
);

final pageThumbnailProvider = Provider<PageThumbnail>(
  (ref) =>
      (document, pageNumber, rotation) => PdfPageView(
        document: document,
        pageNumber: pageNumber,
        rotationOverride: rotation,
        // Small and quick, like the page grid (PLAN.md, rule 3).
        maximumDpi: 72,
        backgroundColor: Colors.white,
      ),
);

/// One page in the new order: page [source] of the file, turned [turns]
/// quarter turns clockwise more. [id] tells copies of a page apart. The
/// same page in an earlier step of Undo is an equal slot.
@immutable
class _Slot {
  const _Slot(
    this.id,
    this.source, {
    this.turns = 0,
    this.moved = false,
    this.copy = false,
  });

  final int id;
  final int source;
  final int turns;

  /// The user moved it, so it says which page it was.
  final bool moved;

  /// Made by Duplicate.
  final bool copy;

  _Slot turned() =>
      _Slot(id, source, turns: (turns + 1) % 4, moved: moved, copy: copy);

  _Slot movedByUser() =>
      _Slot(id, source, turns: turns, moved: true, copy: copy);
}

/// Reader → ⋮ → Organise pages (PLAN.md, Phase 11): the document's pages in
/// a grid, to select (several at once), reorder, turn, duplicate and delete,
/// with Undo and Redo, then save over the file or as a copy. Changes nothing
/// until saved.
class OrganisePagesScreen extends ConsumerStatefulWidget {
  const OrganisePagesScreen({super.key, required this.document});

  final OpenedDocument document;

  @override
  ConsumerState<OrganisePagesScreen> createState() =>
      _OrganisePagesScreenState();
}

class _OrganisePagesScreenState extends ConsumerState<OrganisePagesScreen> {
  /// This screen's own copy of the file. The reader's may be turned for
  /// viewing, and its pages are what the reader shows.
  OpenedPdf? _pdf;
  bool _loadFailed = false;

  /// The pages as they are now. Never changed in place: the lists before
  /// and after each change are kept for Undo and Redo.
  late List<_Slot> _slots = [
    for (var page = 1; page <= _pageCount; page++) _Slot(page, page),
  ];
  final _past = <List<_Slot>>[];
  final _future = <List<_Slot>>[];
  late int _nextId = _pageCount + 1;

  /// The selected pages, by [_Slot.id].
  final _selected = <int>{};
  bool _saving = false;

  /// While dragging: whether this drag has been added to [_past] yet. One
  /// drag is one step of Undo, however many places it passes.
  bool _dragKept = false;

  final _scroll = ScrollController();
  ScaffoldMessengerState? _messenger;

  int get _pageCount => widget.document.pdf.pageCount;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final pdf = await ref
          .read(pdfServiceProvider)
          .open(widget.document.path, () async => widget.document.password);
      if (!mounted) {
        await pdf.document.dispose();
        return;
      }
      setState(() => _pdf = pdf);
    } catch (e, stack) {
      ref.read(loggerProvider).error(e, stack, context: 'organise');
      if (mounted) setState(() => _loadFailed = true);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _messenger = ScaffoldMessenger.of(context);
  }

  @override
  void dispose() {
    _scroll.dispose();
    _pdf?.document.dispose();
    super.dispose();
  }

  /// Whether the pages differ from the file's.
  bool get _changed {
    if (_slots.length != _pageCount) return true;
    for (var i = 0; i < _slots.length; i++) {
      if (_slots[i].source != i + 1 || _slots[i].turns != 0) return true;
    }
    return false;
  }

  /// "1 deleted, 2 rotated": what Save would do.
  String _summary(AppLocalizations l10n) {
    if (!_changed) return l10n.organiseNoChanges;
    final kept = {for (final slot in _slots) slot.source}.length;
    final rotated = _slots.where((slot) => slot.turns != 0).length;
    final moved = _slots.indexed.where((s) => _wasMoved(s.$1, s.$2)).length;
    return [
      if (kept < _pageCount) l10n.organiseDeletedCount(_pageCount - kept),
      if (rotated > 0) l10n.organiseRotatedCount(rotated),
      if (moved > 0) l10n.organiseMovedCount(moved),
      if (_slots.length > kept)
        l10n.organiseDuplicatedCount(_slots.length - kept),
    ].join(', ');
  }

  /// Moved by the user, and not put back where it was.
  bool _wasMoved(int index, _Slot slot) =>
      slot.moved && slot.source != index + 1;

  /// Makes [slots] the pages, as one step of Undo.
  void _change(List<_Slot> slots, {bool unselect = false}) => setState(() {
    _past.add(_slots);
    _future.clear();
    _slots = slots;
    if (unselect) _selected.clear();
  });

  void _undo() => setState(() {
    _future.add(_slots);
    _slots = _past.removeLast();
    _selected.clear();
  });

  void _redo() => setState(() {
    _past.add(_slots);
    _slots = _future.removeLast();
    _selected.clear();
  });

  void _select(int id) => setState(() {
    if (!_selected.remove(id)) _selected.add(id);
  });

  void _selectAll() =>
      setState(() => _selected.addAll([for (final slot in _slots) slot.id]));

  void _unselect() => setState(_selected.clear);

  bool _isSelected(_Slot slot) => _selected.contains(slot.id);

  void _rotate() => _change([
    for (final slot in _slots) _isSelected(slot) ? slot.turned() : slot,
  ]);

  /// [slots] with the pages in [group] marked as moved.
  List<_Slot> _marked(List<_Slot> slots, Set<_Slot> group) => [
    for (final slot in slots) group.contains(slot) ? slot.movedByUser() : slot,
  ];

  Future<void> _move() async {
    final after = await askWhereToMove(
      context,
      count: _selected.length,
      pageCount: _slots.length,
    );
    if (after == null || !mounted) return;
    final group = _slots.where(_isSelected).toSet();
    _change(_marked(movedAfter(_slots, group, after), group), unselect: true);
  }

  /// While dragging page [id] over page [over]: it takes that page's place,
  /// along with the selected pages.
  void _dragOver(int id, int over) {
    final group = {
      for (final slot in _slots)
        if (slot.id == id || _isSelected(slot)) slot,
    };
    final dragged = _slots.where((slot) => slot.id == id).firstOrNull;
    final target = _slots.where((slot) => slot.id == over).firstOrNull;
    if (dragged == null || target == null || group.contains(target)) return;
    final moved = movedOver(
      _slots,
      group: group,
      dragged: dragged,
      over: target,
    );
    setState(() {
      if (!_dragKept) {
        _past.add(_slots);
        _future.clear();
        _dragKept = true;
      }
      _slots = _marked(moved, group);
    });
  }

  /// Puts a copy of each selected page right after it.
  void _duplicate() => _change([
    for (final slot in _slots) ...[
      slot,
      if (_isSelected(slot))
        _Slot(_nextId++, slot.source, turns: slot.turns, copy: true),
    ],
  ], unselect: true);

  void _delete() => _change([
    for (final slot in _slots)
      if (!_isSelected(slot)) slot,
  ], unselect: true);

  /// Back: first lets go of the selected pages, then asks before throwing
  /// away changes.
  Future<void> _back() async {
    if (_saving) return;
    if (_selected.isNotEmpty) {
      _unselect();
      return;
    }
    final l10n = AppLocalizations.of(context);
    final navigator = Navigator.of(context);
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.organiseDiscardTitle),
        content: Text(l10n.organiseDiscardBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.newPdfDiscard),
          ),
        ],
      ),
    );
    if (discard == true && mounted) navigator.pop();
  }

  /// Saves over the file, or with [copy] as a new PDF in Documents/PageWick.
  Future<void> _save({required bool copy}) async {
    final l10n = AppLocalizations.of(context);
    final screen = ModalRoute.of(context)!;
    final saver = ref.read(documentSaverProvider);
    final pdf = ref.read(pdfServiceProvider);
    final document = widget.document;
    final pages = PageMap([for (final slot in _slots) slot.source]);
    final arranged = [
      for (final slot in _slots)
        ArrangedPage(slot.source, quarterTurns: slot.turns),
    ];
    Future<void> write(String path) => pdf.writeArranged(
      document.path,
      path,
      arranged,
      password: document.password,
    );

    setState(() {
      _saving = true;
      _selected.clear();
    });
    try {
      final SavedFile saved;
      if (copy) {
        saved = await saver.saveCopy(
          name:
              '${p.basenameWithoutExtension(document.displayName)}'
              ' (${l10n.organiseCopySuffix}).pdf',
          oldHash: document.hash,
          pages: pages,
          write: write,
          password: document.password,
        );
      } else {
        saved = await saver.replace(
          path: document.path,
          oldHash: document.hash,
          pages: pages,
          write: write,
          password: document.password,
        );
      }
      screen.close(
        copy
            ? OrganiseCopied(saved.path)
            : OrganiseSaved(saved.path, saved.hash),
      );
    } on SaveFailed catch (e, stack) {
      ref.read(loggerProvider).error(e, stack, context: 'organise save');
      if (!mounted) return;
      setState(() => _saving = false);
      _messenger?.showSnackBar(
        SnackBar(
          content: Text(switch (e.failure) {
            SaveFailure.noAccess => l10n.saveFailedNoAccess,
            SaveFailure.noSpace => l10n.saveFailedNoSpace,
            SaveFailure.verifyFailed || SaveFailure.io => l10n.saveFailed,
          }),
        ),
      );
    } catch (e, stack) {
      ref.read(loggerProvider).error(e, stack, context: 'organise save');
      if (!mounted) return;
      setState(() => _saving = false);
      _messenger?.showSnackBar(SnackBar(content: Text(l10n.saveFailed)));
    }
  }

  /// Where bars float Save asks which way, in a panel over the dock.
  Future<void> _askSave() async {
    final l10n = AppLocalizations.of(context);
    final copy = await showAboveDock<bool>(
      context,
      builder: (context) => Padding(
        padding: const EdgeInsets.fromLTRB(
          Tokens.space3,
          Tokens.space4,
          Tokens.space3,
          Tokens.space3,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Tokens.space3,
                0,
                Tokens.space3,
                Tokens.space3,
              ),
              child: Semantics(
                namesRoute: true,
                child: Text(
                  _summary(l10n),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ),
            for (final (i, (icon, title, detail)) in [
              (Icons.save_outlined, l10n.organiseSave, l10n.organiseSaveDetail),
              (
                Icons.file_copy_outlined,
                l10n.organiseSaveCopy,
                l10n.splitWhere,
              ),
            ].indexed)
              GroupedRow(
                index: i,
                count: 2,
                child: ListTile(
                  leading: Icon(icon),
                  title: Text(title),
                  subtitle: Text(detail),
                  onTap: () => Navigator.of(context).pop(i == 1),
                ),
              ),
          ],
        ),
      ),
    );
    if (copy != null && mounted) await _save(copy: copy);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final count = _slots.length;
    final changed = _changed;
    final floating = PageWickDecor.of(context).floatingBars;
    final steps = [
      IconButton(
        icon: const Icon(Icons.undo),
        tooltip: l10n.undo,
        onPressed: _past.isEmpty || _saving ? null : _undo,
      ),
      IconButton(
        icon: const Icon(Icons.redo),
        tooltip: l10n.redo,
        onPressed: _future.isEmpty || _saving ? null : _redo,
      ),
      IconButton(
        icon: const Icon(Icons.select_all),
        tooltip: l10n.toolsSelectAll,
        onPressed: _pdf == null || _saving || _selected.length == count
            ? null
            : _selectAll,
      ),
    ];
    final tools = [
      BarAction(
        icon: Icons.rotate_right,
        label: l10n.newPdfRotate,
        onTap: _rotate,
      ),
      BarAction(
        icon: Icons.low_priority,
        label: l10n.allPdfsMove,
        onTap: _move,
      ),
      BarAction(
        icon: Icons.content_copy_outlined,
        label: l10n.organiseDuplicate,
        onTap: _duplicate,
      ),
      BarAction(
        icon: Icons.delete_outline,
        label: l10n.organiseDelete,
        disabledReason: _selected.length == count ? l10n.toolsNeedsPage : null,
        onTap: _delete,
      ),
    ];
    return PopScope(
      canPop: _selected.isEmpty && !changed && !_saving,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        extendBody: floating,
        appBar: floating
            ? floatingToolTop(
                context,
                title: l10n.organiseTitle,
                selected: _selected.length,
                onStop: _unselect,
                actions: steps,
              )
            : AppBar(
                toolbarHeight: ToolTitle.height(context),
                title: ToolTitle(
                  title: l10n.organiseTitle,
                  subtitle: widget.document.displayName,
                ),
                actions: steps,
              ),
        body: _body(l10n),
        bottomNavigationBar: _pdf == null
            ? null
            : _saving
            ? ToolBarProgress(label: l10n.organiseSaving)
            : floating
            ? FloatingDock(
                label: l10n.pageToolsLabel,
                tools: dockTools(
                  tools,
                  offReason: _selected.isEmpty
                      ? l10n.pageToolsSelectFirst
                      : null,
                ),
                button: MainButton(
                  icon: Icons.save_outlined,
                  label: l10n.organiseSave,
                  name: MainButtonName.under,
                  onPressed: changed ? _askSave : null,
                ),
              )
            : _selected.isEmpty
            ? ToolBar(
                title: l10n.newPdfPageCount(count),
                detail: _summary(l10n),
                actions: [
                  ToolBarButton(
                    label: l10n.organiseSaveCopy,
                    main: false,
                    onPressed: changed ? () => _save(copy: true) : null,
                  ),
                  ToolBarButton(
                    label: l10n.organiseSave,
                    onPressed: changed ? () => _save(copy: false) : null,
                  ),
                ],
              )
            : SelectionActionsBar(
                count: _selected.length,
                onStop: _unselect,
                tall: true,
                actions: tools,
              ),
      ),
    );
  }

  Widget _body(AppLocalizations l10n) {
    if (_loadFailed) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(Tokens.space6),
          child: Text(l10n.organiseCantOpen, textAlign: TextAlign.center),
        ),
      );
    }
    final pdf = _pdf;
    if (pdf == null) return const Center(child: CircularProgressIndicator());
    final count = _slots.length;
    final thumbnail = ref.watch(pageThumbnailProvider);
    return AbsorbPointer(
      absorbing: _saving,
      child: CustomScrollView(
        controller: _scroll,
        slivers: [
          if (PageWickDecor.of(context).floatingBars)
            SliverPadding(
              padding: readableInsets(
                context,
                const EdgeInsets.fromLTRB(
                  Tokens.space4,
                  Tokens.space2,
                  Tokens.space4,
                  Tokens.space2,
                ),
              ),
              sliver: SliverToBoxAdapter(
                child: ToolHeader(
                  title: l10n.organiseTitle,
                  subtitle: _changed
                      ? '${l10n.newPdfPageCount(count)}: ${_summary(l10n)}'
                      : l10n.extractSubtitle(
                          widget.document.displayName,
                          count,
                        ),
                ),
              ),
            ),
          SliverPadding(
            padding: readableInsets(
              context,
              const EdgeInsets.symmetric(horizontal: Tokens.space4),
            ),
            sliver: SliverToBoxAdapter(
              child: Text(
                l10n.organiseHint,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ),
          SliverPadding(
            padding: readableInsets(
              context,
              const EdgeInsets.all(Tokens.space4),
            ),
            sliver: SliverGrid.builder(
              gridDelegate: PageGridDelegate(context),
              itemCount: count,
              // Pages keep their tile (and its rendered preview) as they
              // move, and a page being dragged keeps its drag.
              findChildIndexCallback: (key) {
                final i = _slots.indexWhere((s) => ValueKey(s.id) == key);
                return i < 0 ? null : i;
              },
              itemBuilder: (context, index) {
                final slot = _slots[index];
                final page = pdf.document.pages[slot.source - 1];
                final rotation = PdfPageRotation
                    .values[(page.rotation.index + slot.turns) % 4];
                final selected = _isSelected(slot);
                final moved = _wasMoved(index, slot);
                return PageTile<int>(
                  key: ValueKey(slot.id),
                  id: slot.id,
                  page: PageSheet(
                    aspectRatio: slot.turns.isOdd
                        ? page.height / page.width
                        : page.width / page.height,
                    selected: selected,
                    child: thumbnail(pdf.document, slot.source, rotation),
                  ),
                  number: index + 1,
                  pageCount: count,
                  selected: selected,
                  note: moved
                      ? l10n.organiseWas(slot.source)
                      : slot.copy
                      ? l10n.organiseCopy
                      : null,
                  noteLabel: moved
                      ? l10n.organiseWasLabel(slot.source)
                      : slot.copy
                      ? l10n.organiseCopy
                      : null,
                  dragged: _selected.length + (selected ? 0 : 1),
                  onTap: () => _select(slot.id),
                  onDragStarted: () => _dragKept = false,
                  onDragOver: (dragged) => _dragOver(dragged, slot.id),
                );
              },
            ),
          ),
          const SliverDockSpace(),
        ],
      ),
    );
  }
}
