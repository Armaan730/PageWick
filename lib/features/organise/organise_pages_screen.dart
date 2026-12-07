import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:pdfrx/pdfrx.dart';

import '../../app/readable_width.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';
import '../../app/tool_row.dart';
import '../../core/pdf/pdf_service.dart';
import '../../core/saving/document_saver.dart';
import '../../core/saving/page_map.dart';
import '../../core/util/logger.dart';
import '../../l10n/app_localizations.dart';
import '../opening/open_document.dart';
import '../thumbnails/thumbnails_screen.dart' show ThumbnailGrid;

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
/// quarter turns clockwise more. [id] tells copies of a page apart.
@immutable
class _Slot {
  const _Slot(this.id, this.source, [this.turns = 0]);

  final int id;
  final int source;
  final int turns;

  _Slot turned() => _Slot(id, source, (turns + 1) % 4);
}

/// Reader → ⋮ → Organise pages (PLAN.md, Phase 11): the document's pages in
/// a grid, to reorder, turn, duplicate and delete, then save over the file
/// or as a copy. Changes nothing until saved.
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

  late final List<_Slot> _slots = [
    for (var page = 1; page <= widget.document.pdf.pageCount; page++)
      _Slot(page, page),
  ];
  late int _nextId = _slots.length + 1;

  /// The page whose tools show in the bottom bar, by [_Slot.id].
  int? _selected;
  bool _saving = false;

  final _scroll = ScrollController();
  ScaffoldMessengerState? _messenger;

  /// True once "Page deleted" has been shown, so it's taken away on leaving.
  bool _deletedMessage = false;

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
    // "Page deleted" and its Undo mean nothing once the screen is gone.
    final messenger = _messenger;
    if (_deletedMessage && messenger != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (messenger.mounted) messenger.hideCurrentSnackBar();
      });
    }
    _scroll.dispose();
    _pdf?.document.dispose();
    super.dispose();
  }

  /// Whether the pages differ from the file's.
  bool get _changed {
    if (_slots.length != widget.document.pdf.pageCount) return true;
    for (var i = 0; i < _slots.length; i++) {
      if (_slots[i].source != i + 1 || _slots[i].turns != 0) return true;
    }
    return false;
  }

  int get _selectedIndex => _slots.indexWhere((s) => s.id == _selected);

  void _select(int id) =>
      setState(() => _selected = _selected == id ? null : id);

  void _rotate() {
    final i = _selectedIndex;
    setState(() => _slots[i] = _slots[i].turned());
  }

  /// Moves the selected page [by] places (-1 earlier, 1 later).
  void _step(int by) {
    final i = _selectedIndex;
    setState(() => _slots.insert(i + by, _slots.removeAt(i)));
  }

  /// While dragging page [id] over page [over]: it takes that page's place.
  void _moveTo(int id, int over) {
    final from = _slots.indexWhere((s) => s.id == id);
    final to = _slots.indexWhere((s) => s.id == over);
    if (from < 0 || to < 0 || from == to) return;
    setState(() => _slots.insert(to, _slots.removeAt(from)));
  }

  /// Puts a copy of the selected page right after it.
  void _duplicate() {
    final i = _selectedIndex;
    final slot = _slots[i];
    setState(
      () => _slots.insert(i + 1, _Slot(_nextId++, slot.source, slot.turns)),
    );
  }

  void _delete() {
    final l10n = AppLocalizations.of(context);
    final i = _selectedIndex;
    final slot = _slots[i];
    setState(() {
      _slots.removeAt(i);
      _selected = null;
    });
    _deletedMessage = true;
    _messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(l10n.organisePageDeleted),
          action: SnackBarAction(
            label: l10n.undo,
            onPressed: () {
              if (!mounted) return;
              setState(() => _slots.insert(math.min(i, _slots.length), slot));
            },
          ),
        ),
      );
  }

  /// Back: first lets go of the selected page, then asks before throwing
  /// away changes.
  Future<void> _back() async {
    if (_saving) return;
    if (_selected != null) {
      setState(() => _selected = null);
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
    final navigator = Navigator.of(context);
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
      _selected = null;
    });
    _messenger?.hideCurrentSnackBar(); // an Undo can't apply any more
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
      navigator.pop(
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

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final count = _slots.length;
    final selected = _selectedIndex;
    final changed = _changed;
    return PopScope(
      canPop: _selected == null && !changed && !_saving,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        appBar: AppBar(title: Text(l10n.organiseTitle)),
        body: _body(l10n),
        // Padding, not ReadableWidth: its Center would fill the whole height.
        bottomNavigationBar: _pdf == null
            ? null
            : SafeArea(
                child: Padding(
                  padding: readableInsets(
                    context,
                    const EdgeInsets.symmetric(
                      horizontal: Tokens.space4,
                      vertical: Tokens.space3,
                    ),
                  ),
                  child: _saving
                      ? Row(
                          children: [
                            const SizedBox.square(
                              dimension: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                            const SizedBox(width: Tokens.space3),
                            Text(l10n.organiseSaving),
                          ],
                        )
                      : selected < 0
                      ? Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                onPressed: changed
                                    ? () => _save(copy: true)
                                    : null,
                                child: Text(l10n.organiseSaveCopy),
                              ),
                            ),
                            const SizedBox(width: Tokens.space3),
                            Expanded(
                              child: FilledButton(
                                onPressed: changed
                                    ? () => _save(copy: false)
                                    : null,
                                child: Text(l10n.organiseSave),
                              ),
                            ),
                          ],
                        )
                      : ToolRow(
                          label: l10n.newPdfPageNumber(selected + 1),
                          tools: [
                            IconButton(
                              icon: const Icon(Icons.rotate_right),
                              tooltip: l10n.newPdfRotate,
                              onPressed: _rotate,
                            ),
                            IconButton(
                              icon: const Icon(Icons.arrow_back),
                              tooltip: l10n.newPdfMoveEarlier,
                              onPressed: selected > 0 ? () => _step(-1) : null,
                            ),
                            IconButton(
                              icon: const Icon(Icons.arrow_forward),
                              tooltip: l10n.newPdfMoveLater,
                              onPressed: selected < count - 1
                                  ? () => _step(1)
                                  : null,
                            ),
                            IconButton(
                              icon: const Icon(Icons.content_copy_outlined),
                              tooltip: l10n.organiseDuplicate,
                              onPressed: _duplicate,
                            ),
                            IconButton(
                              icon: const Icon(Icons.delete_outline),
                              tooltip: l10n.organiseDelete,
                              // A PDF needs at least one page.
                              onPressed: count > 1 ? _delete : null,
                            ),
                            IconButton(
                              icon: const Icon(Icons.check),
                              tooltip: l10n.selectionDone,
                              onPressed: () => setState(() => _selected = null),
                            ),
                          ],
                        ),
                ),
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
      child: LayoutBuilder(
        builder: (context, constraints) => CustomScrollView(
          controller: _scroll,
          slivers: [
            SliverPadding(
              padding: readableInsets(
                context,
                const EdgeInsets.fromLTRB(
                  Tokens.space4,
                  Tokens.space3,
                  Tokens.space4,
                  0,
                ),
              ),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.newPdfPageCount(count),
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: Tokens.space1),
                    Text(
                      l10n.organiseHint,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ),
            SliverPadding(
              padding: readableInsets(
                context,
                const EdgeInsets.all(ThumbnailGrid.padding),
              ),
              sliver: SliverGrid.builder(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: ThumbnailGrid.columnsFor(
                    constraints.maxWidth.clamp(0, Tokens.readableWidth),
                  ),
                  mainAxisSpacing: ThumbnailGrid.spacing,
                  crossAxisSpacing: ThumbnailGrid.spacing,
                  childAspectRatio: ThumbnailGrid.tileAspectRatio,
                ),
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
                  final sideways = slot.turns.isOdd;
                  return _PageTile(
                    key: ValueKey(slot.id),
                    id: slot.id,
                    aspectRatio: sideways
                        ? page.height / page.width
                        : page.width / page.height,
                    preview: thumbnail(pdf.document, slot.source, rotation),
                    number: index + 1,
                    pageCount: count,
                    selected: slot.id == _selected,
                    onTap: () => _select(slot.id),
                    onDragOver: (dragged) => _moveTo(dragged, slot.id),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One page, shaped like the page it will be, with its new number
/// underneath. Tap to select it; hold to drag it to another place.
class _PageTile extends StatelessWidget {
  const _PageTile({
    super.key,
    required this.id,
    required this.aspectRatio,
    required this.preview,
    required this.number,
    required this.pageCount,
    required this.selected,
    required this.onTap,
    required this.onDragOver,
  });

  final int id;
  final double aspectRatio;
  final Widget preview;
  final int number;
  final int pageCount;
  final bool selected;
  final VoidCallback onTap;

  /// Another page, by id, is being dragged over this one.
  final void Function(int dragged) onDragOver;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colours = Theme.of(context).colorScheme;
    final decor = PageWickDecor.of(context);
    final labels = Theme.of(context).textTheme.labelMedium!.copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
      color: selected ? colours.primary : null,
      fontWeight: selected ? FontWeight.w700 : null,
    );
    final page = Center(
      child: AspectRatio(
        aspectRatio: aspectRatio,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: Colors.white,
            boxShadow: [?decor.pageShadow],
          ),
          position: DecorationPosition.background,
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: selected
                  ? Border.all(color: colours.primary, width: 3)
                  : Border.all(color: decor.thumbnailBorder, width: 0.5),
            ),
            position: DecorationPosition.foreground,
            child: preview,
          ),
        ),
      ),
    );
    return LayoutBuilder(
      builder: (context, box) => DragTarget<int>(
        onWillAcceptWithDetails: (details) {
          if (details.data != id) onDragOver(details.data);
          return true;
        },
        builder: (context, _, _) => LongPressDraggable<int>(
          data: id,
          // The page lifted under the finger, at its size in the grid.
          feedback: SizedBox(
            width: box.maxWidth,
            height: box.maxHeight * 0.85,
            child: Opacity(opacity: 0.9, child: page),
          ),
          childWhenDragging: Opacity(
            opacity: 0.3,
            child: Column(
              children: [
                Expanded(child: page),
                const SizedBox(height: Tokens.space1),
                Text('$number', style: labels),
              ],
            ),
          ),
          // One TalkBack stop per page: "Page 3 of 5", selected or not.
          child: MergeSemantics(
            child: Semantics(
              selected: selected,
              child: InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(Tokens.space1),
                child: Column(
                  children: [
                    Expanded(child: page),
                    const SizedBox(height: Tokens.space1),
                    Text(
                      '$number',
                      semanticsLabel: l10n.pageOfCount(number, pageCount),
                      style: labels,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
