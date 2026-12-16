import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../app/readable_width.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';
import '../../core/platform/document_source.dart';
import '../../core/platform/scanner_service.dart';
import '../../core/storage/database.dart';
import '../../core/util/logger.dart';
import '../../l10n/app_localizations.dart';
import '../combine/combine_screen.dart';
import '../new_pdf/photos_to_pdf_screen.dart';
import '../opening/open_document.dart';
import '../opening/open_document_screen.dart';
import '../reader/page_export.dart' show sharePdf;
import '../reader/reader_screen.dart' show ReaderStart;
import 'folder_view.dart' show pickPdf;
import 'home_cards.dart' show CardMetrics;
import 'recent_list.dart';
import 'storage_access.dart';

/// Home's tools, each a rounded square with its name under it: making a new
/// PDF on the first row, working on one on the second. Everything is shown;
/// nothing slides.
class ToolsPanel extends ConsumerWidget {
  const ToolsPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    // Only with Google Play services (PLAN.md, rule 10); the others move up.
    final canScan = ref.watch(scannerAvailableProvider).value ?? false;
    final tools = [
      if (canScan)
        _Tool(
          Icons.document_scanner_outlined,
          l10n.newPdfScan,
          () => startPhotosToPdf(context, ref, scan: true),
        ),
      _Tool(
        Icons.photo_library_outlined,
        l10n.toolPhotosToPdf,
        () => startPhotosToPdf(context, ref),
      ),
      _Tool(
        Icons.library_add_outlined,
        l10n.newPdfCombine,
        () => Navigator.of(
          context,
        ).push(MaterialPageRoute<void>(builder: (_) => const CombineScreen())),
      ),
      _Tool(
        Icons.call_split,
        l10n.toolExtract,
        () => _onChosenPdf(context, ref, ReaderStart.extract),
      ),
      _Tool(
        Icons.dashboard_customize_outlined,
        l10n.organiseMenu,
        () => _onChosenPdf(context, ref, ReaderStart.organise),
      ),
      _Tool(
        Icons.text_snippet_outlined,
        l10n.ocrMenu,
        () => _onChosenPdf(context, ref, ReaderStart.recogniseText),
      ),
      _Tool(
        Icons.print_outlined,
        l10n.printDocument,
        () => _onChosenPdf(context, ref, ReaderStart.print),
      ),
      _Tool(Icons.share_outlined, l10n.sharePdf, () => _share(context, ref)),
    ];
    final perRow = CardMetrics(context).largeText ? 2 : 4;
    final rows = [
      for (var i = 0; i < tools.length; i += perRow)
        tools.sublist(i, (i + perRow).clamp(0, tools.length)),
    ];
    return Padding(
      padding: readableInsets(
        context,
        const EdgeInsets.symmetric(horizontal: Tokens.space2),
      ),
      // Its own Material, so the squares and the ripples on them scroll and
      // clip with the list.
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          children: [
            for (final row in rows)
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < perRow; i++)
                      Expanded(
                        child: i < row.length
                            ? _ToolButton(tool: row[i])
                            : const SizedBox.shrink(),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Tool {
  const _Tool(this.icon, this.label, this.onTap);

  final IconData icon;
  final String label;
  final VoidCallback onTap;
}

class _ToolButton extends StatelessWidget {
  const _ToolButton({required this.tool});

  final _Tool tool;

  static const _square = 56.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return InkWell(
      onTap: tool.onTap,
      borderRadius: BorderRadius.circular(Tokens.blotterRadiusLarge),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Tokens.space1,
          vertical: Tokens.space2,
        ),
        child: Column(
          children: [
            Ink(
              width: _square,
              height: _square,
              decoration: BoxDecoration(
                color: scheme.secondaryContainer,
                borderRadius: BorderRadius.circular(Tokens.blotterRadiusLarge),
              ),
              child: Icon(tool.icon, color: scheme.onSecondaryContainer),
            ),
            const SizedBox(height: Tokens.space2),
            Text(
              tool.label,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 12,
                height: 16 / 12,
                color: scheme.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Asks for a PDF, then opens it straight into [start]'s tool.
Future<void> _onChosenPdf(
  BuildContext context,
  WidgetRef ref,
  ReaderStart start,
) async {
  final chosen = await _choosePdf(
    context,
    ref,
    scannedOnly: start == ReaderStart.recogniseText,
  );
  if (chosen == null || !context.mounted) return;
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => OpenDocumentScreen(
        request: switch (chosen) {
          _ChosenDocument(:final document) => OpenRecent(document),
          _ChosenPath(:final path) => OpenPath(path),
        },
        startWith: start,
      ),
    ),
  );
}

/// Share PDF needs no reader: the file goes straight to Android's sheet.
Future<void> _share(BuildContext context, WidgetRef ref) async {
  final l10n = AppLocalizations.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final chosen = await _choosePdf(context, ref, scannedOnly: false);
  if (chosen == null) return;
  final (path, name) = switch (chosen) {
    _ChosenDocument(:final document) => (document.path, document.displayName),
    _ChosenPath(:final path) => (path, p.basename(path)),
  };
  try {
    await sharePdf(path: path, displayName: name);
  } on Object catch (e, stack) {
    ref.read(loggerProvider).error(e, stack, context: 'share pdf');
    messenger.showSnackBar(SnackBar(content: Text(l10n.shareFailed)));
  }
}

sealed class _Chosen {
  const _Chosen();
}

class _ChosenDocument extends _Chosen {
  const _ChosenDocument(this.document);
  final Document document;
}

class _ChosenPath extends _Chosen {
  const _ChosenPath(this.path);
  final String path;
}

/// What was picked in the sheet: a recent PDF, or Browse folders.
sealed class _SheetChoice {
  const _SheetChoice();
}

class _PickedRecent extends _SheetChoice {
  const _PickedRecent(this.document);
  final Document document;
}

class _Browse extends _SheetChoice {
  const _Browse();
}

class _Scan extends _SheetChoice {
  const _Scan();
}

/// A sheet of recent PDFs to work on, then Browse folders. For Recognise
/// text ([scannedOnly]) only PDFs with pages that have no text of their
/// own are listed.
Future<_Chosen?> _choosePdf(
  BuildContext context,
  WidgetRef ref, {
  required bool scannedOnly,
}) async {
  final l10n = AppLocalizations.of(context);
  final choice = await showModalBottomSheet<_SheetChoice>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _PdfSheet(scannedOnly: scannedOnly),
  );
  if (!context.mounted) return null;
  switch (choice) {
    case _PickedRecent(:final document):
      return _ChosenDocument(document);
    case _Scan():
      await startPhotosToPdf(context, ref, scan: true);
      return null;
    case _Browse():
      final roots = await ref.read(storageRootsProvider.future);
      final internal = roots.where((r) => r.kind == StorageKind.internal);
      if (!context.mounted || internal.isEmpty) return null;
      final picked = await pickPdf(
        context,
        title: scannedOnly ? l10n.ocrMenu : l10n.pickPdfTitle,
        startPath: internal.first.path,
        otherRoots: [
          for (final r in roots)
            if (r.kind == StorageKind.sdCard) r,
        ],
      );
      return picked == null ? null : _ChosenPath(picked);
    case null:
      return null;
  }
}

class _PdfSheet extends ConsumerWidget {
  const _PdfSheet({required this.scannedOnly});

  final bool scannedOnly;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final decor = PageWickDecor.of(context);
    final canScan = ref.watch(scannerAvailableProvider).value ?? false;
    final all = ref.watch(recentDocumentsProvider).value ?? const [];
    final documents =
        [
            for (final d in all)
              if (ref.watch(recentFileExistsProvider(d.path)).value != false &&
                  (!scannedOnly || d.hasTextLayer == false))
                d,
          ]
          // Newest first; the database puts favourites first.
          ..sort(
            (a, b) => (b.lastOpenedAt ?? DateTime(0)).compareTo(
              a.lastOpenedAt ?? DateTime(0),
            ),
          );
    void pop(_SheetChoice choice) => Navigator.of(context).pop(choice);

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      maxChildSize: 0.9,
      builder: (context, controller) => ListView(
        controller: controller,
        padding: const EdgeInsets.only(bottom: Tokens.space4),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              Tokens.space6,
              0,
              Tokens.space6,
              Tokens.space2,
            ),
            child: Text(
              scannedOnly && documents.isEmpty
                  ? l10n.pickNoScanned
                  : scannedOnly
                  ? l10n.pickScannedTitle
                  : l10n.pickPdfTitle,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          if (scannedOnly && documents.isEmpty && canScan)
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: Tokens.space6,
                vertical: Tokens.space2,
              ),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: FilledButton.tonalIcon(
                  onPressed: () => pop(const _Scan()),
                  icon: const Icon(Icons.document_scanner_outlined),
                  label: Text(l10n.newPdfScan),
                ),
              ),
            ),
          for (final document in documents)
            ListTile(
              leading: const Icon(Icons.picture_as_pdf_outlined),
              title: Text(
                document.displayName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: decor.documentTitle,
              ),
              subtitle: (document.pageCount ?? 0) > 0
                  ? Text(
                      l10n.recentProgress(
                        document.lastPage.clamp(1, document.pageCount!),
                        document.pageCount!,
                      ),
                    )
                  : null,
              onTap: () => pop(_PickedRecent(document)),
            ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.folder_open_outlined),
            title: Text(l10n.recentBrowse),
            onTap: () => pop(const _Browse()),
          ),
        ],
      ),
    );
  }
}
