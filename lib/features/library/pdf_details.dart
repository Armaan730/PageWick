import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/parts/wick.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';
import '../../core/platform/document_source.dart';
import '../../l10n/app_localizations.dart';
import '../reader/reader_screen.dart' show ReaderStart;
import 'all_pdfs.dart';
import 'folder_view.dart' show formatBytes;
import 'home_cards.dart' show CardPage;
import 'pdf_grid.dart' show PdfFirstPage;
import 'pdf_row.dart' show toggleFavourite;
import 'pdf_selection.dart';
import 'pdf_table.dart';

/// The panel beside the Windows library's list: the selected PDF, how far
/// it has been read and what can be done with it; or, with several, how many
/// and what can be done with them all.
class PdfDetails extends ConsumerWidget {
  const PdfDetails({super.key, required this.onFilesGone});

  /// Called once PDFs have been moved away or deleted.
  final VoidCallback onFilesGone;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final selected = ref.watch(pdfSelectionProvider);
    final moving = ref.watch(pdfsMovingProvider);
    return Semantics(
      container: true,
      label: l10n.windowDetails,
      explicitChildNodes: true,
      child: selected.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(Tokens.space6),
                child: Text(
                  l10n.windowDetailsEmpty,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(Tokens.space4),
              children: [
                if (selected.length == 1)
                  ..._one(context, ref, selected.single)
                else ...[
                  _title(context, l10n.allPdfsSelectedCount(selected.length)),
                  _line(
                    context,
                    l10n.selectionSize(
                      formatBytes(
                        selected.fold(0, (sum, pdf) => sum + pdf.sizeBytes),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: Tokens.space3),
                // Nothing else while files are being copied.
                if (moving != null) ...[
                  Text(l10n.allPdfsMoving(moving.number, moving.count)),
                  const SizedBox(height: Tokens.space2),
                  LinearProgressIndicator(
                    value: (moving.number - 1) / moving.count,
                  ),
                ] else
                  _Actions(_actions(context, ref, selected)),
              ],
            ),
    );
  }

  Widget _title(BuildContext context, String text) => Semantics(
    header: true,
    child: Text(
      text,
      maxLines: 3,
      overflow: TextOverflow.ellipsis,
      style: Theme.of(context).textTheme.titleLarge?.copyWith(
        fontSize: 19,
        height: 23 / 19,
        fontWeight: FontWeight.w700,
      ),
    ),
  );

  Widget _line(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.only(top: Tokens.space1),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 14,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    ),
  );

  List<Widget> _one(BuildContext context, WidgetRef ref, PdfFileInfo pdf) {
    final l10n = AppLocalizations.of(context);
    final decor = PageWickDecor.of(context);
    final document = libraryRowFor(
      ref.watch(libraryByPathProvider).value ?? const {},
      pdf,
    );
    final pages = document?.pageCount ?? 0;
    final page = (document?.lastPage ?? 1).clamp(1, pages < 1 ? 1 : pages);
    final favourite = document?.isFavorite ?? false;
    final size = formatBytes(pdf.sizeBytes);
    return [
      ExcludeSemantics(
        child: Center(
          child: PdfFirstPage(
            pdf: pdf,
            saved: document?.thumbPath,
            builder: (path) => CardPage(path: path, width: 150, radius: 16),
          ),
        ),
      ),
      const SizedBox(height: Tokens.space3),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _title(context, pdfTitle(pdf.name)),
                _line(
                  context,
                  pages > 0 ? l10n.windowPagesAndSize(pages, size) : size,
                ),
              ],
            ),
          ),
          IconButton(
            isSelected: favourite,
            icon: const Icon(Icons.star_border),
            selectedIcon: const Icon(Icons.star),
            style: favourite
                ? IconButton.styleFrom(
                    backgroundColor: decor.barMark,
                    foregroundColor: decor.onBarMark,
                  )
                : null,
            tooltip: favourite ? l10n.favouriteRemove : l10n.favouriteAdd,
            onPressed: () => toggleFavourite(ref, pdf, document),
          ),
        ],
      ),
      const SizedBox(height: Tokens.space1),
      if (pages > 0) ...[
        Wick(
          value: page / pages,
          colour: decor.progressFill,
          track: decor.progressTrack,
        ),
        _line(context, l10n.recentProgress(page, pages)),
      ] else
        _line(context, l10n.allPdfsShowNotOpened),
      const SizedBox(height: Tokens.space3),
      FilledButton(
        style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
        onPressed: () => openPdfAt(context, pdf.path),
        child: Text(pages > 0 ? l10n.homeContinueReading : l10n.passwordOpen),
      ),
    ];
  }

  List<_Action> _actions(
    BuildContext context,
    WidgetRef ref,
    List<PdfFileInfo> pdfs,
  ) {
    final l10n = AppLocalizations.of(context);
    _Action tool(IconData icon, String label, ReaderStart start) => _Action(
      icon,
      label,
      () => openPdfAt(context, pdfs.single.path, startWith: start),
    );
    return [
      if (pdfs.length == 1) ...[
        tool(Icons.gesture, l10n.signMenu, ReaderStart.sign),
        tool(
          Icons.dashboard_customize_outlined,
          l10n.windowOrganise,
          ReaderStart.organise,
        ),
        tool(Icons.compress, l10n.windowCompress, ReaderStart.compress),
      ] else
        _Action(
          Icons.library_add_outlined,
          l10n.allPdfsCombine,
          () => combineSelected(context, ref, pdfs),
        ),
      _Action(
        Icons.share_outlined,
        l10n.allPdfsShare,
        () => shareSelected(context, ref, pdfs),
      ),
      _Action(
        Icons.drive_file_move_outline,
        l10n.allPdfsMove,
        () => moveSelected(context, ref, pdfs, onFilesGone: onFilesGone),
      ),
      _Action(
        Icons.delete_outline,
        l10n.allPdfsDelete,
        () => deleteSelected(context, ref, pdfs, onFilesGone: onFilesGone),
      ),
    ];
  }
}

class _Action {
  const _Action(this.icon, this.label, this.onTap);

  final IconData icon;
  final String label;
  final VoidCallback onTap;
}

/// The panel's buttons, two to a row, or one with large text.
class _Actions extends StatelessWidget {
  const _Actions(this.actions);

  final List<_Action> actions;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget button(_Action action) => FilledButton(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        backgroundColor: scheme.surfaceContainer,
        foregroundColor: scheme.onSurface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      onPressed: action.onTap,
      child: Row(
        spacing: Tokens.space2,
        children: [
          Icon(action.icon, size: 20),
          Expanded(
            child: Text(action.label, style: const TextStyle(fontSize: 14)),
          ),
        ],
      ),
    );
    final perRow = MediaQuery.textScalerOf(context).scale(14) > 18 ? 1 : 2;
    return Column(
      spacing: 6,
      children: [
        for (var i = 0; i < actions.length; i += perRow)
          Row(
            spacing: 6,
            children: [
              for (var j = i; j < i + perRow; j++)
                Expanded(
                  child: j < actions.length
                      ? button(actions[j])
                      : const SizedBox.shrink(),
                ),
            ],
          ),
      ],
    );
  }
}
