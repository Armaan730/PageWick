import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../app/readable_width.dart';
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
  });

  /// Tells two items of the same file apart.
  final int id;
  final String path;
  final String name;
  final int pageCount;
  final String? password;

  /// A copy PageWick made of a picked file, deleted when the screen goes.
  final bool ownCopy;
}

/// Home → New PDF → Combine PDFs, or reader → ⋮ → Combine with other PDFs
/// (PLAN.md, Phase 11): PDFs in a list to put in order, then one new PDF
/// with all their pages, saved in Documents/PageWick and opened.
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
    if (widget.paths.isNotEmpty) {
      // After the first frame: a locked PDF asks for its password.
      WidgetsBinding.instance.addPostFrameCallback((_) => _addPaths());
    }
  }

  /// Whether Back should ask first: the user has added something.
  bool get _edited =>
      _items.length > (widget.first == null ? widget.paths.length : 1);

  /// Adds [CombineScreen.paths], one at a time. They're the user's own
  /// files, read where they are, so no copies.
  Future<void> _addPaths() async {
    setState(() => _adding = true);
    try {
      for (final path in widget.paths) {
        if (!mounted) return;
        final item = await _open(path, id: _nextId++, ownCopy: false);
        if (item != null && mounted) setState(() => _items.add(item));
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
      await opened.document.dispose();
      return CombineItem(
        id: id,
        path: path,
        name: fileName,
        pageCount: opened.pageCount,
        password: opened.isEncrypted ? password : null,
        ownCopy: ownCopy,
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

  Future<void> _add() async {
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

  Future<void> _combine() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final saver = ref.read(documentSaverProvider);
    final pdf = ref.read(pdfServiceProvider);
    final items = List.of(_items);
    setState(() => _saving = true);
    try {
      final path = await saver.saveNew(
        name: combinedPdfName(DateTime.now()),
        pageCount: items.fold(0, (sum, item) => sum + item.pageCount),
        write: (path) => pdf.writeCombined(path, [
          for (final item in items)
            PdfSource(item.path, password: item.password),
        ]),
      );
      // The new PDF takes this screen's place.
      await navigator.pushReplacement(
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

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final pages = _items.fold(0, (sum, item) => sum + item.pageCount);
    final protected = _items.any((item) => item.password != null);
    return PopScope(
      canPop: !_edited && !_saving,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        appBar: AppBar(title: Text(l10n.combineTitle)),
        body: AbsorbPointer(
          absorbing: _saving,
          child: CustomScrollView(
            slivers: [
              SliverPadding(
                padding: readableInsets(
                  context,
                  const EdgeInsets.fromLTRB(
                    Tokens.space4,
                    Tokens.space3,
                    Tokens.space4,
                    Tokens.space2,
                  ),
                ),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (_items.isNotEmpty)
                        Text(
                          l10n.combineSummary(_items.length, pages),
                          style: theme.textTheme.titleSmall,
                        ),
                      const SizedBox(height: Tokens.space1),
                      Text(
                        _items.isEmpty ? l10n.combineEmpty : l10n.combineHint,
                        style: theme.textTheme.bodySmall,
                      ),
                      if (protected) ...[
                        const SizedBox(height: Tokens.space1),
                        Text(
                          l10n.combineNoPassword,
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: readableInsets(context, EdgeInsets.zero),
                sliver: SliverReorderableList(
                  itemCount: _items.length,
                  onReorderItem: (from, to) =>
                      setState(() => _items.insert(to, _items.removeAt(from))),
                  itemBuilder: (context, index) {
                    final item = _items[index];
                    return Material(
                      key: ValueKey(item.id),
                      type: MaterialType.transparency,
                      child: ListTile(
                        leading: ReorderableDragStartListener(
                          index: index,
                          child: Tooltip(
                            message: l10n.combineDragHandle,
                            child: const Padding(
                              padding: EdgeInsets.all(Tokens.space2),
                              child: Icon(Icons.drag_handle),
                            ),
                          ),
                        ),
                        title: Text(
                          item.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(l10n.newPdfPageCount(item.pageCount)),
                        trailing: IconButton(
                          icon: const Icon(Icons.close),
                          tooltip: l10n.combineRemove(item.name),
                          onPressed: () => _remove(item),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
        // Padding, not ReadableWidth: its Center would fill the whole height.
        bottomNavigationBar: SafeArea(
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
                      Text(l10n.combineSaving),
                    ],
                  )
                : Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _adding ? null : _add,
                          icon: const Icon(Icons.add),
                          label: Text(l10n.combineAdd),
                        ),
                      ),
                      const SizedBox(width: Tokens.space3),
                      Expanded(
                        child: FilledButton(
                          onPressed: _items.length < 2 || _adding
                              ? null
                              : _combine,
                          child: Text(l10n.combineAction),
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
