import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../app/parts/windows_parts.dart';
import '../../app/windows_icons.dart';
import '../../core/platform/document_source.dart';
import '../../core/storage/database.dart';
import '../../l10n/app_localizations.dart';
import 'all_pdfs.dart';
import 'folder_view.dart' show NoAccessView, formatBytes;
import 'pdf_grid.dart' show PdfFirstPage;
import 'pdf_table.dart' show PdfTable, pdfTitle;
import 'recent_list.dart';
import 'storage_access.dart';

/// Windows: asks for a PDF from the library, or from anywhere through
/// Windows' own dialog, and returns its path. [title] says what for.
Future<String?> choosePdfOnWindows(
  BuildContext context, {
  required String title,
}) => showDialog<String>(
  context: context,
  builder: (_) => ChoosePdfDialog(title: title),
);

/// The PDFs opened last, then all the others, to search and choose one. A
/// click chooses it and a second one takes it, as in the library. The
/// keyboard stays in the search box: the arrows choose, Enter takes.
class ChoosePdfDialog extends ConsumerStatefulWidget {
  const ChoosePdfDialog({super.key, required this.title});

  final String title;

  @override
  ConsumerState<ChoosePdfDialog> createState() => _ChoosePdfDialogState();
}

class _ChoosePdfDialogState extends ConsumerState<ChoosePdfDialog> {
  /// How many are under Recent; the others are further down.
  static const _recentShown = 5;

  final _search = TextEditingController();
  final _scroll = ScrollController();

  /// The path clicked, or gone to with the arrows.
  String? _picked;

  /// The last click, to tell a double one.
  (String, DateTime)? _clicked;

  @override
  void dispose() {
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _take(String? path) {
    if (path != null) Navigator.of(context).pop(path);
  }

  void _click(String path) {
    final now = DateTime.now();
    if (_clicked case (final last, final at)
        when last == path &&
            now.difference(at) < const Duration(milliseconds: 500)) {
      return _take(path);
    }
    _clicked = (path, now);
    setState(() => _picked = path);
  }

  Future<void> _browse() async {
    final path = await ref.read(documentSourceProvider).choosePdf();
    if (mounted) _take(path);
  }

  /// Chooses the PDF [by] further down in [rows], and shows it.
  void _step(List<Object> rows, String? chosen, int by) {
    final pdfs = [
      for (final (i, row) in rows.indexed)
        if (row is PdfFileInfo) (i, row.path),
    ];
    if (pdfs.isEmpty) return;
    final at = pdfs.indexWhere((pdf) => pdf.$2 == chosen);
    final to = at < 0 ? 0 : (at + by).clamp(0, pdfs.length - 1);
    final (row, path) = pdfs[to];
    setState(() => _picked = path);
    if (!_scroll.hasClients) return;
    final height = PdfTable.rowHeight(context);
    // The first one brings its heading along.
    final top = to == 0 ? 0.0 : row * height;
    final position = _scroll.position;
    _scroll.jumpTo(
      position.pixels
          .clamp(
            math.min((row + 1) * height - position.viewportDimension, top),
            top,
          )
          .clamp(0, position.maxScrollExtent)
          .toDouble(),
    );
  }

  /// What's listed: a [String] is a heading, a [PdfFileInfo] a PDF.
  List<Object> _rows(
    AppLocalizations l10n,
    List<PdfFileInfo> all,
    List<Document> opened,
  ) {
    final found = {for (final pdf in all) pdf.path: pdf};
    // One opened from outside the library's folders is listed too.
    final recent = {
      for (final d in opened)
        d.path:
            found[d.path] ??
            PdfFileInfo(
              path: d.path,
              name: d.displayName,
              sizeBytes: d.sizeBytes,
              modified: d.mtime,
            ),
    };
    final sort = ref.watch(allPdfsSortProvider);
    final everything = [
      ...{...found, ...recent}.values,
    ];
    if (_search.text.trim().isNotEmpty) {
      return filterAndSortPdfs(everything, _search.text, sort);
    }
    final first = recent.values.take(_recentShown).toList();
    final paths = {for (final pdf in first) pdf.path};
    final others = filterAndSortPdfs(
      everything,
      '',
      sort,
      keep: (pdf) => !paths.contains(pdf.path),
    );
    return [
      if (first.isNotEmpty) ...[l10n.tabRecent, ...first],
      if (others.isNotEmpty) ...[
        first.isEmpty ? l10n.tabAllPdfs : l10n.pickOtherPdfs,
        ...others,
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final all = ref.watch(allPdfsProvider);
    final recent = ref.watch(recentDocumentsProvider);
    final library = ref.watch(libraryByPathProvider).value ?? const {};
    final opened =
        [
            for (final d in recent.value ?? const <Document>[])
              if (ref.watch(recentFileExistsProvider(d.path)).value != false) d,
          ]
          // Newest first; the database puts favourites first.
          ..sort(
            (a, b) => (b.lastOpenedAt ?? DateTime(0)).compareTo(
              a.lastOpenedAt ?? DateTime(0),
            ),
          );
    final rows = _rows(l10n, all.value ?? const [], opened);
    final searching = _search.text.trim().isNotEmpty;
    final pdfs = rows.whereType<PdfFileInfo>();
    // Enter takes the first one found, unless another is chosen.
    final chosen = pdfs.any((pdf) => pdf.path == _picked)
        ? _picked
        : searching
        ? pdfs.firstOrNull?.path
        : null;

    final Widget list;
    if (rows.isNotEmpty) {
      list = ListView.builder(
        controller: _scroll,
        itemExtent: PdfTable.rowHeight(context),
        itemCount: rows.length,
        itemBuilder: (context, i) => switch (rows[i]) {
          final PdfFileInfo pdf => PdfChoiceRow(
            key: ValueKey(pdf.path),
            pdf: pdf,
            document: libraryRowFor(library, pdf),
            chosen: pdf.path == chosen,
            onTap: () => _click(pdf.path),
          ),
          final heading => _Heading('$heading'),
        },
      );
    } else if (all.isLoading || recent.isLoading) {
      list = const Center(child: CircularProgressIndicator());
    } else if (!searching && ref.watch(storageAccessProvider).value == false) {
      list = const NoAccessView();
    } else {
      list = Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            searching
                ? l10n.allPdfsNoMatch(_search.text.trim())
                : all.hasError
                ? l10n.folderReadError
                : l10n.allPdfsEmptyWindows,
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    return WindowsDialog(
      title: widget.title,
      width: 600,
      start: OutlinedButton.icon(
        onPressed: _browse,
        icon: const Icon(WindowsIcons.open),
        label: Text(l10n.combineBrowse),
      ),
      actions: [
        FilledButton(
          onPressed: chosen == null ? null : () => _take(chosen),
          child: Text(l10n.pickChoose),
        ),
        OutlinedButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
      ],
      // One height, so it doesn't jump while searching.
      child: SizedBox(
        height: 400,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: CallbackShortcuts(
                bindings: {
                  for (final (key, by) in const [
                    (LogicalKeyboardKey.arrowDown, 1),
                    (LogicalKeyboardKey.arrowUp, -1),
                    (LogicalKeyboardKey.pageDown, 8),
                    (LogicalKeyboardKey.pageUp, -8),
                  ])
                    SingleActivator(key): () => _step(rows, chosen, by),
                },
                child: TextField(
                  controller: _search,
                  autofocus: true,
                  style: Theme.of(context).textTheme.bodyMedium,
                  decoration: windowsTextBox(
                    context,
                    hint: l10n.windowSearchHint,
                    suffix: Icon(
                      WindowsIcons.search,
                      size: 16,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  onChanged: (_) {
                    setState(() => _picked = null);
                    if (_scroll.hasClients) _scroll.jumpTo(0);
                  },
                  // A click on a PDF leaves the keyboard here.
                  onTapOutside: (_) {},
                  onEditingComplete: () => _take(chosen),
                ),
              ),
            ),
            Expanded(child: list),
          ],
        ),
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 0, 24, 6),
    child: Align(
      alignment: AlignmentDirectional.bottomStart,
      child: Semantics(
        header: true,
        child: Text(text, style: Theme.of(context).textTheme.titleSmall),
      ),
    ),
  );
}

/// A PDF to choose in a dialog, on one line as in the library's table.
class PdfChoiceRow extends StatelessWidget {
  const PdfChoiceRow({
    super.key,
    required this.pdf,
    required this.document,
    required this.chosen,
    this.tick = false,
    required this.onTap,
  });

  final PdfFileInfo pdf;

  /// Its library row, whose first page is saved.
  final Document? document;
  final bool chosen;

  /// With a box to tick, where several can be chosen.
  final bool tick;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final corners = BorderRadius.circular(4);
    final soft = TextStyle(color: scheme.onSurfaceVariant);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 1),
      child: MergeSemantics(
        child: Semantics(
          checked: tick ? chosen : null,
          selected: tick ? null : chosen,
          button: tick ? null : true,
          child: Material(
            color: chosen ? scheme.primaryContainer : Colors.transparent,
            borderRadius: corners,
            child: InkWell(
              onTap: onTap,
              // Where one is chosen, the arrows do that from the search box.
              canRequestFocus: tick,
              borderRadius: corners,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Row(
                  spacing: 12,
                  children: [
                    if (tick) WindowsTick(on: chosen),
                    PdfFirstPage(
                      pdf: pdf,
                      saved: document?.thumbPath,
                      builder: (path) =>
                          ListThumbnail(path: path, size: const Size(20, 27)),
                    ),
                    Expanded(
                      flex: 5,
                      child: Text(
                        pdfTitle(pdf.name),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text(
                        p.basename(p.dirname(pdf.path)),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: soft,
                      ),
                    ),
                    // As wide in every row, so the folders line up.
                    SizedBox(
                      width: MediaQuery.textScalerOf(context).scale(64),
                      child: Text(
                        formatBytes(pdf.sizeBytes),
                        textAlign: TextAlign.end,
                        style: soft,
                      ),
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
