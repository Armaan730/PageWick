import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart' show kBackMouseButton;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../app/action_message.dart';
import '../../app/error_view.dart';
import '../../app/parts/windows_parts.dart';
import '../../app/theme/tokens.dart';
import '../../app/typing.dart';
import '../../app/windows_icons.dart';
import '../../core/platform/document_source.dart';
import '../../core/platform/windows_document_source.dart'
    show withLibraryFolder;
import '../../core/storage/database.dart';
import '../../core/storage/settings_store.dart';
import '../../l10n/app_localizations.dart';
import '../settings/settings_screen.dart';
import '../tabs/pdf_tabs.dart';
import 'all_pdfs.dart';
import 'folder_browser.dart' show folderPdfs;
import 'folder_listing.dart';
import 'folder_overview.dart';
import 'folder_view.dart' show NoAccessView;
import 'home_screen.dart' show startNewPdf;
import 'home_tab.dart';
import 'new_pdf_menu.dart' show NewPdf;
import 'pdf_details.dart';
import 'pdf_row.dart' show toggleFavourite;
import 'pdf_selection.dart';
import 'pdf_table.dart' show openPdfAt;
import 'recent_list.dart' show recentFileExistsProvider;
import 'storage_access.dart';
import 'windows_list.dart';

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
  static const _settings = 'settings';

  /// Home, Settings, or what's listed: one of [AllPdfsShow]'s.
  String _place = _home;

  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  final _searchKey = GlobalKey();
  final _scaffold = GlobalKey<ScaffoldState>();

  /// Another one for each place, which starts at its top.
  var _listKey = GlobalKey<WindowsListState>();

  /// The folder that was left for its parent, where the keyboard goes on.
  String? _left;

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
    setState(() {
      _place = place;
      _listKey = GlobalKey();
      _left = null;
    });
  }

  /// To the folder that this one is in. False where there's none.
  bool _up() {
    final folder = _folder;
    if (folder == null || _isRoot(folder)) return false;
    _go(AllPdfsShow.folder(p.dirname(folder)));
    _left = folder;
    return true;
  }

  void _find() {
    if (_place == _home || _place == _settings) _go(AllPdfsShow.all);
    // Once the field is there.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _searchFocus.requestFocus();
    });
  }

  /// Escape: closes the details, stops selecting, then searching.
  void _escape() {
    if (_scaffold.currentState case final scaffold?
        when scaffold.isEndDrawerOpen) {
      scaffold.closeEndDrawer();
    } else if (ref.read(pdfSelectionProvider).isNotEmpty) {
      ref.read(pdfSelectionProvider.notifier).clear();
    } else {
      setState(_search.clear);
      _searchFocus.unfocus();
    }
  }

  /// The keys that would do something else in the search box.
  KeyEventResult _onKey(KeyEvent event, _Listing? listing) {
    if (event is! KeyDownEvent || isTyping) return KeyEventResult.ignored;
    final keyboard = HardwareKeyboard.instance;
    final key = event.logicalKey;
    if (keyboard.isAltPressed
        ? key == LogicalKeyboardKey.arrowUp ||
              key == LogicalKeyboardKey.arrowLeft
        : key == LogicalKeyboardKey.backspace) {
      return _up() ? KeyEventResult.handled : KeyEventResult.ignored;
    }
    if (listing == null) return KeyEventResult.ignored;
    final selected = ref.read(pdfSelectionProvider);
    if (key == LogicalKeyboardKey.keyA && keyboard.isControlPressed) {
      ref.read(pdfSelectionProvider.notifier).addAll(listing.pdfs);
    } else if (key == LogicalKeyboardKey.delete &&
        selected.isNotEmpty &&
        ref.read(pdfsMovingProvider) == null) {
      deleteSelected(context, ref, selected, onFilesGone: _closeIfEmpty);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  /// At the right mouse button on [folder], or on the PDFs selected.
  List<MenuChoice?> _menu(PdfFolder? folder) {
    if (folder != null) {
      return folderMenu(
        ref,
        folder.path,
        onOpen: () => _go(AllPdfsShow.folder(folder.path)),
        onRemove: _removeFolder,
      );
    }
    final l10n = AppLocalizations.of(context);
    final pdfs = ref.read(pdfSelectionProvider);
    // Nothing while files are being copied.
    if (pdfs.isEmpty || ref.read(pdfsMovingProvider) != null) return const [];
    final commands = pdfCommands(
      context,
      ref,
      pdfs,
      onFilesGone: _closeIfEmpty,
    );
    if (pdfs.length > 1) return commands;
    final pdf = pdfs.single;
    final document = libraryRowFor(
      ref.read(libraryByPathProvider).value ?? const {},
      pdf,
    );
    final favourite = document?.isFavorite ?? false;
    return [
      MenuChoice(
        WindowsIcons.pdf,
        l10n.passwordOpen,
        () => openPdfAt(context, pdf.path),
        keys: const SingleActivator(LogicalKeyboardKey.enter),
      ),
      MenuChoice(
        favourite ? WindowsIcons.starFilled : WindowsIcons.star,
        favourite ? l10n.favouriteRemove : l10n.favouriteAdd,
        () => toggleFavourite(ref, pdf, document),
      ),
      null,
      ...commands,
    ];
  }

  /// Takes a chosen folder out of the library. Its files stay.
  Future<void> _removeFolder(String folder) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final settings = ref.read(settingsStoreProvider);
    final container = ProviderScope.containerOf(context, listen: false);
    if (_folder case final open?
        when open == folder || p.isWithin(folder, open)) {
      _go(AllPdfsShow.all);
    }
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
    if (mounted && folder == _folder && entries.isEmpty) _up();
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
    // Back from a PDF's tab, as from a screen over the library.
    ref.listen(pdfTabsProvider.select((tabs) => tabs.front == tabs.library), (
      _,
      front,
    ) {
      if (front) _refresh();
    });
    ref.listen(allPdfsProvider, (before, now) {
      if ((before?.value, now.value) case (final before?, final now?)) {
        ref.read(pdfSelectionProvider.notifier).follow(before, now);
      }
    });

    final listing = _place == _home || _place == _settings
        ? null
        : _listing(all: all, library: library, favourites: favourites);
    final detailsBeside = width >= LibraryWindow.detailsFrom;
    final details = PdfDetails(onFilesGone: _closeIfEmpty);

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyF, control: true): _find,
        const SingleActivator(LogicalKeyboardKey.f5): _refresh,
        const SingleActivator(LogicalKeyboardKey.escape): _escape,
      },
      // Keeps the focus in here, so that the shortcuts work from the start.
      child: FocusScope(
        autofocus: true,
        onKeyEvent: (_, event) => _onKey(event, listing),
        child: Scaffold(
          key: _scaffold,
          endDrawer: detailsBeside || listing == null
              ? null
              : Drawer(
                  width: 300,
                  backgroundColor: scheme.surfaceContainerLow,
                  child: SafeArea(child: details),
                ),
          body: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Tab goes through one part after another, not from side to
              // side.
              FocusTraversalGroup(
                child: _Side(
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
                  settings: _settings,
                  onRemove: _removeFolder,
                ),
              ),
              Expanded(
                child: Listener(
                  // The mouse's own Back button.
                  onPointerDown: (event) {
                    if (event.buttons == kBackMouseButton) _up();
                  },
                  child: FocusTraversalGroup(
                    child: _Panel(
                      child: _view(l10n, listing, library, detailsBeside),
                    ),
                  ),
                ),
              ),
              if (detailsBeside && listing != null)
                SizedBox(
                  width: 268,
                  child: FocusTraversalGroup(child: details),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// The place's header, and what's in it.
  Widget _view(
    AppLocalizations l10n,
    _Listing? listing,
    Map<String, List<Document>> library,
    bool detailsBeside,
  ) => Center(
    child: ConstrainedBox(
      // Home and Settings don't get wider than can be taken in.
      constraints: BoxConstraints(
        maxWidth: listing == null ? 1160 : double.infinity,
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 12),
            child: _header(l10n, detailsBeside),
          ),
          Expanded(
            child: _place == _settings
                ? const SettingsList(
                    // Its groups have 16 of their own.
                    padding: EdgeInsets.fromLTRB(8, 0, 8, Tokens.space6),
                  )
                : Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: listing != null
                        ? _list(l10n, listing, library)
                        : HomeTab(onBrowseFolders: () => _go(AllPdfsShow.all)),
                  ),
          ),
        ],
      ),
    ),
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
    if (!hasAccess && _place != AllPdfsShow.favourites) {
      return const NoAccessView();
    }
    if (listing.state.hasError) return ErrorView(message: l10n.folderReadError);
    if (!listing.state.hasValue) {
      return const Center(child: CircularProgressIndicator());
    }
    if (listing.folders.isEmpty && listing.pdfs.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(Tokens.space8),
        child: Align(
          alignment: Alignment.topCenter,
          child: Text(empty, textAlign: TextAlign.center),
        ),
      );
    }
    return WindowsList(
      key: _listKey,
      folders: listing.folders,
      pdfs: listing.pdfs,
      library: library,
      grid: ref.watch(allPdfsGridProvider),
      startOn: _left,
      onOpenFolder: (path) => _go(AllPdfsShow.folder(path)),
      menu: _menu,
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
            _home => l10n.tabHome,
            _settings => l10n.settingsTitle,
            AllPdfsShow.favourites => l10n.favouritesTitle,
            AllPdfsShow.notOpened => l10n.allPdfsShowNotOpened,
            _ => l10n.tabAllPdfs,
          };
    final isRoot = roots.any((root) => root.path == folder);
    final picked = ref.watch(pdfSelectionProvider).isNotEmpty;

    final listing = folder != null || (_place != _home && _place != _settings);
    final icons = [
      if (folder != null && !isRoot)
        IconButton(
          isSelected: pinned.contains(folder),
          icon: const Icon(WindowsIcons.pin),
          selectedIcon: const Icon(WindowsIcons.pinFilled),
          tooltip: pinned.contains(folder)
              ? l10n.foldersUnpin(title)
              : l10n.foldersPin(title),
          onPressed: () =>
              ref.read(pinnedFoldersProvider.notifier).toggle(folder),
        ),
      if (chosen.contains(folder))
        IconButton(
          icon: const Icon(WindowsIcons.remove),
          tooltip: l10n.foldersRemove(title),
          onPressed: () => _removeFolder(folder!),
        ),
      if (listing) ...[
        const AllPdfsSortButton(),
        for (final (grid, icon, name) in [
          (false, WindowsIcons.list, l10n.allPdfsShowAsList),
          (true, WindowsIcons.grid, l10n.allPdfsShowAsGrid),
        ])
          IconButton(
            isSelected: ref.watch(allPdfsGridProvider) == grid,
            icon: Icon(icon),
            tooltip: name,
            onPressed: () {
              if (ref.read(allPdfsGridProvider) != grid) {
                ref.read(allPdfsGridProvider.notifier).toggle();
              }
            },
          ),
        if (!detailsBeside)
          IconButton(
            icon: const Icon(WindowsIcons.info),
            tooltip: l10n.windowShowDetails,
            onPressed: picked
                ? () => _scaffold.currentState?.openEndDrawer()
                : null,
          ),
      ],
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
        final search = _searchBox(l10n);
        // The search box goes under the name when it doesn't fit beside it
        // and the buttons.
        final name = TextPainter(
          text: TextSpan(text: title, style: _PlaceTitle.styleOf(context)),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          maxLines: 1,
        )..layout();
        final least = 140 * scale;
        final left =
            constraints.maxWidth -
            math.min(name.width, 220) -
            (icons.length + (folder != null && !isRoot ? 1 : 0)) * (36 + _gap) -
            6 * _gap;
        name.dispose();
        // New PDF loses its name first.
        final longButton = 110 * scale;
        final wide = left - 36 >= least;
        final named = left - longButton >= (wide ? least : 0);
        final room = left - (named ? longButton : 36);
        return Column(
          spacing: Tokens.space2,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 40),
              child: Row(
                spacing: _gap,
                children: [
                  if (folder != null && !isRoot)
                    IconButton(
                      icon: const Icon(WindowsIcons.up),
                      tooltip: l10n.windowUpTo(
                        folderLabel(l10n, roots, p.dirname(folder)),
                      ),
                      onPressed: _up,
                    ),
                  Expanded(child: _PlaceTitle(title)),
                  if (_place != _settings) ...[
                    if (wide)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(
                          start: 2 * _gap,
                        ),
                        child: SizedBox(
                          width: math.min(room, 240 * scale),
                          child: search,
                        ),
                      ),
                    ...icons,
                    _NewPdfButton(named: named),
                  ],
                ],
              ),
            ),
            if (!wide && _place != _settings) search,
          ],
        );
      },
    );
  }

  /// Between the header's buttons.
  static const _gap = 4.0;

  Widget _searchBox(AppLocalizations l10n) {
    final scheme = Theme.of(context).colorScheme;
    final field = TextField(
      key: _searchKey,
      controller: _search,
      focusNode: _searchFocus,
      onChanged: (text) => setState(() {
        // From Home, every PDF is searched.
        if (_place == _home && text.isNotEmpty) _place = AllPdfsShow.all;
      }),
      onSubmitted: (_) => _listKey.currentState?.start(),
      style: const TextStyle(fontSize: 14, height: 20 / 14),
      decoration: windowsTextBox(
        context,
        hint: l10n.windowSearchHint,
        suffix: _search.text.isEmpty
            ? Icon(
                WindowsIcons.search,
                size: 16,
                color: scheme.onSurfaceVariant,
              )
            : IconButton(
                icon: const Icon(WindowsIcons.clear, size: 12),
                style: IconButton.styleFrom(minimumSize: const Size(28, 24)),
                tooltip: l10n.allPdfsClearSearch,
                onPressed: () => setState(_search.clear),
              ),
      ),
    );
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowDown): () =>
            _listKey.currentState?.start(),
      },
      child: field,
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
      Theme.of(context).textTheme.headlineMedium!
          .copyWith(fontSize: 28, height: 36 / 28);
}

/// The one lighter panel on the window, with what the place holds.
class _Panel extends StatelessWidget {
  const _Panel({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsetsDirectional.only(bottom: 8, end: 8),
      child: Material(
        color: scheme.surfaceContainerLow,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: scheme.outlineVariant),
          borderRadius: BorderRadius.circular(8),
        ),
        child: child,
      ),
    );
  }
}

/// At the right mouse button on a folder, in the list or at the side: a
/// chosen one can be taken off the list, and any other pinned.
List<MenuChoice?> folderMenu(
  WidgetRef ref,
  String path, {
  required VoidCallback onOpen,
  required ValueChanged<String> onRemove,
}) {
  final l10n = AppLocalizations.of(ref.context);
  final roots = ref.read(storageRootsProvider).value ?? const [];
  final name = folderLabel(l10n, roots, path);
  final pinned = ref.read(pinnedFoldersProvider).contains(path);
  return [
    MenuChoice(WindowsIcons.folder, l10n.passwordOpen, onOpen),
    if (!roots.any((root) => root.path == path))
      MenuChoice(
        pinned ? WindowsIcons.pinFilled : WindowsIcons.pin,
        pinned ? l10n.foldersUnpin(name) : l10n.foldersPin(name),
        () => ref.read(pinnedFoldersProvider.notifier).toggle(path),
      ),
    if (ref.read(settingsStoreProvider).libraryFolders.contains(path))
      MenuChoice(
        WindowsIcons.remove,
        l10n.foldersRemove(name),
        () => onRemove(path),
      ),
  ];
}

/// The library's places down the side, with Settings under them; icons alone
/// when the window is too narrow for names.
class _Side extends ConsumerWidget {
  const _Side({
    required this.place,
    required this.home,
    required this.onGo,
    required this.named,
    required this.all,
    required this.favourites,
    required this.notOpened,
    required this.settings,
    required this.onRemove,
  });

  final String place;
  final String home;
  final String settings;
  final ValueChanged<String> onGo;
  final bool named;
  final List<PdfFileInfo> all;
  final int favourites;
  final int notOpened;

  /// Takes a chosen folder off the list.
  final ValueChanged<String> onRemove;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final roots = ref.watch(storageRootsProvider).value ?? const [];
    final pinned = ref.watch(pinnedFoldersProvider);
    // As wide as the names need with large text, up to a point.
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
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
        RightClickMenu(
          choices: () => folderMenu(
            ref,
            path,
            onOpen: () => onGo(AllPdfsShow.folder(path)),
            onRemove: onRemove,
          ),
          child: go(
            AllPdfsShow.folder(path),
            icon,
            chosen,
            label,
            pdfsUnder(all, path).length,
          ),
        );

    return Semantics(
      container: true,
      label: l10n.libraryTabsLabel,
      explicitChildNodes: true,
      child: SizedBox(
        width: named ? 248 * math.min(scale, 1.4) : 56,
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
                children: [
                  go(
                    home,
                    WindowsIcons.home,
                    WindowsIcons.homeFilled,
                    l10n.tabHome,
                  ),
                  go(
                    AllPdfsShow.all,
                    WindowsIcons.pdf,
                    WindowsIcons.pdfFilled,
                    l10n.tabAllPdfs,
                    all.length,
                  ),
                  go(
                    AllPdfsShow.favourites,
                    WindowsIcons.star,
                    WindowsIcons.starFilled,
                    l10n.favouritesTitle,
                    favourites,
                  ),
                  go(
                    AllPdfsShow.notOpened,
                    WindowsIcons.notOpened,
                    WindowsIcons.notOpenedFilled,
                    l10n.allPdfsShowNotOpened,
                    notOpened,
                  ),
                  const Divider(height: 13, indent: 4, endIndent: 4),
                  const SizedBox(height: 4),
                  for (final root in roots)
                    folder(
                      root.path,
                      storageLabel(l10n, root),
                      WindowsIcons.folder,
                      WindowsIcons.folderFilled,
                    ),
                  for (final path in pinned)
                    // One with no PDFs left isn't listed, but stays pinned.
                    if (path == open || pdfsUnder(all, path).isNotEmpty)
                      folder(
                        path,
                        p.basename(path),
                        WindowsIcons.pin,
                        WindowsIcons.pinFilled,
                      ),
                  _SideItem(
                    icon: WindowsIcons.add,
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
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
              child: Column(
                children: [
                  go(
                    settings,
                    WindowsIcons.settings,
                    WindowsIcons.settingsFilled,
                    l10n.settingsTitle,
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
    final picture = Icon(
      icon,
      size: 20,
      color: on ? scheme.primary : scheme.onSurface,
      semanticLabel: named ? null : label,
    );
    final item = Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: MergeSemantics(
        child: Semantics(
          button: true,
          selected: selected,
          child: Material(
            color: on ? scheme.primaryContainer : Colors.transparent,
            borderRadius: BorderRadius.circular(4),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: ChosenMark(
                chosen: on,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 36),
                  child: named
                      ? Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 4,
                          ),
                          child: Row(
                            spacing: 14,
                            children: [
                              picture,
                              Expanded(
                                child: Text(
                                  label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (count case final count?)
                                Text(
                                  '$count',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                            ],
                          ),
                        )
                      : Center(heightFactor: 1, child: picture),
                ),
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

  /// Whether there's room for its name.
  final bool named;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return MenuAnchor(
      menuChildren: [
        MenuItemButton(
          leadingIcon: const Icon(WindowsIcons.photos),
          onPressed: () => startNewPdf(context, ref, NewPdf.photos),
          child: Text(l10n.newPdfChoosePhotos),
        ),
        MenuItemButton(
          leadingIcon: const Icon(WindowsIcons.combine),
          onPressed: () => startNewPdf(context, ref, NewPdf.combine),
          child: Text(l10n.newPdfCombine),
        ),
      ],
      builder: (context, menu, _) {
        void toggle() => menu.isOpen ? menu.close() : menu.open();
        if (named) {
          return FilledButton.icon(
            onPressed: toggle,
            icon: const Icon(WindowsIcons.add),
            label: Text(l10n.newPdfTooltip),
          );
        }
        return Tooltip(
          message: l10n.newPdfTooltip,
          excludeFromSemantics: true,
          child: FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size(36, 32),
              padding: EdgeInsets.zero,
            ),
            onPressed: toggle,
            child: Icon(WindowsIcons.add, semanticLabel: l10n.newPdfTooltip),
          ),
        );
      },
    );
  }
}
