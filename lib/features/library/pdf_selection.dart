import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../app/action_message.dart';
import '../../app/parts/floating_dock.dart';
import '../../app/parts/large_app_bar.dart';
import '../../app/parts/shape_badge.dart';
import '../../app/theme/app_theme.dart';
import '../../core/platform/document_source.dart';
import '../../core/util/logger.dart';
import '../../l10n/app_localizations.dart';
import '../combine/combine_screen.dart';
import '../reader/page_export.dart' show sharePdfs;
import '../tools/tool_bar.dart';
import 'all_pdfs.dart' show allPdfsProvider;
import 'folder_listing.dart' show folderContentsProvider;
import 'folder_view.dart' show formatBytes;
import 'library_repository.dart';
import 'move_to_screen.dart';
import 'pdf_mover.dart';
import 'storage_access.dart';

/// The PDFs picked in All PDFs, in the order they were picked; empty when
/// not selecting. Holding a row or card starts it, and then a tap adds or
/// removes a PDF. Unselecting the last one ends it.
class PdfSelection extends Notifier<List<PdfFileInfo>> {
  @override
  List<PdfFileInfo> build() => const [];

  void toggle(PdfFileInfo pdf) => state = state.contains(pdf)
      ? [
          for (final picked in state)
            if (picked != pdf) picked,
        ]
      : [...state, pdf];

  /// Picks all of [pdfs] too, after those already picked.
  void addAll(Iterable<PdfFileInfo> pdfs) =>
      state = {...state, ...pdfs}.toList();

  void clear() => state = const [];
}

final pdfSelectionProvider = NotifierProvider<PdfSelection, List<PdfFileInfo>>(
  PdfSelection.new,
);

/// Hands PDFs to Android's share sheet. A provider so tests can see what
/// would be shared.
final shareFilesProvider =
    Provider<Future<void> Function(List<({String path, String name})> files)>(
      (ref) => sharePdfs,
    );

/// What a tap on a PDF in All PDFs does: open it, or while selecting, add
/// or remove it.
void tapPdf(WidgetRef ref, PdfFileInfo pdf, {required VoidCallback open}) {
  if (ref.read(pdfSelectionProvider).isEmpty) return open();
  ref.read(pdfSelectionProvider.notifier).toggle(pdf);
}

/// Holding a PDF starts selecting with it (or adds or removes it).
void holdPdf(WidgetRef ref, PdfFileInfo pdf) =>
    ref.read(pdfSelectionProvider.notifier).toggle(pdf);

/// Covers a selected PDF's first page: `primary`, with a check. Where bars
/// float, only the check on its shape, as the row or card changes colour.
class SelectedCover extends StatelessWidget {
  const SelectedCover({super.key, required this.radius});

  final double radius;

  @override
  Widget build(BuildContext context) {
    if (PageWickDecor.of(context).floatingBars) {
      return const Center(
        child: ShapeBadge(
          icon: Icons.check,
          shape: BadgeShape.bright,
          size: 32,
        ),
      );
    }
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.primary.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Center(child: Icon(Icons.check, color: scheme.onPrimary)),
    );
  }
}

/// The top of the screen while selecting, where bars float: Stop selecting,
/// how many PDFs are selected and how big they are, and Select all, which
/// picks what [all] gives.
AppBar selectionAppBar(
  BuildContext context,
  WidgetRef ref, {
  required List<PdfFileInfo> Function() all,
}) {
  final l10n = AppLocalizations.of(context);
  final theme = Theme.of(context);
  final selected = ref.watch(pdfSelectionProvider);
  final selection = ref.read(pdfSelectionProvider.notifier);
  final size = selected.fold(0, (sum, pdf) => sum + pdf.sizeBytes);
  return largeAppBar(
    context,
    leading: IconButton(
      icon: const Icon(Icons.close),
      tooltip: l10n.allPdfsStopSelecting,
      onPressed: selection.clear,
    ),
    title: Semantics(
      liveRegion: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.allPdfsSelectedCount(selected.length),
            style: largeTitleStyle(context, small: true),
          ),
          Text(
            l10n.selectionSize(formatBytes(size)),
            style: theme.textTheme.bodySmall?.copyWith(
              fontSize: 13,
              height: 16 / 13,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    ),
    actions: [
      IconButton(
        icon: const Icon(Icons.select_all),
        tooltip: l10n.toolsSelectAll,
        onPressed: () => selection.addAll(all()),
      ),
    ],
  );
}

/// Takes the tab bar's place while selecting (All PDFs, Folders, inside a
/// folder): Stop selecting, how many are selected, then Combine, Share,
/// Move and Delete.
class SelectionBar extends ConsumerWidget {
  const SelectionBar({super.key, this.onFilesGone});

  /// Called once PDFs have been moved away or deleted, so a folder left
  /// with nothing in it can close.
  final VoidCallback? onFilesGone;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final selected = ref.watch(pdfSelectionProvider);
    final selection = ref.read(pdfSelectionProvider.notifier);
    final actions = [
      BarAction(
        icon: Icons.library_add_outlined,
        label: l10n.allPdfsCombine,
        // Dimmed until there are two, and says why when tapped.
        disabledReason: selected.length < 2
            ? l10n.allPdfsCombineNeedsTwo
            : null,
        onTap: () => _combine(context, ref, selected),
      ),
      BarAction(
        icon: Icons.share_outlined,
        label: l10n.allPdfsShare,
        onTap: () => _share(context, ref, selected),
      ),
      BarAction(
        icon: Icons.drive_file_move_outline,
        label: l10n.allPdfsMove,
        onTap: () => _move(context, ref, selected),
      ),
      BarAction(
        icon: Icons.delete_outline,
        label: l10n.allPdfsDelete,
        onTap: () => _delete(context, ref, selected),
      ),
    ];
    if (PageWickDecor.of(context).floatingBars) {
      return FloatingDock(
        label: l10n.selectionToolsLabel,
        tools: [
          for (final action in actions)
            DockTool(
              icon: Icon(action.icon),
              label: action.label,
              offReason: action.disabledReason,
              onPressed: action.onTap,
            ),
        ],
      );
    }
    return SelectionActionsBar(
      count: selected.length,
      onStop: selection.clear,
      actions: actions,
    );
  }

  void _combine(BuildContext context, WidgetRef ref, List<PdfFileInfo> pdfs) {
    ref.read(pdfSelectionProvider.notifier).clear();
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            CombineScreen(paths: [for (final pdf in pdfs) pdf.path]),
      ),
    );
  }

  Future<void> _share(
    BuildContext context,
    WidgetRef ref,
    List<PdfFileInfo> pdfs,
  ) async {
    final share = ref.read(shareFilesProvider);
    // Read before clearing: the bar, and its ref, go with the selection.
    final logger = ref.read(loggerProvider);
    ref.read(pdfSelectionProvider.notifier).clear();
    try {
      await share([for (final pdf in pdfs) (path: pdf.path, name: pdf.name)]);
    } catch (e, stack) {
      logger.error(e, stack, context: 'share PDFs');
    }
  }

  /// Asks where (every folder), then moves them there at once, with Undo.
  /// Their rows in the library follow them.
  Future<void> _move(
    BuildContext context,
    WidgetRef ref,
    List<PdfFileInfo> pdfs,
  ) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    // The bar is gone once the selection is cleared, and Undo comes later:
    // the app's container outlives both.
    final container = ProviderScope.containerOf(context, listen: false);
    final folders = {for (final pdf in pdfs) p.dirname(pdf.path)};
    final folder = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => MoveToScreen(
          count: pdfs.length,
          current: folders.length == 1 ? folders.first : null,
        ),
      ),
    );
    // Backed out: still selected, to do something else with them.
    if (folder == null) return;
    final roots = container.read(storageRootsProvider).value ?? const [];
    final name = folderLabel(l10n, roots, folder);
    final mover = container.read(pdfMoverProvider);
    final wanted = [
      for (final pdf in pdfs)
        if (!p.equals(p.dirname(pdf.path), folder)) pdf.path,
    ];
    final moves = await mover.moveTo(wanted, folder);
    container.read(pdfSelectionProvider.notifier).clear();
    _refresh(container);
    if (moves.isEmpty) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.allPdfsMoveFailed)));
      return;
    }
    onFilesGone?.call();
    showActionMessage(
      messenger,
      text: moves.length == wanted.length
          ? l10n.allPdfsMoved(moves.length, name)
          : l10n.allPdfsMovedSome(moves.length, wanted.length, name),
      label: l10n.undo,
      onPressed: () async {
        final back = await mover.undo(moves);
        _refresh(container);
        if (back.length < moves.length) {
          messenger.showSnackBar(
            SnackBar(content: Text(l10n.allPdfsMoveBackFailed)),
          );
        }
      },
    );
  }

  /// The lists read the files again.
  static void _refresh(ProviderContainer container) {
    container.invalidate(allPdfsProvider);
    container.invalidate(folderContentsProvider);
  }

  /// Asks, then moves them to Android's trash (deleted for good after 30
  /// days). They come off Recent and Favourites; their reading places and
  /// notes stay, for if they're put back.
  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    List<PdfFileInfo> pdfs,
  ) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final library = ref.read(libraryRepositoryProvider);
    final source = ref.read(documentSourceProvider);
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.allPdfsDeleteTitle(pdfs.length)),
        content: Text(l10n.allPdfsDeleteBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.cancel),
          ),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.allPdfsDelete),
          ),
        ],
      ),
    );
    // Cancelled: still selected, to do something else with them.
    if (sure != true) return;
    try {
      final trashed = await source.trashFiles([
        for (final pdf in pdfs) pdf.path,
      ]);
      if (trashed.isEmpty) throw StateError('none of them went');
      for (final path in trashed) {
        await library.putAway(path);
      }
      ref.read(pdfSelectionProvider.notifier).clear();
      ref.invalidate(allPdfsProvider);
      ref.invalidate(folderContentsProvider);
      onFilesGone?.call();
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.allPdfsTrashed(trashed.length))),
      );
    } catch (e, stack) {
      ref.read(loggerProvider).error(e, stack, context: 'trash PDFs');
      messenger.showSnackBar(SnackBar(content: Text(l10n.allPdfsTrashFailed)));
    }
  }
}
