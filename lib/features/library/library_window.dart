import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../app/action_message.dart';
import '../../app/error_view.dart';
import '../../app/parts/floating_panel.dart' show roundButtons;
import '../../app/parts/large_app_bar.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';
import '../../core/platform/document_source.dart';
import '../../core/platform/windows_document_source.dart'
    show withLibraryFolder;
import '../../core/storage/database.dart';
import '../../core/storage/settings_store.dart';
import '../../l10n/app_localizations.dart';
import '../settings/settings_screen.dart';
import 'all_pdfs.dart';
import 'folder_browser.dart' show folderPdfs;
import 'folder_listing.dart';
import 'folder_overview.dart';
import 'folder_view.dart' show NoAccessView, browseForPdf;
import 'home_cards.dart' show CardProgress;
import 'home_screen.dart' show startNewPdf;
import 'home_tab.dart';
import 'new_pdf_menu.dart' show NewPdf;
import 'pdf_details.dart';
import 'pdf_grid.dart';
import 'pdf_selection.dart';
import 'pdf_table.dart';
import 'recent_list.dart' show recentFileExistsProvider;
import 'storage_access.dart';

/// The library on Windows: its places down the side, the PDFs of the one
/// chosen as a table or a grid, and the selected PDF beside them. In a
/// narrower window the details open over the list, and the side shows only
/// icons.
class LibraryWindow extends ConsumerStatefulWidget {
  const LibraryWindow({super.key});

  /// From this width the details stay beside the list, and from this one the
  /// side has names.
  static const detailsFrom = 1080.0;
  static const namesFrom = 840.0;

  @override
  ConsumerState<LibraryWindow> createState() => _LibraryWindowState();
}

class _LibraryWindowState extends ConsumerState<LibraryWindow> {
  static const _home = 'home';

  /// Home, or what's listed: one of [AllPdfsShow]'s.
  String _place = _home;

  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  final _scaffold = GlobalKey<ScaffoldState>();

  /// Whether another screen or a menu is over the library.
  bool _covered = false;

  /// The folder shown, if one is.
  String? get _folder => AllPdfsShow.folderOf(_place);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final covered = !(ModalRoute.isCurrentOf(context) ?? true);
    // What was over it may have saved a new PDF, and there's no pulling to
    // refresh with a mouse.
    if (_covered && !covered) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _refresh();
      });
    }
    _covered = covered;
  }

  @override
  void dispose() {
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _refresh() =>
      refreshLibrary(ProviderScope.containerOf(context, listen: false));

  void _go(String place) {
    if (place == _place) return;
    ref.read(pdfSelectionProvider.notifier).clear();
    _search.clear();
    setState(() => _place = place);
  }

  void _find() {
    if (_place == _home) _go(AllPdfsShow.all);
    // Once the field is there.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _searchFocus.requestFocus();
    });
  }

  /// Escape: stops selecting, then searching.
  void _escape() {
    if (ref.read(pdfSelectionProvider).isNotEmpty) {
      ref.read(pdfSelectionProvider.notifier).clear();
    } else {
      setState(_search.clear);
      _searchFocus.unfocus();
    }
  }

  /// Opens a PDF from anywhere, in a chosen folder or not.
  Future<void> _openPdf() async {
    final path = await browseForPdf(
      context,
      ref,
      title: AppLocalizations.of(context).openPdf,
    );
    if (path != null && mounted) await openPdfAt(context, path);
  }

  void _openSettings() => Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => const SettingsScreen()));

  /// Takes a chosen folder out of the library. Its files stay.
  Future<void> _removeFolder(String folder) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final settings = ref.read(settingsStoreProvider);
    final container = ProviderScope.containerOf(context, listen: false);
    _go(AllPdfsShow.all);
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

  /// After a move or delete: a folder with nothing left in it closes back to
  /// its parent, except one that was chosen.
  Future<void> _closeIfEmpty() async {
    final folder = _folder;
    if (folder == null || _isRoot(folder)) return;
    final List<FolderEntry> entries;
    try {
      entries = await ref.read(folderContentsProvider(folder).future);
    } catch (_) {
      return;
    }
    if (mounted && folder == _folder && entries.isEmpty) {
      _go(AllPdfsShow.folder(p.dirname(folder)));
    }
  }

  bool _isRoot(String folder) =>
      (ref.read(storageRootsProvider).value ?? const []).any(
        (root) => root.path == folder,
      );

  /// Favourites: the listed ones, and any opened from outside the chosen
  /// folders whose file is still there.
  List<PdfFileInfo> _favourites(
    List<PdfFileInfo> all,
    Map<String, List<Document>> library,
  ) {
    final byPath = {for (final pdf in all) pdf.path: pdf};
    return [
      for (final pdf in all)
        if (showsPdf(AllPdfsShow.favourites, pdf, library)) pdf,
      for (final rows in library.values)
        for (final row in rows)
          if (row.isFavorite &&
              !byPath.containsKey(row.path) &&
              (ref.watch(recentFileExistsProvider(row.path)).value ?? false))
            PdfFileInfo(
              path: row.path,
              name: row.displayName,
              sizeBytes: row.sizeBytes,
              modified: row.mtime,
            ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final width = MediaQuery.sizeOf(context).width;
    final scheme = Theme.of(context).colorScheme;
    final all = ref.watch(allPdfsProvider).value ?? const <PdfFileInfo>[];
    final library = ref.watch(libraryByPathProvider).value ?? const {};
    final favourites = _favourites(all, library);
    ref.listen(allPdfsProvider, (before, now) {
      if ((before?.value, now.value) case (final before?, final now?)) {
        ref.read(pdfSelectionProvider.notifier).follow(before, now);
      }
    });

    final listing = _place == _home
        ? null
        : _listing(all: all, library: library, favourites: favourites);
    final detailsBeside = width >= LibraryWindow.detailsFrom;
    final details = PdfDetails(onFilesGone: _closeIfEmpty);

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyF, control: true): _find,
        const SingleActivator(LogicalKeyboardKey.keyO, control: true): _openPdf,
        const SingleActivator(LogicalKeyboardKey.f5): _refresh,
        const SingleActivator(LogicalKeyboardKey.escape): _escape,
        if (listing != null)
          const SingleActivator(LogicalKeyboardKey.keyA, control: true): () =>
              ref.read(pdfSelectionProvider.notifier).addAll(listing.pdfs),
      },
      // Keeps the focus in here, so that the shortcuts work from the start.
      child: FocusScope(
        autofocus: true,
        child: Scaffold(
          key: _scaffold,
          endDrawer: detailsBeside || listing == null
              ? null
              : Drawer(
                  width: 300,
                  backgroundColor: scheme.surfaceContainerLowest,
                  child: SafeArea(child: details),
                ),
          body: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Side(
                place: _place,
                home: _home,
                onGo: _go,
                named: width >= LibraryWindow.namesFrom,
                all: all,
                favourites: favourites.length,
                notOpened: all
                    .where(
                      (pdf) => showsPdf(AllPdfsShow.notOpened, pdf, library),
                    )
                    .length,
                onOpenPdf: _openPdf,
                onSettings: _openSettings,
              ),
              Expanded(
                child: _Panel(
                  child: listing == null
                      ? _homeView(l10n)
                      : _list(l10n, listing, library, detailsBeside),
                ),
              ),
              if (detailsBeside && listing != null)
                SizedBox(width: 288, child: _Panel(child: details)),
            ],
          ),
        ),
      ),
    );
  }

  /// Home as on a phone, in a column that isn't too wide to take in.
  Widget _homeView(AppLocalizations l10n) => LayoutBuilder(
    builder: (context, constraints) {
      final width = math.min(constraints.maxWidth, 1000.0);
      return Center(
        child: SizedBox(
          width: width,
          child: MediaQuery(
            // Its lists ask how wide the screen is, to keep to the middle of a
            // wide one. Here they fill the column.
            data: MediaQuery.of(context).copyWith(
              size: Size(
                math.min(width, Tokens.readableWidth),
                constraints.maxHeight,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 18, 16, 12),
                  child: _PlaceTitle(l10n.tabHome),
                ),
                Expanded(
                  child: HomeTab(onBrowseFolders: () => _go(AllPdfsShow.all)),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );

  /// What the place chosen holds, sorted, and only what's searched for.
  _Listing _listing({
    required List<PdfFileInfo> all,
    required Map<String, List<Document>> library,
    required List<PdfFileInfo> favourites,
  }) {
    final sort = ref.watch(allPdfsSortProvider);
    final query = _search.text;
    final folder = _folder;
    if (folder == null) {
      final pdfs = switch (_place) {
        AllPdfsShow.favourites => favourites,
        AllPdfsShow.notOpened => [
          for (final pdf in all)
            if (showsPdf(AllPdfsShow.notOpened, pdf, library)) pdf,
        ],
        _ => all,
      };
      return _Listing(
        state: ref.watch(allPdfsProvider),
        pdfs: filterAndSortPdfs(pdfs, query, sort),
      );
    }
    final contents = ref.watch(folderContentsProvider(folder));
    // Searching looks in the subfolders too.
    if (query.trim().isNotEmpty) {
      return _Listing(
        state: contents,
        pdfs: filterAndSortPdfs(pdfsUnder(all, folder), query, sort),
      );
    }
    final entries = contents.value ?? const <FolderEntry>[];
    return _Listing(
      state: contents,
      folders: sortFolders([
        for (final entry in entries)
          if (entry.isDirectory) PdfFolder.within(entry.path, all),
      ], sort == AllPdfsSort.date ? FolderSort.date : FolderSort.name),
      pdfs: filterAndSortPdfs(
        folderPdfs(entries, all, FolderSort.name),
        '',
        sort,
      ),
    );
  }

  Widget _list(
    AppLocalizations l10n,
    _Listing listing,
    Map<String, List<Document>> library,
    bool detailsBeside,
  ) {
    final hasAccess = ref.watch(storageAccessProvider).value ?? true;
    final query = _search.text.trim();
    final empty = query.isNotEmpty
        ? l10n.allPdfsNoMatch(query)
        : _folder != null
        ? l10n.folderEmpty
        : switch (_place) {
            AllPdfsShow.favourites => l10n.windowNoFavourites,
            AllPdfsShow.notOpened
                when ref.watch(allPdfsProvider).value?.isNotEmpty ?? false =>
              l10n.allPdfsAllOpenedWindows,
            _ => l10n.allPdfsEmptyWindows,
          };
    final Widget body;
    if (!hasAccess && _place != AllPdfsShow.favourites) {
      body = const NoAccessView();
    } else if (listing.state.hasError) {
      body = ErrorView(message: l10n.folderReadError);
    } else if (!listing.state.hasValue) {
      body = const Center(child: CircularProgressIndicator());
    } else if (listing.folders.isEmpty && listing.pdfs.isEmpty) {
      body = Padding(
        padding: const EdgeInsets.all(Tokens.space8),
        child: Align(
          alignment: Alignment.topCenter,
          child: Text(empty, textAlign: TextAlign.center),
        ),
      );
    } else if (ref.watch(allPdfsGridProvider)) {
      body = _Grid(
        listing: listing,
        library: library,
        onOpenFolder: (path) => _go(AllPdfsShow.folder(path)),
      );
    } else {
      body = PdfTable(
        folders: listing.folders,
        pdfs: listing.pdfs,
        library: library,
        onOpenFolder: (path) => _go(AllPdfsShow.folder(path)),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
      child: Column(
        children: [
          _header(l10n, detailsBeside),
          const SizedBox(height: Tokens.space2),
          Expanded(child: body),
        ],
      ),
    );
  }

  /// The place's name with Search, Sort and the view switch; for a folder
  /// also the way up, and Pin, or Take off the list for a chosen one.
  Widget _header(AppLocalizations l10n, bool detailsBeside) {
    final folder = _folder;
    final roots = ref.watch(storageRootsProvider).value ?? const [];
    final chosen = ref.read(settingsStoreProvider).libraryFolders;
    final pinned = ref.watch(pinnedFoldersProvider);
    final title = folder != null
        ? folderLabel(l10n, roots, folder)
        : switch (_place) {
            AllPdfsShow.favourites => l10n.favouritesTitle,
            AllPdfsShow.notOpened => l10n.allPdfsShowNotOpened,
            _ => l10n.tabAllPdfs,
          };
    final isRoot = roots.any((root) => root.path == folder);
    final picked = ref.watch(pdfSelectionProvider).isNotEmpty;

    return LayoutBuilder(
      builder: (context, constraints) {
        final search = TextField(
          controller: _search,
          focusNode: _searchFocus,
          onChanged: (_) => setState(() {}),
          decoration: _searchLook(context, l10n),
        );
        // The search box goes under the name when it doesn't fit beside it
        // and the buttons.
        final name = TextPainter(
          text: TextSpan(text: title, style: _PlaceTitle.styleOf(context)),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          maxLines: 1,
        )..layout();
        final buttons =
            2 +
            (folder != null && !isRoot ? 2 : 0) +
            (chosen.contains(folder) ? 1 : 0) +
            (detailsBeside ? 0 : 1);
        final room =
            constraints.maxWidth -
            math.min(name.width, 220) -
            buttons * (48 + Tokens.space2) -
            2 * Tokens.space2;
        name.dispose();
        final wide =
            room >= 190 * MediaQuery.textScalerOf(context).scale(16) / 16;
        return IconButtonTheme(
          data: roundButtons(context),
          child: Column(
            spacing: Tokens.space2,
            children: [
              Row(
                spacing: Tokens.space2,
                children: [
                  if (folder != null && !isRoot)
                    IconButton(
                      icon: const Icon(Icons.arrow_upward),
                      tooltip: l10n.windowUpTo(
                        folderLabel(l10n, roots, p.dirname(folder)),
                      ),
                      onPressed: () =>
                          _go(AllPdfsShow.folder(p.dirname(folder))),
                    ),
                  Expanded(child: _PlaceTitle(title)),
                  if (wide) SizedBox(width: math.min(room, 250), child: search),
                  if (folder != null && !isRoot)
                    IconButton(
                      isSelected: pinned.contains(folder),
                      icon: const Icon(Icons.push_pin_outlined),
                      selectedIcon: const Icon(Icons.push_pin),
                      tooltip: pinned.contains(folder)
                          ? l10n.foldersUnpin(title)
                          : l10n.foldersPin(title),
                      onPressed: () => ref
                          .read(pinnedFoldersProvider.notifier)
                          .toggle(folder),
                    ),
                  if (chosen.contains(folder))
                    IconButton(
                      icon: const Icon(Icons.playlist_remove),
                      tooltip: l10n.foldersRemove(title),
                      onPressed: () => _removeFolder(folder!),
                    ),
                  const AllPdfsSortButton(),
                  const PdfViewSwitch(),
                  if (!detailsBeside)
                    IconButton(
                      icon: const Icon(Icons.info_outline),
                      tooltip: l10n.windowShowDetails,
                      onPressed: picked
                          ? () => _scaffold.currentState?.openEndDrawer()
                          : null,
                    ),
                ],
              ),
              if (!wide) search,
            ],
          ),
        );
      },
    );
  }

  InputDecoration _searchLook(BuildContext context, AppLocalizations l10n) {
    final scheme = Theme.of(context).colorScheme;
    OutlineInputBorder edge(Color color, double width) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(22),
      borderSide: BorderSide(color: color, width: width),
    );
    return InputDecoration(
      hintText: l10n.windowSearchHint,
      hintStyle: TextStyle(color: scheme.onSurfaceVariant),
      prefixIcon: Icon(Icons.search, color: scheme.onSurfaceVariant),
      suffixIcon: _search.text.isEmpty
          ? null
          : IconButton(
              icon: const Icon(Icons.clear),
              style: IconButton.styleFrom(backgroundColor: Colors.transparent),
              tooltip: l10n.allPdfsClearSearch,
              onPressed: () => setState(_search.clear),
            ),
      filled: true,
      fillColor: scheme.surfaceContainer,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(vertical: 12),
      enabledBorder: edge(Colors.transparent, 0),
      focusedBorder: edge(scheme.primary, 2),
    );
  }
}

/// The PDFs of a place, and its subfolders when it's a folder.
class _Listing {
  const _Listing({
    required this.state,
    this.folders = const [],
    required this.pdfs,
  });

  /// Whether they have been read.
  final AsyncValue<Object?> state;
  final List<PdfFolder> folders;
  final List<PdfFileInfo> pdfs;
}

class _PlaceTitle extends StatelessWidget {
  const _PlaceTitle(this.name);

  final String name;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(
      name,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: styleOf(context),
    ),
  );

  static TextStyle styleOf(BuildContext context) =>
      largeTitleStyle(context).copyWith(fontSize: 28);
}

/// One of the window's rounded panels.
class _Panel extends StatelessWidget {
  const _Panel({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.only(top: 12, bottom: 12, end: 12),
    child: Material(
      color: Theme.of(context).colorScheme.surfaceContainerLowest,
      borderRadius: BorderRadius.circular(28),
      clipBehavior: Clip.antiAlias,
      child: child,
    ),
  );
}

/// First pages, as All PDFs' grid on a phone, with subfolders above them.
class _Grid extends StatelessWidget {
  const _Grid({
    required this.listing,
    required this.library,
    required this.onOpenFolder,
  });

  final _Listing listing;
  final Map<String, List<Document>> library;
  final ValueChanged<String> onOpenFolder;

  /// Room for the frame round a selected card.
  static const _frame = 4.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final metrics = GridMetrics(
        width: constraints.maxWidth - 2 * _frame,
        scaler: MediaQuery.textScalerOf(context),
        progress: CardProgress.height,
      );
      return CustomScrollView(
        slivers: [
          SliverFixedExtentList.builder(
            itemExtent: PdfTable.rowHeight(context),
            itemCount: listing.folders.length,
            itemBuilder: (context, i) => FolderTableRow(
              folder: listing.folders[i],
              onTap: () => onOpenFolder(listing.folders[i].path),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(
              _frame,
              Tokens.space3,
              _frame,
              Tokens.space4,
            ),
            sliver: SliverGrid(
              gridDelegate: metrics.delegate,
              delegate: SliverChildBuilderDelegate(
                (context, i) => PdfGridCard(
                  pdf: listing.pdfs[i],
                  document: libraryRowFor(library, listing.pdfs[i]),
                  metrics: metrics,
                ),
                childCount: listing.pdfs.length,
              ),
            ),
          ),
        ],
      );
    },
  );
}

/// The library's places down the side, with New PDF over them and Settings
/// under them; icons alone when the window is too narrow for names.
class _Side extends ConsumerWidget {
  const _Side({
    required this.place,
    required this.home,
    required this.onGo,
    required this.named,
    required this.all,
    required this.favourites,
    required this.notOpened,
    required this.onOpenPdf,
    required this.onSettings,
  });

  final String place;
  final String home;
  final ValueChanged<String> onGo;
  final bool named;
  final List<PdfFileInfo> all;
  final int favourites;
  final int notOpened;
  final VoidCallback onOpenPdf;
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final roots = ref.watch(storageRootsProvider).value ?? const [];
    final pinned = ref.watch(pinnedFoldersProvider);
    // As wide as the names need with large text, up to a point.
    final scale = MediaQuery.textScalerOf(context).scale(15) / 15;
    final open = AllPdfsShow.folderOf(place);

    Widget go(
      String to,
      IconData icon,
      IconData chosen,
      String label, [
      int? count,
    ]) => _SideItem(
      icon: place == to ? chosen : icon,
      label: label,
      count: count,
      named: named,
      selected: place == to,
      onTap: () => onGo(to),
    );
    Widget folder(String path, String label, IconData icon, IconData chosen) =>
        go(
          AllPdfsShow.folder(path),
          icon,
          chosen,
          label,
          pdfsUnder(all, path).length,
        );

    return Semantics(
      container: true,
      label: l10n.libraryTabsLabel,
      explicitChildNodes: true,
      child: SizedBox(
        width: named ? 224 * math.min(scale, 1.4) : 72,
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(12, 16, 12, 8),
                children: [
                  _NewPdfButton(named: named),
                  const SizedBox(height: Tokens.space3),
                  _SideItem(
                    icon: Icons.file_open_outlined,
                    label: l10n.openPdf,
                    named: named,
                    onTap: onOpenPdf,
                  ),
                  go(home, Icons.home_outlined, Icons.home, l10n.tabHome),
                  go(
                    AllPdfsShow.all,
                    Icons.picture_as_pdf_outlined,
                    Icons.picture_as_pdf,
                    l10n.tabAllPdfs,
                    all.length,
                  ),
                  go(
                    AllPdfsShow.favourites,
                    Icons.star_border,
                    Icons.star,
                    l10n.favouritesTitle,
                    favourites,
                  ),
                  go(
                    AllPdfsShow.notOpened,
                    Icons.bookmark_add_outlined,
                    Icons.bookmark_add,
                    l10n.allPdfsShowNotOpened,
                    notOpened,
                  ),
                  if (named)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 16, 14, 6),
                      child: Semantics(
                        header: true,
                        child: Text(
                          l10n.tabFolders,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    )
                  else
                    const Divider(height: 24),
                  for (final root in roots)
                    folder(
                      root.path,
                      storageLabel(l10n, root),
                      Icons.folder_outlined,
                      Icons.folder,
                    ),
                  for (final path in pinned)
                    // One with no PDFs left isn't listed, but stays pinned.
                    if (path == open || pdfsUnder(all, path).isNotEmpty)
                      folder(
                        path,
                        p.basename(path),
                        Icons.push_pin_outlined,
                        Icons.push_pin,
                      ),
                  _SideItem(
                    icon: Icons.add,
                    label: l10n.foldersAdd,
                    named: named,
                    onTap: () => unawaited(
                      ref.read(storageAccessProvider.notifier).request(),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: _SideItem(
                icon: Icons.settings_outlined,
                label: l10n.settingsTooltip,
                named: named,
                onTap: onSettings,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A place, or something to do, down the side.
class _SideItem extends StatelessWidget {
  const _SideItem({
    required this.icon,
    required this.label,
    this.count,
    required this.named,
    this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;

  /// How many PDFs are there.
  final int? count;
  final bool named;

  /// Null for something to do.
  final bool? selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final on = selected ?? false;
    final colour = on ? scheme.onPrimaryContainer : scheme.onSurface;
    final item = Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: MergeSemantics(
        child: Semantics(
          button: true,
          selected: selected,
          child: Material(
            color: on ? scheme.primaryContainer : Colors.transparent,
            shape: const StadiumBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: named
                    ? Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 4,
                        ),
                        child: Row(
                          spacing: 12,
                          children: [
                            Icon(icon, size: 22, color: colour),
                            Expanded(
                              child: Text(
                                label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 15,
                                  color: colour,
                                  fontWeight: on
                                      ? FontWeight.w700
                                      : FontWeight.w400,
                                ),
                              ),
                            ),
                            if (count case final count?)
                              Text(
                                '$count',
                                style: TextStyle(fontSize: 13, color: colour),
                              ),
                          ],
                        ),
                      )
                    : Icon(icon, size: 22, color: colour, semanticLabel: label),
              ),
            ),
          ),
        ),
      ),
    );
    return named
        ? item
        : Tooltip(message: label, excludeFromSemantics: true, child: item);
  }
}

/// New PDF, with its ways in a menu under it.
class _NewPdfButton extends ConsumerWidget {
  const _NewPdfButton({required this.named});

  final bool named;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final decor = PageWickDecor.of(context);
    return MenuAnchor(
      menuChildren: [
        MenuItemButton(
          leadingIcon: const Icon(Icons.photo_library_outlined),
          onPressed: () => startNewPdf(context, ref, NewPdf.photos),
          child: Text(l10n.newPdfChoosePhotos),
        ),
        MenuItemButton(
          leadingIcon: const Icon(Icons.library_add_outlined),
          onPressed: () => startNewPdf(context, ref, NewPdf.combine),
          child: Text(l10n.newPdfCombine),
        ),
      ],
      builder: (context, menu, _) {
        void toggle() => menu.isOpen ? menu.close() : menu.open();
        final style = FilledButton.styleFrom(
          minimumSize: const Size(48, 52),
          padding: EdgeInsets.symmetric(horizontal: named ? 18 : 0),
          backgroundColor: decor.barMark,
          foregroundColor: decor.onBarMark,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
        );
        if (!named) {
          return Tooltip(
            message: l10n.newPdfTooltip,
            excludeFromSemantics: true,
            child: FilledButton(
              style: style,
              onPressed: toggle,
              child: Icon(Icons.add, semanticLabel: l10n.newPdfTooltip),
            ),
          );
        }
        return FilledButton(
          style: style,
          onPressed: toggle,
          child: Row(
            spacing: 10,
            children: [
              const Icon(Icons.add),
              Expanded(
                child: Text(
                  l10n.newPdfTooltip,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
