import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../app/own_screen.dart';
import '../../app/parts/floating_dock.dart';
import '../../app/parts/grouped_row.dart';
import '../../app/readable_width.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';
import '../../core/pdf/pdf_service.dart';
import '../../core/platform/document_source.dart';
import '../../core/saving/document_saver.dart';
import '../../core/storage/app_storage.dart';
import '../../core/util/logger.dart';
import '../../l10n/app_localizations.dart';
import '../opening/open_document.dart';
import '../opening/open_document_screen.dart';
import '../opening/password_dialog.dart';
import '../tools/dashed_page.dart';
import '../tools/floating_tool.dart';
import '../tools/tool_bar.dart';
import '../tools/tool_sheets.dart';
import 'add_pdfs_sheet.dart';

/// "Combined 2026-12-07 11.30.pdf". Not translated, like New PDF's names.
String combinedPdfName(DateTime time) =>
    'Combined ${DateFormat('yyyy-MM-dd HH.mm').format(time)}.pdf';

/// One PDF to combine.
@immutable
class CombineItem {
  const CombineItem({
    required this.id,
    required this.path,
    required this.name,
    required this.pageCount,
    this.password,
    this.ownCopy = false,
    this.firstPage,
  });

  /// Tells two items of the same file apart.
  final int id;
  final String path;
  final String name;
  final int pageCount;
  final String? password;

  /// A copy PageWick made of a picked file, deleted when the screen goes.
  final bool ownCopy;

  /// A picture of its first page (PNG), drawn while it was open.
  final Uint8List? firstPage;

  CombineItem withFirstPage(Uint8List? picture) => CombineItem(
    id: id,
    path: path,
    name: name,
    pageCount: pageCount,
    password: password,
    ownCopy: ownCopy,
    firstPage: picture,
  );
}

/// Home → New PDF → Combine PDFs, or reader → ⋮ → Combine with other PDFs
/// (PLAN.md, Phase 11): PDFs in a list to put in order, each saying which
/// pages it becomes, then one new PDF with all their pages, saved in
/// Documents/PageWick and opened.
class CombineScreen extends ConsumerStatefulWidget {
  const CombineScreen({super.key, this.first, this.paths = const []});

  /// The document it was started from, first in the list.
  final OpenedDocument? first;

  /// PDFs on the phone to start with, in this order (chosen in All PDFs).
  final List<String> paths;

  @override
  ConsumerState<CombineScreen> createState() => _CombineScreenState();
}

class _CombineScreenState extends ConsumerState<CombineScreen> {
  late final List<CombineItem> _items = [
    if (widget.first case final first?)
      CombineItem(
        id: 0,
        path: first.path,
        name: first.displayName,
        pageCount: first.pdf.pageCount,
        password: first.password,
      ),
  ];
  int _nextId = 1;

  /// The PDFs it started with, by id, in order.
  late final _startedWith = [for (final item in _items) item.id];

  /// The new PDF's name; tapped in the bar to change it.
  late String _name = combinedPdfName(DateTime.now());
  bool _renamed = false;
  bool _adding = false;
  bool _saving = false;

  /// Every copy made, removed ones included, so all are deleted at the end.
  final _copies = <String>{};

  @override
  void dispose() {
    for (final path in _copies) {
      File(path).delete().ignore();
    }
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _drawFirst();
    if (widget.paths.isNotEmpty) {
      // After the first frame: a locked PDF asks for its password.
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _addPaths(widget.paths, starting: true),
      );
    }
  }

  /// The open document's first page, from a copy of our own: the reader's
  /// may be turned for viewing.
  Future<void> _drawFirst() async {
    final first = widget.first;
    if (first == null) return;
    final pdf = ref.read(pdfServiceProvider);
    try {
      final opened = await pdf.open(first.path, () => first.password);
      final Uint8List? picture;
      try {
        picture = await pdf.renderThumbnailPng(opened.document);
      } finally {
        await opened.document.dispose();
      }
      if (!mounted) return;
      final index = _items.indexWhere((item) => item.id == 0);
      if (index < 0) return; // removed meanwhile
      setState(() => _items[index] = _items[index].withFirstPage(picture));
    } catch (e, stack) {
      // Only its picture is missing.
      if (mounted) {
        ref.read(loggerProvider).error(e, stack, context: 'combine: picture');
      }
    }
  }

  /// Whether Back should ask first: the user has added, removed or moved a
  /// PDF, or named the new one.
  bool get _edited =>
      _renamed ||
      !listEquals([for (final item in _items) item.id], _startedWith);

  /// Add PDFs: ticked in a sheet, or one from Android's file picker.
  Future<void> _add() async {
    final chosen = await askPdfsToAdd(context);
    if (!mounted) return;
    switch (chosen) {
      case AddPaths(:final paths):
        await _addPaths(paths);
      case BrowseForPdf():
        await _browse();
      case null:
    }
  }

  /// Adds [paths], one at a time. They're the user's own files, read where
  /// they are, so no copies. [starting]: the ones the screen opened with.
  Future<void> _addPaths(List<String> paths, {bool starting = false}) async {
    setState(() => _adding = true);
    try {
      for (final path in paths) {
        if (!mounted) return;
        final item = await _open(path, id: _nextId++, ownCopy: false);
        if (item == null || !mounted) continue;
        if (starting) _startedWith.add(item.id);
        setState(() => _items.add(item));
      }
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  /// Opens [path] for its page count, asking for a password if it's
  /// locked. Null when the user cancels the password, or the PDF can't be
  /// read (said in a snackbar).
  Future<CombineItem?> _open(
    String path, {
    required int id,
    required bool ownCopy,
    String? name,
  }) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final pdf = ref.read(pdfServiceProvider);
    final fileName = name ?? p.basename(path);
    String? password;
    var attempts = 0;
    try {
      final opened = await pdf.open(path, () async {
        if (!mounted) return null;
        return password = await showPasswordDialog(
          context,
          fileName: fileName,
          wrongPassword: attempts++ > 0,
        );
      });
      Uint8List? firstPage;
      try {
        firstPage = await pdf.renderThumbnailPng(opened.document);
      } catch (e, stack) {
        // Only its picture is missing: it can still be combined.
        ref.read(loggerProvider).error(e, stack, context: 'combine: picture');
      } finally {
        await opened.document.dispose();
      }
      return CombineItem(
        id: id,
        path: path,
        name: fileName,
        pageCount: opened.pageCount,
        password: opened.isEncrypted ? password : null,
        ownCopy: ownCopy,
        firstPage: firstPage,
      );
    } on PasswordCancelled {
      // They chose not to add it.
      return null;
    } catch (e, stack) {
      ref.read(loggerProvider).error(e, stack, context: 'combine: add');
      messenger.showSnackBar(SnackBar(content: Text(l10n.combineAddFailed)));
      return null;
    }
  }

  /// Adds a PDF from Android's file picker, where cloud drives are too.
  Future<void> _browse() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final source = ref.read(documentSourceProvider);
    final logger = ref.read(loggerProvider);
    setState(() => _adding = true);
    String? copy;
    try {
      final picked = await source.pickFile(
        mimeTypes: const ['application/pdf'],
      );
      if (picked == null || !mounted) return;
      // The picker keeps only its latest file, so keep our own copy.
      final dir = Directory(
        p.join(ref.read(appStorageDirProvider).path, 'combine'),
      );
      await dir.create(recursive: true);
      final id = _nextId++;
      copy = p.join(dir.path, '$id-${p.basename(picked)}');
      await File(picked).copy(copy);
      _copies.add(copy);
      final item = await _open(
        copy,
        id: id,
        ownCopy: true,
        name: p.basename(picked),
      );
      if (item != null && mounted) setState(() => _items.add(item));
    } catch (e, stack) {
      logger.error(e, stack, context: 'combine: add');
      messenger.showSnackBar(SnackBar(content: Text(l10n.combineAddFailed)));
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  void _remove(CombineItem item) => setState(() => _items.remove(item));

  Future<void> _rename() async {
    final name = await askPdfName(context, _name);
    if (name == null || name == _name || !mounted) return;
    setState(() {
      _name = name;
      _renamed = true;
    });
  }

  Future<void> _combine() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final screen = ModalRoute.of(context)!;
    final saver = ref.read(documentSaverProvider);
    final pdf = ref.read(pdfServiceProvider);
    final items = List.of(_items);
    setState(() => _saving = true);
    try {
      final path = await saver.saveNew(
        name: _name,
        pageCount: items.fold(0, (sum, item) => sum + item.pageCount),
        write: (path) => pdf.writeCombined(path, [
          for (final item in items)
            PdfSource(item.path, password: item.password),
        ]),
      );
      // The new PDF takes this screen's place.
      screen.replaceWith(
        MaterialPageRoute<void>(
          builder: (_) => OpenDocumentScreen(request: OpenPath(path)),
        ),
      );
    } catch (e, stack) {
      ref.read(loggerProvider).error(e, stack, context: 'combine');
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            e is SaveFailed && e.failure == SaveFailure.noSpace
                ? l10n.saveFailedNoSpace
                : l10n.combineFailed,
          ),
        ),
      );
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _back() async {
    if (_saving) return;
    final l10n = AppLocalizations.of(context);
    final navigator = Navigator.of(context);
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.combineDiscardTitle),
        content: Text(l10n.combineDiscardBody),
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

  /// A row of the list, on a card where bars float.
  Widget _inGroup(int index, Widget row) =>
      PageWickDecor.of(context).floatingBars
      ? GroupedRow(index: index, count: _items.length, child: row)
      : row;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final pages = _items.fold(0, (sum, item) => sum + item.pageCount);
    final protected = _items.any((item) => item.password != null);
    final soft = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final floating = PageWickDecor.of(context).floatingBars;
    final sides = floating
        ? const EdgeInsets.symmetric(horizontal: Tokens.space4)
        : EdgeInsets.zero;
    final summary = _items.isEmpty
        ? l10n.combineSubtitleEmpty
        : l10n.combineSummary(_items.length, pages);
    // Each PDF's first page in the new one.
    final starts = <int>[];
    var next = 1;
    for (final item in _items) {
      starts.add(next);
      next += item.pageCount;
    }
    return PopScope(
      canPop: !_edited && !_saving,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        extendBody: floating,
        appBar: floating
            ? floatingToolTop(context, title: l10n.combineTitle)
            : AppBar(
                toolbarHeight: ToolTitle.height(context),
                title: ToolTitle(title: l10n.combineTitle, subtitle: summary),
              ),
        body: AbsorbPointer(
          absorbing: _saving,
          child: CustomScrollView(
            slivers: [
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
                sliver: SliverList.list(
                  children: [
                    if (floating) ...[
                      ToolHeader(title: l10n.combineTitle, subtitle: summary),
                      const SizedBox(height: Tokens.space4),
                      if (_items.length > 1) ...[
                        ToolNameCard(name: _name, onTap: _rename),
                        const SizedBox(height: Tokens.space4),
                      ],
                    ],
                    Text(
                      _items.length < 2
                          ? l10n.combineEmpty
                          : l10n.combineOrderHint,
                      style: soft,
                    ),
                  ],
                ),
              ),
              SliverPadding(
                padding: readableInsets(context, sides),
                sliver: SliverReorderableList(
                  itemCount: _items.length,
                  // Lifted off the list, so it doesn't run into the others.
                  proxyDecorator: (child, _, _) => Material(
                    color: theme.colorScheme.surfaceContainerHigh,
                    elevation: 3,
                    borderRadius: floating ? BorderRadius.circular(28) : null,
                    child: child,
                  ),
                  onReorderItem: (from, to) =>
                      setState(() => _items.insert(to, _items.removeAt(from))),
                  itemBuilder: (context, index) => Material(
                    key: ValueKey(_items[index].id),
                    type: MaterialType.transparency,
                    // Held anywhere, or by its handle without waiting.
                    child: ReorderableDelayedDragStartListener(
                      index: index,
                      child: _inGroup(
                        index,
                        CombineRow(
                          item: _items[index],
                          index: index,
                          start: starts[index],
                          onRemove: () => _remove(_items[index]),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              SliverPadding(
                padding: readableInsets(context, EdgeInsets.zero),
                sliver: SliverList.list(
                  children: [
                    if (!floating) _AddRow(busy: _adding, onTap: _add),
                    if (protected)
                      Padding(
                        padding: const EdgeInsets.all(Tokens.space4),
                        child: Row(
                          children: [
                            Icon(
                              Icons.lock_outline,
                              size: 18,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: Tokens.space3),
                            Expanded(
                              child: Text(l10n.combineNoPassword, style: soft),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              const SliverDockSpace(),
            ],
          ),
        ),
        bottomNavigationBar: _saving
            ? ToolBarProgress(label: l10n.combineSaving)
            : floating
            ? FloatingDock(
                label: l10n.combineTitle,
                tools: [
                  DockTool(
                    icon: _adding
                        ? const SizedBox.square(
                            dimension: 24,
                            child: Padding(
                              padding: EdgeInsets.all(3),
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          )
                        : const Icon(Icons.note_add_outlined),
                    label: l10n.combineAddPdfs,
                    // What to do next, until there are two.
                    first: _items.length < 2,
                    roomy: true,
                    onPressed: _adding ? null : _add,
                  ),
                ],
                button: MainButton(
                  icon: Icons.library_add_outlined,
                  label: l10n.combineAction,
                  name: MainButtonName.under,
                  onPressed: _items.length < 2 || _adding ? null : _combine,
                ),
              )
            : ToolBar(
                title: switch (_items.length) {
                  0 => l10n.combineNothing,
                  1 => l10n.combineOneMore,
                  _ => _name,
                },
                detail: _items.length < 2
                    ? l10n.combineStay
                    : l10n.pagesWhere(pages),
                onEditTitle: _items.length < 2 ? null : _rename,
                actions: [
                  ToolBarButton(
                    label: l10n.combineAction,
                    onPressed: _items.length < 2 || _adding ? null : _combine,
                  ),
                ],
              ),
      ),
    );
  }
}

/// How big the first pages in the list are.
const _pageSize = Size(46, 65);

/// A PDF in the list: its handle, first page, name, and the pages it
/// becomes, from [start].
class CombineRow extends StatelessWidget {
  const CombineRow({
    super.key,
    required this.item,
    required this.index,
    required this.start,
    required this.onRemove,
  });

  final CombineItem item;
  final int index;
  final int start;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final decor = PageWickDecor.of(context);
    final soft = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final radius = BorderRadius.circular(
      decor.floatingBars ? decor.thumbnailRadius : 0,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Tokens.space2),
      child: Row(
        children: [
          ReorderableDragStartListener(
            index: index,
            child: Tooltip(
              message: l10n.combineDragHandle,
              child: SizedBox.square(
                dimension: 48,
                child: Icon(
                  Icons.drag_indicator,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
          Container(
            width: _pageSize.width,
            height: _pageSize.height,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: radius,
            ),
            foregroundDecoration: BoxDecoration(
              borderRadius: radius,
              border: Border.all(color: decor.thumbnailBorder),
            ),
            child: switch (item.firstPage) {
              final picture? => Image.memory(
                picture,
                fit: BoxFit.cover,
                alignment: Alignment.topCenter,
                excludeFromSemantics: true,
                errorBuilder: (_, _, _) => const SizedBox.expand(),
              ),
              null => null,
            },
          ),
          const SizedBox(width: Tokens.space4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        item.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: decor.documentTitle,
                      ),
                    ),
                    if (item.password != null) ...[
                      const SizedBox(width: 6),
                      Icon(
                        Icons.lock_outline,
                        size: 16,
                        color: theme.colorScheme.onSurfaceVariant,
                        semanticLabel: l10n.combineLocked,
                      ),
                    ],
                  ],
                ),
                Text(l10n.newPdfPageCount(item.pageCount), style: soft),
                Text(
                  l10n.combineBecomes(
                    item.pageCount,
                    start,
                    start + item.pageCount - 1,
                  ),
                  style: soft,
                ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close),
            tooltip: l10n.combineRemove(item.name),
            onPressed: onRemove,
          ),
          const SizedBox(width: Tokens.space2),
        ],
      ),
    );
  }
}

/// Add PDFs, as a dashed page under the list.
class _AddRow extends StatelessWidget {
  const _AddRow({required this.busy, required this.onTap});

  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colour = theme.colorScheme.primary;
    return MergeSemantics(
      child: Semantics(
        button: true,
        enabled: !busy,
        child: InkWell(
          onTap: busy ? null : onTap,
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(
              48,
              Tokens.space2,
              Tokens.space4,
              Tokens.space2,
            ),
            child: Row(
              children: [
                DashedPage(
                  child: SizedBox.fromSize(
                    size: _pageSize,
                    child: Center(
                      child: busy
                          ? const SizedBox.square(
                              dimension: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Icon(Icons.add, color: colour),
                    ),
                  ),
                ),
                const SizedBox(width: Tokens.space4),
                Expanded(
                  child: Text(
                    l10n.combineAddPdfs,
                    style: theme.textTheme.titleMedium?.copyWith(color: colour),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
