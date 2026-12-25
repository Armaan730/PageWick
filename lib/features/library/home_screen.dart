import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/parts/floating_dock.dart';
import '../../app/parts/large_app_bar.dart';
import '../../core/platform/scanner_service.dart';
import '../../l10n/app_localizations.dart';
import '../combine/combine_screen.dart';
import '../new_pdf/photos_to_pdf_screen.dart';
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

class _HomeScreenState extends ConsumerState<HomeScreen> {
  int _tab = _homeTab;

  /// The All PDFs search box, focused by Search on Home.
  final _searchFocus = FocusNode();

  /// Per tab: whether its list has scrolled under the top bar, which then
  /// shows a line along its lower edge. Notifiers, not state: only the line
  /// listens, so a list reaching or leaving its top doesn't rebuild the
  /// tabs (All PDFs regrouping every PDF made that frame take 37 ms).
  final _scrolled = [for (var i = 0; i < 3; i++) ValueNotifier(false)];

  @override
  void dispose() {
    _searchFocus.dispose();
    for (final scrolled in _scrolled) {
      scrolled.dispose();
    }
    super.dispose();
  }

  void _show(int tab) {
    if (tab != _allPdfsTab) _searchFocus.unfocus();
    setState(() => _tab = tab);
  }

  void _search() {
    _show(_allPdfsTab);
    // Once the tab is on screen, so the keyboard comes up for it.
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _searchFocus.requestFocus(),
    );
  }

  bool _onScroll(int tab, ScrollNotification notification) {
    if (notification.depth != 0 || notification.metrics.axis != Axis.vertical) {
      return false;
    }
    _scrolled[tab].value = notification.metrics.extentBefore > 0;
    return false;
  }

  void _openSettings() => Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => const SettingsScreen()));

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
      title: Text(switch (_tab) {
        _homeTab => l10n.appTitle,
        _allPdfsTab => l10n.tabAllPdfs,
        _ => l10n.tabFolders,
      }),
      actions: switch (_tab) {
        _homeTab => [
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
      dock: (context) => LibraryDock(
        tabs: tabs,
        selected: _tab,
        onSelected: (tab) {
          Navigator.of(context).pop();
          _show(tab);
        },
        button: MainButton(
          icon: Icons.close,
          label: AppLocalizations.of(context).newPdfClose,
          round: true,
          quiet: true,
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

    Widget tab(int index, Widget child) => NotificationListener(
      onNotification: (ScrollNotification n) => _onScroll(index, n),
      child: child,
    );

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
              child: IndexedStack(
                index: _tab,
                children: [
                  tab(
                    _homeTab,
                    HomeTab(onBrowseFolders: () => _show(_foldersTab)),
                  ),
                  tab(_allPdfsTab, AllPdfsTab(searchFocus: _searchFocus)),
                  tab(_foldersTab, const FoldersTab()),
                ],
              ),
            ),
          ],
        ),
        bottomNavigationBar: AnimatedSwitcher(
          duration: fade,
          child: selecting
              ? const SelectionBar(key: ValueKey('selecting'))
              : LibraryDock(
                  key: const ValueKey('tabs'),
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
