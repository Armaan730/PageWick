import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/parts/windows_parts.dart';
import '../../app/theme/tokens.dart';
import '../../app/windows_icons.dart';
import '../../core/platform/document_source.dart';
import '../../l10n/app_localizations.dart';
import '../reader/reader_screen.dart' show ReaderStart;
import 'all_pdfs.dart';
import 'folder_view.dart' show formatBytes;
import 'home_cards.dart' show CardPage, CardProgress;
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
                  _Actions(
                    pdfCommands(
                      context,
                      ref,
                      selected,
                      onFilesGone: onFilesGone,
                    ),
                  ),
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
      style: Theme.of(context).textTheme.titleMedium
          ?.copyWith(fontSize: 16, height: 22 / 16),
    ),
  );

  Widget _line(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.only(top: Tokens.space1),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 12,
        height: 16 / 12,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    ),
  );

  List<Widget> _one(BuildContext context, WidgetRef ref, PdfFileInfo pdf) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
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
            builder: (path) => CardPage(path: path, width: 124),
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
            icon: const Icon(WindowsIcons.star),
            selectedIcon: Icon(WindowsIcons.starFilled, color: scheme.primary),
            tooltip: favourite ? l10n.favouriteRemove : l10n.favouriteAdd,
            onPressed: () => toggleFavourite(ref, pdf, document),
          ),
        ],
      ),
      const SizedBox(height: Tokens.space1),
      if (pages > 0) ...[
        if (document != null) CardProgress(document: document),
        _line(context, l10n.recentProgress(page, pages)),
      ] else
        _line(context, l10n.allPdfsShowNotOpened),
      const SizedBox(height: Tokens.space3),
      FilledButton(
        onPressed: () => openPdfAt(context, pdf.path),
        child: Text(pages > 0 ? l10n.homeContinueReading : l10n.passwordOpen),
      ),
    ];
  }
}

/// What can be done with [pdfs], one or several: in the panel, and at the
/// right mouse button.
List<MenuChoice> pdfCommands(
  BuildContext context,
  WidgetRef ref,
  List<PdfFileInfo> pdfs, {
  required VoidCallback onFilesGone,
}) {
  final l10n = AppLocalizations.of(context);
  MenuChoice tool(IconData icon, String name, ReaderStart start) => MenuChoice(
    icon,
    name,
    () => openPdfAt(context, pdfs.single.path, startWith: start),
  );
  return [
    if (pdfs.length == 1) ...[
      tool(WindowsIcons.sign, l10n.signMenu, ReaderStart.sign),
      tool(WindowsIcons.organise, l10n.windowOrganise, ReaderStart.organise),
      tool(WindowsIcons.compress, l10n.windowCompress, ReaderStart.compress),
    ] else
      MenuChoice(
        WindowsIcons.combine,
        l10n.allPdfsCombine,
        () => combineSelected(context, ref, pdfs),
      ),
    MenuChoice(
      WindowsIcons.share,
      l10n.allPdfsShare,
      () => shareSelected(context, ref, pdfs),
    ),
    MenuChoice(
      WindowsIcons.move,
      l10n.allPdfsMove,
      () => moveSelected(context, ref, pdfs, onFilesGone: onFilesGone),
    ),
    MenuChoice(
      WindowsIcons.delete,
      l10n.allPdfsDelete,
      () => deleteSelected(context, ref, pdfs, onFilesGone: onFilesGone),
      keys: const SingleActivator(LogicalKeyboardKey.delete),
    ),
  ];
}

/// What can be done, one under another.
class _Actions extends StatelessWidget {
  const _Actions(this.actions);

  final List<MenuChoice> actions;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 2,
    children: [
      const Divider(height: 16),
      for (final action in actions)
        TextButton(
          style: TextButton.styleFrom(
            minimumSize: const Size(0, 34),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            alignment: AlignmentDirectional.centerStart,
            foregroundColor: Theme.of(context).colorScheme.onSurface,
          ),
          onPressed: action.onTap,
          child: Row(
            spacing: 12,
            children: [
              Icon(action.icon, size: 20),
              Expanded(child: Text(action.name)),
            ],
          ),
        ),
    ],
  );
}
