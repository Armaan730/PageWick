import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/error_view.dart';
import '../../core/platform/document_source.dart';
import '../../core/platform/scanner_service.dart';
import '../../l10n/app_localizations.dart';
import '../combine/combine_screen.dart';
import '../new_pdf/photos_to_pdf_screen.dart';
import '../settings/settings_screen.dart';
import '../updates/update_ui.dart';
import 'all_pdfs.dart';
import 'folder_view.dart';
import 'home_tab.dart';
import 'library_tab_bar.dart';
import 'pdf_selection.dart';
import 'recent_list.dart';
import 'storage_access.dart';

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
  /// shows a line along its lower edge.
  final _scrolled = List.filled(3, false);

  @override
  void dispose() {
    _searchFocus.dispose();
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
    final scrolled = notification.metrics.extentBefore > 0;
    if (scrolled != _scrolled[tab]) setState(() => _scrolled[tab] = scrolled);
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final fade = still ? Duration.zero : const Duration(milliseconds: 200);
    final onHome = _tab == _homeTab;
    final scaler = MediaQuery.textScalerOf(context);
    // The name and the line under it, centred together; the bar grows
    // with larger text rather than cut them off.
    final toolbarHeight = onHome
        ? (scaler.scale(28) + scaler.scale(16) + 16).clamp(
            64.0,
            double.infinity,
          )
        : 64.0;

    Widget tab(int index, Widget child) => NotificationListener(
      onNotification: (ScrollNotification n) => _onScroll(index, n),
      child: child,
    );

    // Selecting in All PDFs: the selection bar takes the tabs' place, and
    // Back stops selecting.
    final selecting =
        _tab == _allPdfsTab && ref.watch(pdfSelectionProvider).isNotEmpty;

    return PopScope(
      canPop: !selecting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) ref.read(pdfSelectionProvider.notifier).clear();
      },
      child: Scaffold(
        appBar: AppBar(
          toolbarHeight: toolbarHeight,
          title: AnimatedSwitcher(
            duration: fade,
            child: onHome
                ? const _HomeTitle(key: ValueKey('home'))
                : Text(l10n.appTitle, key: const ValueKey('plain')),
          ),
          actions: [
            AnimatedSwitcher(
              duration: fade,
              child: Row(
                key: ValueKey(_tab),
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (onHome)
                    IconButton(
                      icon: const Icon(Icons.search),
                      tooltip: l10n.searchTooltip,
                      onPressed: _search,
                    ),
                  if (_tab == _foldersTab) const SortButton(),
                  if (!onHome) const _NewPdfButton(),
                ],
              ),
            ),
            IconButton(
              icon: const Icon(Icons.settings_outlined),
              tooltip: l10n.settingsTooltip,
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
              ),
            ),
          ],
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(1),
            child: AnimatedContainer(
              duration: fade,
              height: 1,
              color: _scrolled[_tab]
                  ? theme.colorScheme.outlineVariant
                  : theme.colorScheme.outlineVariant.withValues(alpha: 0),
            ),
          ),
        ),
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
                  tab(_foldersTab, const _StorageFolders()),
                ],
              ),
            ),
          ],
        ),
        bottomNavigationBar: AnimatedSwitcher(
          duration: fade,
          child: selecting
              ? const SelectionBar(key: ValueKey('selecting'))
              : LibraryTabBar(
                  key: const ValueKey('tabs'),
                  selected: _tab,
                  onSelected: _show,
                  tabs: [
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
                  ],
                ),
        ),
      ),
    );
  }
}

/// PageWick, and under it a line about the library: a welcome before the
/// first PDF is opened, then how many PDFs All PDFs finds on the phone.
class _HomeTitle extends ConsumerWidget {
  const _HomeTitle({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final opened =
        ref
            .watch(recentDocumentsProvider)
            .value
            ?.any((d) => d.lastOpenedAt != null || d.isFavorite) ??
        false;
    final count = opened && (ref.watch(storageAccessProvider).value ?? false)
        ? ref.watch(allPdfsProvider).value?.length
        : null;
    final line = !opened
        ? l10n.homeWelcome
        : count == null
        ? null
        : l10n.homePdfCount(count);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.appTitle, maxLines: 1),
        if (line != null)
          Text(
            line,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
      ],
    );
  }
}

/// The ways to make a new PDF, on the All PDFs and Folders tabs (Home has
/// them in Tools).
class _NewPdfButton extends ConsumerWidget {
  const _NewPdfButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final canScan = ref.watch(scannerAvailableProvider).value ?? false;
    return PopupMenuButton<_NewPdf>(
      icon: const Icon(Icons.note_add_outlined),
      tooltip: l10n.newPdfTooltip,
      onSelected: (choice) => switch (choice) {
        _NewPdf.scan => startPhotosToPdf(context, ref, scan: true),
        _NewPdf.photos => startPhotosToPdf(context, ref),
        _NewPdf.combine => Navigator.of(
          context,
        ).push(MaterialPageRoute<void>(builder: (_) => const CombineScreen())),
      },
      itemBuilder: (_) => [
        // Only with Google Play services (PLAN.md, rule 10).
        if (canScan)
          PopupMenuItem(
            value: _NewPdf.scan,
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.document_scanner_outlined),
              title: Text(l10n.newPdfScan),
            ),
          ),
        PopupMenuItem(
          value: _NewPdf.photos,
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.photo_library_outlined),
            title: Text(l10n.newPdfChoosePhotos),
          ),
        ),
        PopupMenuItem(
          value: _NewPdf.combine,
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.library_add_outlined),
            title: Text(l10n.newPdfCombine),
          ),
        ),
      ],
    );
  }
}

/// The folder browser for internal storage, with SD cards pinned on top.
class _StorageFolders extends ConsumerWidget {
  const _StorageFolders();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref
        .watch(storageRootsProvider)
        .when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => const ErrorView(),
          data: (roots) {
            final internal = roots.where((r) => r.kind == StorageKind.internal);
            if (internal.isEmpty) return const ErrorView();
            return FolderView(
              path: internal.first.path,
              otherRoots: [
                for (final r in roots)
                  if (r.kind == StorageKind.sdCard) r,
              ],
            );
          },
        );
  }
}

/// The ways to make a new PDF, in the New PDF menu.
enum _NewPdf { scan, photos, combine }
