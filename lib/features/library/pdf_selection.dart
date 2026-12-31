import 'dart:async';

import 'package:flutter/services.dart' show HardwareKeyboard;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../app/action_message.dart';
import '../../app/parts/floating_dock.dart';
import '../../app/parts/large_app_bar.dart';
import '../../app/parts/pop.dart';
import '../../app/parts/shape_badge.dart';
import '../../core/platform/document_source.dart';
import '../../core/platform/on_windows.dart';
import '../../core/util/logger.dart';
import '../../l10n/app_localizations.dart';
import '../combine/combine_screen.dart';
import '../reader/page_export.dart' show sharePdfs;
import '../tabs/pdf_tabs.dart';
import '../tools/floating_tool.dart';
import 'all_pdfs.dart' show allPdfsProvider;
import 'folder_listing.dart' show folderContentsProvider;
import 'folder_view.dart' show formatBytes;
import 'library_repository.dart';
import 'move_to_screen.dart';
import 'pdf_mover.dart';
import 'recent_list.dart' show recentFileExistsProvider;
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

  /// The last click on Windows, to tell a double one.
  (PdfFileInfo, DateTime)? _clicked;

  /// Windows: a click picks [pdf] alone, or with Ctrl adds or removes it. A
  /// second one straight after opens it.
  void click(PdfFileInfo pdf, {required VoidCallback open}) {
    if (HardwareKeyboard.instance.isControlPressed) return toggle(pdf);
    final now = DateTime.now();
    final again = switch (_clicked) {
      (final last, final at) =>
        last == pdf && now.difference(at) < const Duration(milliseconds: 500),
      null => false,
    };
    // A third click doesn't open it once more.
    _clicked = again ? null : (pdf, now);
    state = [pdf];
    if (again) open();
  }

  /// The files have been read again, [before] and [now]: what's picked is
  /// picked as it is now, without what has gone.
  void follow(List<PdfFileInfo> before, List<PdfFileInfo> now) {
    if (state.isEmpty) return;
    final byPath = {for (final pdf in now) pdf.path: pdf};
    final gone = {
      for (final pdf in before)
        if (!byPath.containsKey(pdf.path)) pdf.path,
    };
    state = [
      for (final pdf in state)
        if (!gone.contains(pdf.path)) byPath[pdf.path] ?? pdf,
    ];
  }
}

final pdfSelectionProvider = NotifierProvider<PdfSelection, List<PdfFileInfo>>(
  PdfSelection.new,
);

/// PDFs on their way to another folder: which one of how many. Null when
/// none are, and for the first moment, since within one storage a move is
/// over at once; to or from an SD card the files are copied.
typedef PdfsMoving = ({int number, int count});

class PdfsMovingNotifier extends Notifier<PdfsMoving?> {
  static const delay = Duration(milliseconds: 300);

  @override
  PdfsMoving? build() => null;

  /// Runs [move], showing how far it is once it has taken [delay].
  Future<T> during<T>(
    int count,
    Future<T> Function(void Function(int number) onStart) move,
  ) async {
    var at = 1;
    var shown = false;
    void show() {
      if (shown) state = (number: at, count: count);
    }

    final timer = Timer(delay, () {
      shown = true;
      show();
    });
    try {
      return await move((number) {
        at = number;
        show();
      });
    } finally {
      timer.cancel();
      state = null;
    }
  }
}

final pdfsMovingProvider = NotifierProvider<PdfsMovingNotifier, PdfsMoving?>(
  PdfsMovingNotifier.new,
);

/// Hands PDFs to Android's share sheet. A provider so tests can see what
/// would be shared.
final shareFilesProvider =
    Provider<Future<void> Function(List<({String path, String name})> files)>(
      (ref) => sharePdfs,
    );

/// What a tap on a PDF in All PDFs does: open it, or while selecting, add
/// or remove it. On Windows a click selects it, for the panel beside it.
void tapPdf(WidgetRef ref, PdfFileInfo pdf, {required VoidCallback open}) {
  if (onWindows) {
    return ref.read(pdfSelectionProvider.notifier).click(pdf, open: open);
  }
  if (ref.read(pdfSelectionProvider).isEmpty) return open();
  ref.read(pdfSelectionProvider.notifier).toggle(pdf);
}

/// Holding a PDF starts selecting with it (or adds or removes it).
void holdPdf(WidgetRef ref, PdfFileInfo pdf) =>
    ref.read(pdfSelectionProvider.notifier).toggle(pdf);

/// On a PDF's first page: a check once it's [selected]. The row or card
/// changes colour.
class SelectedCover extends StatelessWidget {
  const SelectedCover({super.key, required this.pdf, required this.selected});

  final PdfFileInfo pdf;
  final bool selected;

  @override
  Widget build(BuildContext context) => Pop(
    key: ValueKey(pdf.path),
    on: selected,
    child: !selected
        ? const SizedBox.shrink()
        : const Center(
            child: ShapeBadge(
              icon: Icons.check,
              shape: BadgeShape.bright,
              size: 32,
            ),
          ),
  );
}

/// The top of the screen while selecting: Stop selecting, how many PDFs are
/// selected and how big they are, and Select all, which picks what [all]
/// gives.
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

/// Takes the dock's place while selecting (All PDFs, Folders, inside a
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
    // Nothing else while files are being copied.
    if (ref.watch(pdfsMovingProvider) case (:final number, :final count)) {
      return DockProgress(l10n.allPdfsMoving(number, count));
    }
    final selected = ref.watch(pdfSelectionProvider);
    final actions = [
      BarAction(
        icon: Icons.library_add_outlined,
        label: l10n.allPdfsCombine,
        // Dimmed until there are two, and says why when tapped.
        disabledReason: selected.length < 2
            ? l10n.allPdfsCombineNeedsTwo
            : null,
        onTap: () => combineSelected(context, ref, selected),
      ),
      BarAction(
        icon: Icons.share_outlined,
        label: l10n.allPdfsShare,
        onTap: () => shareSelected(context, ref, selected),
      ),
      BarAction(
        icon: Icons.drive_file_move_outline,
        label: l10n.allPdfsMove,
        onTap: () =>
            moveSelected(context, ref, selected, onFilesGone: onFilesGone),
      ),
      BarAction(
        icon: Icons.delete_outline,
        label: l10n.allPdfsDelete,
        onTap: () =>
            deleteSelected(context, ref, selected, onFilesGone: onFilesGone),
      ),
    ];

    return FloatingDock(
      label: l10n.selectionToolsLabel,
      tools: dockTools(actions),
    );
  }
}

/// Combine PDFs with [pdfs], in the order they were picked.
void combineSelected(
  BuildContext context,
  WidgetRef ref,
  List<PdfFileInfo> pdfs,
) {
  ref.read(pdfSelectionProvider.notifier).clear();
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => CombineScreen(paths: [for (final pdf in pdfs) pdf.path]),
    ),
  );
}

/// Hands [pdfs] to other apps.
Future<void> shareSelected(
  BuildContext context,
  WidgetRef ref,
  List<PdfFileInfo> pdfs,
) async {
  final share = ref.read(shareFilesProvider);
  // Read before clearing: the bar, and its ref, go with the selection.
  final logger = ref.read(loggerProvider);
  // On Windows the panel beside the list goes on showing them.
  if (!onWindows) ref.read(pdfSelectionProvider.notifier).clear();
  try {
    await share([for (final pdf in pdfs) (path: pdf.path, name: pdf.name)]);
  } catch (e, stack) {
    logger.error(e, stack, context: 'share PDFs');
  }
}

/// Asks where (every folder), then moves them there at once, with Undo.
/// Their rows in the library follow them.
Future<void> moveSelected(
  BuildContext context,
  WidgetRef ref,
  List<PdfFileInfo> pdfs, {
  VoidCallback? onFilesGone,
}) async {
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
  final moves = await container
      .read(pdfsMovingProvider.notifier)
      .during(
        wanted.length,
        (onStart) => mover.moveTo(wanted, folder, onStart: onStart),
      );
  final tabs = container.read(pdfTabsProvider.notifier)..follow(moves);
  container.read(pdfSelectionProvider.notifier).clear();
  refreshLibrary(container);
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
      tabs.follow(back);
      refreshLibrary(container);
      if (back.length < moves.length) {
        messenger.showSnackBar(
          SnackBar(content: Text(l10n.allPdfsMoveBackFailed)),
        );
      }
    },
  );
}

/// The lists read the files again.
void refreshLibrary(ProviderContainer container) {
  container.invalidate(allPdfsProvider);
  container.invalidate(folderContentsProvider);
  container.invalidate(recentFileExistsProvider);
}

/// Asks, then moves them to Android's trash (deleted for good after 30
/// days). They come off Recent and Favourites; their reading places and
/// notes stay, for if they're put back.
Future<void> deleteSelected(
  BuildContext context,
  WidgetRef ref,
  List<PdfFileInfo> pdfs, {
  VoidCallback? onFilesGone,
}) async {
  final l10n = AppLocalizations.of(context);
  final messenger = ScaffoldMessenger.of(context);
  // As in moveSelected: Back can take the bar away before the files are gone.
  final container = ProviderScope.containerOf(context, listen: false);
  final library = container.read(libraryRepositoryProvider);
  final source = container.read(documentSourceProvider);
  final sure = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(l10n.allPdfsDeleteTitle(pdfs.length)),
      content: Text(
        onWindows ? l10n.allPdfsDeleteBodyWindows : l10n.allPdfsDeleteBody,
      ),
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
  // Open in a tab, one may have a form being filled in.
  final tabs = container.read(pdfTabsProvider.notifier);
  if (!await tabs.mayChange([for (final pdf in pdfs) pdf.path])) return;
  try {
    final trashed = await source.trashFiles([for (final pdf in pdfs) pdf.path]);
    if (trashed.isEmpty) throw StateError('none of them went');
    for (final path in trashed) {
      tabs.gone(path);
      await library.putAway(path);
    }
    container.read(pdfSelectionProvider.notifier).clear();
    refreshLibrary(container);
    onFilesGone?.call();
    messenger.showSnackBar(
      SnackBar(
        content: Text(switch (trashed.length == pdfs.length) {
          true when onWindows => l10n.allPdfsRecycled(trashed.length),
          true => l10n.allPdfsTrashed(trashed.length),
          _ when onWindows => l10n.allPdfsRecycledSome(
            trashed.length,
            pdfs.length,
          ),
          _ => l10n.allPdfsTrashedSome(trashed.length, pdfs.length),
        }),
      ),
    );
  } catch (e, stack) {
    container.read(loggerProvider).error(e, stack, context: 'trash PDFs');
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          onWindows ? l10n.allPdfsRecycleFailed : l10n.allPdfsTrashFailed,
        ),
      ),
    );
  }
}
