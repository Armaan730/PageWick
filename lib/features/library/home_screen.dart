import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/parts/floating_dock.dart';
import '../../app/parts/large_app_bar.dart';
import '../../app/theme/tokens.dart';
import '../../core/platform/on_windows.dart';
import '../../core/platform/scanner_service.dart';
import '../../l10n/app_localizations.dart';
import '../combine/combine_screen.dart';
import '../new_pdf/photos_to_pdf_screen.dart';
import '../opening/open_document.dart';
import '../opening/open_document_screen.dart';
import '../settings/settings_screen.dart';
import '../updates/update_ui.dart';
import 'all_pdfs.dart';
import 'folder_view.dart';
import 'folders_tab.dart';
import 'home_tab.dart';
import 'library_dock.dart';
import 'new_pdf_menu.dart';
import 'pdf_selection.dart';

/// The library: Home, All PDFs and Folders, with the tabs along the bottom.
/// The app opens on Home. Each tab keeps its place while another is shown.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

const _homeTab = 0;
const _allPdfsTab = 1;
const _foldersTab = 2;

class _HomeScreenState extends ConsumerState<HomeScreen>
    with SingleTickerProviderStateMixin {
  int _tab = _homeTab;

  /// The tab just chosen coming in: 0 to 1, and 1 at rest.
  late final _enter = AnimationController(
    vsync: this,
    duration: Tokens.tabEnter,
    value: 1,
  );
  late final _entering = CurvedAnimation(
    parent: _enter,
    curve: Tokens.enterCurve,
  );

  /// Whether it comes from the end side: its button is after the last one's.
  bool _fromEnd = true;

  /// Made once, so that switching tabs doesn't build all three again. They
  /// follow their own data and the theme.
  late final List<Widget> _tabs = [
    HomeTab(onBrowseFolders: () => _show(_foldersTab)),
    AllPdfsTab(searchFocus: _searchFocus),
    const FoldersTab(),
  ];

  /// The All PDFs search box, focused by Search on Home.
  final _searchFocus = FocusNode();

  @override
  void dispose() {
    _entering.dispose();
    _enter.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _show(int tab) {
    if (tab != _allPdfsTab) _searchFocus.unfocus();
    if (tab == _tab) return;
    setState(() {
      _fromEnd = tab > _tab;
      _tab = tab;
    });
    if (!MediaQuery.disableAnimationsOf(context)) _enter.forward(from: 0);
  }

  void _search() {
    _show(_allPdfsTab);
    // Once the tab is on screen, so the keyboard comes up for it.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _searchFocus.requestFocus();
    });
  }

  void _openSettings() => Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => const SettingsScreen()));

  /// Windows: opens a PDF from anywhere, chosen folder or not.
  Future<void> _openPdf() async {
    final path = await browseForPdf(
      context,
      ref,
      title: AppLocalizations.of(context).openPdf,
    );
    if (path == null || !mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => OpenDocumentScreen(request: OpenPath(path)),
      ),
    );
  }

  /// The top: the tab's name, or how many are selected.
  PreferredSizeWidget _largeTop(AppLocalizations l10n, bool selecting) {
    if (selecting) {
      return selectionAppBar(
        context,
        ref,
        all: () => _tab == _allPdfsTab ? shownPdfs(ref) : loosePdfs(ref),
      );
    }
    // On a short screen the search field is the top of All PDFs.
    if (_tab == _allPdfsTab && isShortScreen(context)) {
      return AppBar(toolbarHeight: 0);
    }
    final settings = IconButton(
      icon: const Icon(Icons.settings_outlined),
      tooltip: l10n.settingsTooltip,
      onPressed: _openSettings,
    );
    return largeAppBar(
      context,
      title: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(switch (_tab) {
          _homeTab => l10n.appTitle,
          _allPdfsTab => l10n.tabAllPdfs,
          _ => l10n.tabFolders,
        }),
      ),
      actions: switch (_tab) {
        _homeTab => [
          if (onWindows)
            IconButton(
              icon: const Icon(Icons.file_open_outlined),
              tooltip: l10n.openPdf,
              onPressed: _openPdf,
            ),
          IconButton(
            icon: const Icon(Icons.search),
            tooltip: l10n.searchTooltip,
            onPressed: _search,
          ),
          settings,
        ],
        _allPdfsTab => const [AllPdfsSortButton(), PdfViewSwitch()],
        _ => [const SortButton(), settings],
      },
    );
  }

  /// The New PDF menu, over the same dock.
  Future<void> _newPdf(List<LibraryTab> tabs) async {
    _searchFocus.unfocus();
    final choice = await showNewPdfMenu(
      context,
      canScan: ref.read(scannerAvailableProvider).value ?? false,
      dock: (context, open) => LibraryDock(
        tabs: tabs,
        selected: _tab,
        onSelected: (tab) {
          Navigator.of(context).pop();
          _show(tab);
        },
        button: MainButton(
          icon: Icons.add,
          label: AppLocalizations.of(context).newPdfClose,
          turned: open,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
    );
    if (choice != null && mounted) _startNewPdf(context, ref, choice);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    // Known by the time the menu asks.
    ref.watch(scannerAvailableProvider);
    final tabs = [
      LibraryTab(
        icon: Icons.home_outlined,
        selectedIcon: Icons.home,
        label: l10n.tabHome,
      ),
      LibraryTab(
        icon: Icons.picture_as_pdf_outlined,
        selectedIcon: Icons.picture_as_pdf,
        label: l10n.tabAllPdfs,
      ),
      LibraryTab(
        icon: Icons.folder_outlined,
        selectedIcon: Icons.folder,
        label: l10n.tabFolders,
      ),
    ];
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final fade = still ? Duration.zero : const Duration(milliseconds: 200);

    // Selecting in All PDFs or Folders: the selection bar takes the tabs'
    // place, and Back stops selecting.
    final selecting =
        _tab != _homeTab && ref.watch(pdfSelectionProvider).isNotEmpty;

    return PopScope(
      canPop: !selecting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) ref.read(pdfSelectionProvider.notifier).clear();
      },
      child: Scaffold(
        extendBody: true,
        appBar: _largeTop(l10n, selecting),
        body: Column(
          children: [
            const UpdateArea(),
            Expanded(
              child: FadeTransition(
                opacity: _entering,
                child: SlideTransition(
                  position: _entering.drive(
                    Tween(
                      begin: Offset(_fromEnd ? 0.08 : -0.08, 0),
                      end: Offset.zero,
                    ),
                  ),
                  textDirection: Directionality.of(context),
                  // Moved as a picture, not painted again for every frame.
                  child: RepaintBoundary(
                    child: IndexedStack(index: _tab, children: _tabs),
                  ),
                ),
              ),
            ),
          ],
        ),
        bottomNavigationBar: AnimatedSwitcher(
          duration: fade,
          child: selecting
              ? const SelectionBar(key: ValueKey('selecting'))
              // The pill's animation then paints only the dock.
              : RepaintBoundary(
                  key: const ValueKey('tabs'),
                  child: LibraryDock(
                    tabs: tabs,
                    selected: _tab,
                    onSelected: _show,
                    button: MainButton(
                      icon: Icons.add,
                      label: l10n.newPdfTooltip,
                      onPressed: () => _newPdf(tabs),
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}

void _startNewPdf(BuildContext context, WidgetRef ref, NewPdf way) =>
    switch (way) {
      NewPdf.scan => startPhotosToPdf(context, ref, scan: true),
      NewPdf.photos => startPhotosToPdf(context, ref),
      NewPdf.combine => Navigator.of(
        context,
      ).push(MaterialPageRoute<void>(builder: (_) => const CombineScreen())),
    };
