import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../app/parts/floating_panel.dart';
import '../../app/parts/windows_parts.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';
import '../../app/windows_icons.dart';
import '../../core/platform/document_source.dart';
import '../../core/platform/on_windows.dart';
import '../../core/storage/database.dart';
import '../../l10n/app_localizations.dart';
import '../library/all_pdfs.dart';
import '../library/folder_view.dart' show NoAccessView, formatBytes;
import '../library/pdf_grid.dart' show PdfFirstPage;
import '../library/recent_list.dart' show ListThumbnail;
import '../library/storage_access.dart';
import '../tools/tool_sheets.dart' show SheetTitle;

/// What [askPdfsToAdd] was left with.
sealed class PdfsToAdd {}

/// These PDFs on the phone, in the order they were ticked.
class AddPaths extends PdfsToAdd {
  AddPaths(this.paths);

  final List<String> paths;
}

/// Pick one with Android's file picker instead (a cloud drive, say).
class BrowseForPdf extends PdfsToAdd {}

/// Combine → Add PDFs: every PDF on the phone, in All PDFs' order, to
/// search and tick. Null when the user leaves it.
Future<PdfsToAdd?> askPdfsToAdd(BuildContext context) => onWindows
    ? showDialog<PdfsToAdd>(context: context, builder: (_) => const _AddPdfs())
    : showFloatingSheet<PdfsToAdd>(context, builder: (_) => const _AddPdfs());

class _AddPdfs extends ConsumerStatefulWidget {
  const _AddPdfs();

  @override
  ConsumerState<_AddPdfs> createState() => _AddPdfsState();
}

class _AddPdfsState extends ConsumerState<_AddPdfs> {
  final _search = TextEditingController();

  /// The PDFs ticked, in order. Searching for another keeps them.
  final _ticked = <String>[];

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _toggle(String path) => setState(() {
    if (!_ticked.remove(path)) _ticked.add(path);
  });

  @override
  Widget build(BuildContext context) {
    if (onWindows) return _buildWindows(context);
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    const sides = EdgeInsets.symmetric(horizontal: Tokens.space6);
    final header = Material(
      color:
          theme.bottomSheetTheme.backgroundColor ??
          theme.colorScheme.surfaceContainerLow,
      child: Padding(
        padding: sides.copyWith(top: Tokens.space4, bottom: Tokens.space2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SheetTitle(l10n.combineAddPdfs),
            const SizedBox(height: Tokens.space3),
            PdfSearchField(
              controller: _search,
              onChanged: () => setState(() {}),
            ),
          ],
        ),
      ),
    );
    // Sideways there isn't room to keep the search field in view.
    final tall = MediaQuery.sizeOf(context).height >= 600;
    // One height, so it doesn't jump while searching.
    return FractionallySizedBox(
      heightFactor: 0.94,
      child: Column(
        children: [
          Expanded(
            child: CustomScrollView(
              slivers: [
                if (tall)
                  PinnedHeaderSliver(child: header)
                else
                  SliverToBoxAdapter(child: header),
                _list(l10n),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                Tokens.space4,
                Tokens.space2,
                Tokens.space6,
                Tokens.space3,
              ),
              // As wide as the sheet, so the two sit at its edges.
              child: SizedBox(
                width: double.infinity,
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: Tokens.space2,
                  children: [
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        minimumSize: const Size(64, 48),
                        padding: const EdgeInsets.symmetric(
                          horizontal: Tokens.space2,
                        ),
                      ),
                      onPressed: () =>
                          Navigator.of(context).pop(BrowseForPdf()),
                      icon: const Icon(Icons.folder_open),
                      label: Text(l10n.combineBrowse),
                    ),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(64, 48),
                      ),
                      onPressed: _ticked.isEmpty
                          ? null
                          : () => Navigator.of(context).pop(AddPaths(_ticked)),
                      child: Text(
                        _ticked.isEmpty
                            ? l10n.combineAddNone
                            : l10n.combineAddCount(_ticked.length),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWindows(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return WindowsDialog(
      title: l10n.combineAddPdfs,
      width: 560,
      start: OutlinedButton.icon(
        onPressed: () => Navigator.of(context).pop(BrowseForPdf()),
        icon: const Icon(WindowsIcons.open),
        label: Text(l10n.combineBrowse),
      ),
      actions: [
        FilledButton(
          onPressed: _ticked.isEmpty
              ? null
              : () => Navigator.of(context).pop(AddPaths(_ticked)),
          child: Text(
            _ticked.isEmpty
                ? l10n.combineAddNone
                : l10n.combineAddCount(_ticked.length),
          ),
        ),
        OutlinedButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
      ],
      // One height, so it doesn't jump while searching.
      child: SizedBox(
        height: 380,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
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
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
            Expanded(child: CustomScrollView(slivers: [_list(l10n)])),
          ],
        ),
      ),
    );
  }

  Widget _list(AppLocalizations l10n) {
    Widget message(String text) => SliverFillRemaining(
      hasScrollBody: false,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(Tokens.space6),
          child: Text(text, textAlign: TextAlign.center),
        ),
      ),
    );
    if (ref.watch(storageAccessProvider).value == false) {
      return const SliverFillRemaining(
        hasScrollBody: false,
        child: NoAccessView(),
      );
    }
    final library = ref.watch(libraryByPathProvider).value ?? const {};
    return ref
        .watch(allPdfsProvider)
        .when(
          loading: () => const SliverFillRemaining(
            hasScrollBody: false,
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (_, _) => message(l10n.folderReadError),
          data: (all) {
            final pdfs = filterAndSortPdfs(
              all,
              _search.text,
              ref.watch(allPdfsSortProvider),
            );
            if (all.isEmpty) {
              return message(
                onWindows ? l10n.allPdfsEmptyWindows : l10n.allPdfsEmpty,
              );
            }
            if (pdfs.isEmpty) {
              return message(l10n.allPdfsNoMatch(_search.text.trim()));
            }
            return SliverList.builder(
              itemCount: pdfs.length,
              itemBuilder: (context, index) {
                final pdf = pdfs[index];
                return _Row(
                  key: ValueKey(pdf.path),
                  pdf: pdf,
                  document: libraryRowFor(library, pdf),
                  ticked: _ticked.contains(pdf.path),
                  onTap: () => _toggle(pdf.path),
                );
              },
            );
          },
        );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    super.key,
    required this.pdf,
    required this.document,
    required this.ticked,
    required this.onTap,
  });

  final PdfFileInfo pdf;

  /// Its library row, which knows how many pages it has once it's opened.
  final Document? document;
  final bool ticked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    if (onWindows) return _buildWindows(context);
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final pages = document?.pageCount ?? 0;
    return MergeSemantics(
      child: Semantics(
        checked: ticked,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: Tokens.space6,
              vertical: 6,
            ),
            child: Row(
              children: [
                PdfFirstPage(
                  pdf: pdf,
                  saved: document?.thumbPath,
                  builder: (path) => ListThumbnail(path: path),
                ),
                const SizedBox(width: Tokens.space3),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        pdf.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: PageWickDecor.of(context).documentTitle,
                      ),
                      Text(
                        [
                          if (pages > 0) l10n.newPdfPageCount(pages),
                          formatBytes(pdf.sizeBytes),
                        ].join(', '),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: Tokens.space3),
                Icon(
                  ticked ? Icons.check_circle : Icons.radio_button_unchecked,
                  color: ticked
                      ? theme.colorScheme.primary
                      : theme.colorScheme.outline,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// One line, as the library's table has them.
  Widget _buildWindows(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final corners = BorderRadius.circular(4);
    final soft = TextStyle(color: scheme.onSurfaceVariant);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 1),
      child: MergeSemantics(
        child: Semantics(
          checked: ticked,
          child: Material(
            color: ticked ? scheme.primaryContainer : Colors.transparent,
            borderRadius: corners,
            child: InkWell(
              onTap: onTap,
              borderRadius: corners,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Row(
                  spacing: 12,
                  children: [
                    WindowsTick(on: ticked),
                    PdfFirstPage(
                      pdf: pdf,
                      saved: document?.thumbPath,
                      builder: (path) =>
                          ListThumbnail(path: path, size: const Size(20, 27)),
                    ),
                    Expanded(
                      flex: 5,
                      child: Text(
                        p.basenameWithoutExtension(pdf.name),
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
