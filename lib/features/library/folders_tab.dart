import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../app/error_view.dart';
import '../../app/parts/grouped_row.dart';
import '../../app/parts/large_app_bar.dart';
import '../../app/parts/shape_badge.dart';
import '../../app/readable_width.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';
import '../../core/platform/document_source.dart';
import '../../core/storage/database.dart';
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
/// PDFs kept outside any folder come last.
class FoldersTab extends ConsumerWidget {
  const FoldersTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final hasAccess = ref.watch(storageAccessProvider).value;
    final roots = ref.watch(storageRootsProvider);
    if (hasAccess == null || roots.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (!hasAccess) return const NoAccessView();
    final internal = [
      for (final root in roots.value ?? const <StorageRoot>[])
        if (root.kind == StorageKind.internal) root,
    ];
    if (internal.isEmpty) return const ErrorView();
    final root = internal.first.path;
    final sdCards = [
      for (final r in roots.value!)
        if (r.kind == StorageKind.sdCard) r,
    ];

    return ref
        .watch(allPdfsProvider)
        .when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => ErrorView(message: l10n.folderReadError),
          data: (pdfs) => _list(context, ref, l10n, pdfs, root, sdCards),
        );
  }

  Widget _list(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    List<PdfFileInfo> pdfs,
    String root,
    List<StorageRoot> sdCards,
  ) {
    final library = ref.watch(libraryByPathProvider).value ?? const {};
    final sort = ref.watch(folderSortProvider);
    final overview = FolderOverview.of(pdfs, root);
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
      if (parent == root) return null;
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
      (
        folder: PdfFolder(path: root, pdfs: pdfsUnder(pdfs, root)),
        title: l10n.phoneStorage,
        icon: Icons.smartphone_outlined,
      ),
      for (final card in sdCards)
        (
          folder: PdfFolder(path: card.path, pdfs: pdfsUnder(pdfs, card.path)),
          title: l10n.sdCard,
          icon: Icons.sd_card_outlined,
        ),
    ];

    final floating = PageWickDecor.of(context).floatingBars;
    final rows = floating
        ? <Widget>[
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
                FolderTile(
                  leading: ShapeBadge(
                    icon: storage.icon,
                    shape: BadgeShape.circle,
                    size: 48,
                  ),
                  title: storage.title,
                  details: folderDetails(context, storage.folder),
                  onTap: () => open(storage.folder.path, storage.title),
                ),
            ].indexed)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: Tokens.space4),
                child: GroupedRow(
                  index: i,
                  count: folders.length + storages.length,
                  child: tile,
                ),
              ),
          ]
        : <Widget>[
            if (pinned.isNotEmpty) ...[
              PdfGroupHeading(label: l10n.foldersPinned, metrics: metrics),
              for (final folder in pinned)
                FolderRow(
                  folder: folder,
                  title: folder.name,
                  parent: parentOf(folder.path),
                  library: library,
                  pinned: true,
                  onPin: () => togglePin(folder.path),
                  onTap: () => open(folder.path, folder.name),
                ),
              PdfGroupHeading(label: l10n.foldersAll, metrics: metrics),
            ],
            for (final folder in folders)
              FolderRow(
                folder: folder,
                title: folder.name,
                library: library,
                pinned: false,
                onPin: () => togglePin(folder.path),
                onTap: () => open(folder.path, folder.name),
              ),
            for (final storage in storages)
              FolderRow(
                folder: storage.folder,
                title: storage.title,
                icon: storage.icon,
                library: library,
                onTap: () => open(storage.folder.path, storage.title),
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
            showFolder: false,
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
          EdgeInsets.only(
            top: floating ? 0 : Tokens.space2,
            bottom: floating ? Tokens.space4 + dockInset(context) : 0,
          ),
        ),
        children: rows,
      ),
    );
  }
}

/// Folders' loose PDFs, in the tab's order.
List<PdfFileInfo> _sortLoose(List<PdfFileInfo> loose, FolderSort sort) =>
    sort == FolderSort.name
    ? ([...loose]..sort((a, b) => compareNames(a.name, b.name)))
    : loose;

/// The PDFs Folders lists outside any folder, for Select all.
List<PdfFileInfo> loosePdfs(WidgetRef ref) {
  final root = [
    for (final root in ref.read(storageRootsProvider).value ?? const [])
      if (root.kind == StorageKind.internal) root.path,
  ].firstOrNull;
  if (root == null) return const [];
  final pdfs = ref.read(allPdfsProvider).value ?? const [];
  return _sortLoose(
    FolderOverview.of(pdfs, root).loose,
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

/// A folder: its three newest first pages fanned, its name, how many PDFs
/// it holds with when the newest changed, and a pin. Without PDFs: a plain
/// icon and "No PDFs".
class FolderRow extends StatelessWidget {
  const FolderRow({
    super.key,
    required this.folder,
    required this.title,
    required this.library,
    required this.onTap,
    this.parent,
    this.pinned,
    this.onPin,
    this.icon = Icons.folder_outlined,
  });

  final PdfFolder folder;
  final String title;
  final Map<String, List<Document>> library;
  final VoidCallback? onTap;

  /// The folder it's in, for a pinned subfolder; null just under the top.
  final String? parent;

  /// Whether it's pinned; null for no pin (Storage, an SD card).
  final bool? pinned;
  final VoidCallback? onPin;

  /// Shown in place of the pages when there are none.
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final soft = theme.colorScheme.onSurfaceVariant;
    final details = folderDetails(context, folder, parent: parent);
    final pinned = this.pinned;
    final row = MergeSemantics(
      child: Semantics(
        button: onTap != null,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: EdgeInsetsDirectional.fromSTEB(
              Tokens.space4,
              Tokens.space2,
              pinned == null ? Tokens.space6 : Tokens.space2,
              Tokens.space2,
            ),
            child: Row(
              children: [
                SizedBox(
                  width: FolderFan.width,
                  height: FolderFan.height,
                  child: folder.pdfs.isEmpty
                      ? Icon(icon, color: soft)
                      : FolderFan(
                          pdfs: folder.pdfs.take(3).toList(),
                          library: library,
                        ),
                ),
                const SizedBox(width: Tokens.space4),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          color: folder.pdfs.isEmpty && onTap == null
                              ? soft
                              : theme.colorScheme.onSurface,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        details,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: soft,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (pinned == null) return row;
    return Row(
      children: [
        Expanded(child: row),
        IconButton(
          isSelected: pinned,
          icon: Icon(
            Icons.push_pin_outlined,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          selectedIcon: Icon(Icons.push_pin, color: theme.colorScheme.primary),
          tooltip: pinned ? l10n.foldersUnpin(title) : l10n.foldersPin(title),
          onPressed: onPin,
        ),
        const SizedBox(width: Tokens.space4),
      ],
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
    final radius = BorderRadius.circular(decor.thumbnailRadius);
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
