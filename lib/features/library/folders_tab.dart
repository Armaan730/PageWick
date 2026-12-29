import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../app/action_message.dart';
import '../../app/error_view.dart';
import '../../app/parts/grouped_row.dart';
import '../../app/parts/large_app_bar.dart';
import '../../app/parts/shape_badge.dart';
import '../../app/readable_width.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';
import '../../core/platform/document_source.dart';
import '../../core/platform/on_windows.dart';
import '../../core/platform/windows_document_source.dart'
    show withLibraryFolder;
import '../../core/storage/database.dart';
import '../../core/storage/settings_store.dart';
import '../../l10n/app_localizations.dart';
import 'all_pdfs.dart';
import 'folder_listing.dart';
import 'folder_browser.dart';
import 'folder_cards.dart';
import 'folder_overview.dart';
import 'folder_view.dart';
import 'home_cards.dart' show CardMetrics;
import 'pdf_grid.dart' show PdfFirstPage;
import 'pdf_groups.dart' show compareNames;
import 'pdf_row.dart';
import 'storage_access.dart';

/// The Folders tab: the folders that hold PDFs (counting their subfolders),
/// each with its newest first pages, how many PDFs and when the newest
/// changed. Pinned folders come first, then the others, then Storage (the
/// phone's storage itself, which opens on every folder) and any SD card;
/// PDFs kept outside any folder come last. On Windows the storages are the
/// folders the user chose, which can be added to and taken off here.
class FoldersTab extends ConsumerWidget {
  const FoldersTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final hasAccess = ref.watch(storageAccessProvider).value;
    final roots = ref.watch(storageRootsProvider);
    if (hasAccess == null || roots.isLoading && !roots.hasValue) {
      return const Center(child: CircularProgressIndicator());
    }
    if (!hasAccess) return const NoAccessView();
    final internal = [
      for (final root in roots.value ?? const <StorageRoot>[])
        if (root.kind != StorageKind.sdCard) root,
    ];
    if (internal.isEmpty) {
      return onWindows ? const NoAccessView() : const ErrorView();
    }
    final sdCards = [
      for (final r in roots.value!)
        if (r.kind == StorageKind.sdCard) r,
    ];

    return ref
        .watch(allPdfsProvider)
        .when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => ErrorView(message: l10n.folderReadError),
          data: (pdfs) => _list(context, ref, l10n, pdfs, internal, sdCards),
        );
  }

  Widget _list(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    List<PdfFileInfo> pdfs,
    List<StorageRoot> roots,
    List<StorageRoot> sdCards,
  ) {
    final library = ref.watch(libraryByPathProvider).value ?? const {};
    final sort = ref.watch(folderSortProvider);
    final overview = FolderOverview.ofAll(pdfs, [
      for (final root in roots) root.path,
    ]);
    // Pinned folders first, then the rest without them. A pinned folder
    // with no PDFs (gone, or emptied) isn't listed but stays pinned.
    final pinnedPaths = ref.watch(pinnedFoldersProvider);
    final pinned = sortFolders([
      for (final path in pinnedPaths)
        if (PdfFolder.within(path, pdfs) case final folder
            when folder.pdfs.isNotEmpty)
          folder,
    ], sort);
    final folders = sortFolders([
      for (final folder in overview.folders)
        if (!pinnedPaths.contains(folder.path)) folder,
    ], sort);
    // Where a pinned subfolder is: its parent's name, or the SD card.
    String? parentOf(String path) {
      final parent = p.dirname(path);
      if (roots.any(
        (r) => r.kind == StorageKind.internal && r.path == parent,
      )) {
        return null;
      }
      if (sdCards.any((card) => card.path == parent)) return l10n.sdCard;
      return p.basename(parent);
    }

    void togglePin(String path) =>
        ref.read(pinnedFoldersProvider.notifier).toggle(path);
    final loose = _sortLoose(overview.loose, sort);
    final metrics = PdfListMetrics.of(context);

    void open(String path, String title) => Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => FolderBrowserScreen(path: path)),
    );

    // The phone's storage itself, last: every folder, with or without PDFs.
    // Then each SD card. They open even without PDFs.
    final storages = [
      for (final root in [...roots, ...sdCards])
        (
          folder: PdfFolder(path: root.path, pdfs: pdfsUnder(pdfs, root.path)),
          title: storageLabel(l10n, root),
          icon: storageIcon(root),
        ),
    ];
    final chosen = onWindows
        ? ref.read(settingsStoreProvider).libraryFolders
        : const <String>[];

    final rows = <Widget>[
      if (pinned.isNotEmpty) ...[
        PdfGroupHeading(label: l10n.foldersPinned, metrics: metrics),
        _PinnedCards(
          cards: [
            for (final (i, folder) in pinned.indexed)
              PinnedFolderCard(
                folder: folder,
                parent: parentOf(folder.path),
                library: library,
                lilac: i.isOdd,
                onTap: () => open(folder.path, folder.name),
                onUnpin: () => togglePin(folder.path),
              ),
          ],
        ),
        PdfGroupHeading(label: l10n.foldersAll, metrics: metrics),
      ],
      for (final (i, tile) in [
        for (final (i, folder) in folders.indexed)
          FolderTile(
            leading: FolderBadge(index: i),
            title: folder.name,
            details: folderDetails(context, folder),
            onTap: () => open(folder.path, folder.name),
          ),
        for (final storage in storages)
          _Removable(
            tooltip: l10n.foldersRemove(storage.title),
            onRemove: chosen.contains(storage.folder.path)
                ? () => _remove(context, ref, storage.folder.path)
                : null,
            child: FolderTile(
              leading: ShapeBadge(
                icon: storage.icon,
                shape: BadgeShape.circle,
                size: 48,
              ),
              title: storage.title,
              details: folderDetails(context, storage.folder),
              onTap: () => open(storage.folder.path, storage.title),
            ),
          ),
        if (onWindows)
          FolderTile(
            leading: const ShapeBadge(
              icon: Icons.add,
              shape: BadgeShape.circle,
              size: 48,
            ),
            title: l10n.foldersAdd,
            details: l10n.foldersAddDetail,
            onTap: () => ref.read(storageAccessProvider.notifier).request(),
          ),
      ].indexed)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Tokens.space4),
          child: GroupedRow(
            index: i,
            count: folders.length + storages.length + (onWindows ? 1 : 0),
            child: tile,
          ),
        ),
    ];
    if (loose.isNotEmpty) {
      rows.add(PdfGroupHeading(label: l10n.foldersLoosePdfs, metrics: metrics));
      for (final (i, pdf) in loose.indexed) {
        rows.add(
          PdfRow(
            pdf: pdf,
            document: libraryRowFor(library, pdf),
            metrics: metrics,
            showFolder: roots.length > 1,
            index: i,
            count: loose.length,
          ),
        );
      }
    }

    return RefreshIndicator(
      onRefresh: () => ref.refresh(allPdfsProvider.future),
      child: ListView(
        padding: readableInsets(
          context,
          EdgeInsets.only(bottom: Tokens.space4 + dockInset(context)),
        ),
        children: rows,
      ),
    );
  }
}

/// Windows: takes a chosen folder out of the library. Its files stay.
Future<void> _remove(BuildContext context, WidgetRef ref, String folder) async {
  final l10n = AppLocalizations.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final settings = ref.read(settingsStoreProvider);
  // Undo comes later, when the row is gone.
  final container = ProviderScope.containerOf(context, listen: false);
  await ref.read(storageAccessProvider.notifier).removeFolder(folder);
  showActionMessage(
    messenger,
    text: l10n.foldersRemoved(p.basename(folder)),
    label: l10n.undo,
    onPressed: () async {
      await settings.setLibraryFolders(
        withLibraryFolder(settings.libraryFolders, folder),
      );
      container
        ..invalidate(storageRootsProvider)
        ..invalidate(storageAccessProvider);
    },
  );
}

/// A row with a button at its end that takes it off the list, if it has one.
class _Removable extends StatelessWidget {
  const _Removable({
    required this.tooltip,
    required this.onRemove,
    required this.child,
  });

  final String tooltip;
  final VoidCallback? onRemove;
  final Widget child;

  @override
  Widget build(BuildContext context) => onRemove == null
      ? child
      : Row(
          children: [
            Expanded(child: child),
            IconButton(
              icon: const Icon(Icons.close),
              tooltip: tooltip,
              onPressed: onRemove,
            ),
            const SizedBox(width: Tokens.space2),
          ],
        );
}

/// Folders' loose PDFs, in the tab's order.
List<PdfFileInfo> _sortLoose(List<PdfFileInfo> loose, FolderSort sort) =>
    sort == FolderSort.name
    ? ([...loose]..sort((a, b) => compareNames(a.name, b.name)))
    : loose;

/// The PDFs Folders lists outside any folder, for Select all.
List<PdfFileInfo> loosePdfs(WidgetRef ref) {
  final roots = [
    for (final StorageRoot root
        in ref.read(storageRootsProvider).value ?? const [])
      if (root.kind != StorageKind.sdCard) root.path,
  ];
  final pdfs = ref.read(allPdfsProvider).value ?? const [];
  return _sortLoose(
    FolderOverview.ofAll(pdfs, roots).loose,
    ref.read(folderSortProvider),
  );
}

/// Pinned folders two to a row, or one with large text; those side by side
/// are as tall as each other.
class _PinnedCards extends StatelessWidget {
  const _PinnedCards({required this.cards});

  final List<Widget> cards;

  @override
  Widget build(BuildContext context) {
    final perRow = CardMetrics(context).largeText ? 1 : 2;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Tokens.space4),
      child: Column(
        spacing: Tokens.space2,
        children: [
          for (var i = 0; i < cards.length; i += perRow)
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: Tokens.space2,
                children: [
                  for (var j = i; j < i + perRow; j++)
                    Expanded(
                      child: j < cards.length
                          ? cards[j]
                          : const SizedBox.shrink(),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// "8 PDFs, newest Dec 11", with the folder it's in for a pinned subfolder.
String folderDetails(BuildContext context, PdfFolder folder, {String? parent}) {
  final l10n = AppLocalizations.of(context);
  final count = folder.pdfs.length;
  return switch ((folder.newest, parent)) {
    (null, _) => l10n.foldersNoPdfs,
    (final DateTime newest, null) => l10n.foldersPdfCount(
      count,
      _shortDate(context, newest),
    ),
    (final DateTime newest, final String parent) => l10n.foldersPdfCountIn(
      count,
      _shortDate(context, newest),
      parent,
    ),
  };
}

/// "Dec 11" this year, "Dec 11, 2025" before.
String _shortDate(BuildContext context, DateTime date) {
  final locale = Localizations.localeOf(context).toLanguageTag();
  return date.year == DateTime.now().year
      ? DateFormat.MMMd(locale).format(date)
      : DateFormat.yMMMd(locale).format(date);
}

/// Up to three first pages, 34 by 48, behind each other: the newest in
/// front at the start, each older one a little further along, higher and
/// turned. Pictures only; the row says what they are.
class FolderFan extends StatelessWidget {
  const FolderFan({super.key, required this.pdfs, required this.library});

  static const _pageWidth = 34.0;
  static const _pageHeight = 48.0;
  static const _step = 6.0;
  static const width = _pageWidth + 2 * _step;
  static const height = 56.0;

  /// Newest first.
  final List<PdfFileInfo> pdfs;
  final Map<String, List<Document>> library;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // The oldest is drawn first, so the newest lies on top.
          for (var i = pdfs.length - 1; i >= 0; i--)
            PositionedDirectional(
              start: i * _step,
              top: (2 - i) * (height - _pageHeight) / 2,
              child: Transform.rotate(
                angle: i * 3 * math.pi / 180,
                child: PdfFirstPage(
                  pdf: pdfs[i],
                  saved: libraryRowFor(library, pdfs[i])?.thumbPath,
                  builder: (path) => _FanPage(path: path),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// One page of a fan: white with a thin border, so the pages behind it
/// don't show through before its picture is drawn.
class _FanPage extends StatelessWidget {
  const _FanPage({required this.path});

  final String? path;

  @override
  Widget build(BuildContext context) {
    final decor = PageWickDecor.of(context);
    final radius = BorderRadius.circular(Tokens.radiusSmall);
    final path = this.path;
    return Container(
      width: FolderFan._pageWidth,
      height: FolderFan._pageHeight,
      decoration: BoxDecoration(color: Colors.white, borderRadius: radius),
      foregroundDecoration: BoxDecoration(
        borderRadius: radius,
        border: Border.all(color: decor.thumbnailBorder),
      ),
      child: path == null
          ? null
          : ClipRRect(
              borderRadius: radius,
              child: Image.file(
                File(path),
                fit: BoxFit.cover,
                alignment: Alignment.topCenter,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            ),
    );
  }
}
