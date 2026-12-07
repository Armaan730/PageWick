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
import 'recent_list.dart';
import 'storage_access.dart';

/// Three tabs: Recent, All PDFs and Folders (PLAN.md, Phase 5).
const _foldersTab = 2;

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: Text(l10n.appTitle),
          actions: [
            // The folder sort only applies to the Folders tab; All PDFs has
            // its own beside its search box.
            Builder(
              builder: (context) {
                final tabs = DefaultTabController.of(context);
                return ListenableBuilder(
                  listenable: tabs,
                  builder: (context, _) => tabs.index == _foldersTab
                      ? const SortButton()
                      : const SizedBox.shrink(),
                );
              },
            ),
            Consumer(
              builder: (context, ref, _) {
                final canScan =
                    ref.watch(scannerAvailableProvider).value ?? false;
                return PopupMenuButton<_NewPdf>(
                  icon: const Icon(Icons.note_add_outlined),
                  tooltip: l10n.newPdfTooltip,
                  onSelected: (choice) => switch (choice) {
                    _NewPdf.scan => startPhotosToPdf(context, ref, scan: true),
                    _NewPdf.photos => startPhotosToPdf(context, ref),
                    _NewPdf.combine => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const CombineScreen(),
                      ),
                    ),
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
              },
            ),
            IconButton(
              icon: const Icon(Icons.settings_outlined),
              tooltip: l10n.settingsTooltip,
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
              ),
            ),
          ],
          bottom: TabBar(
            tabs: [
              Tab(text: l10n.tabRecent),
              Tab(text: l10n.tabAllPdfs),
              Tab(text: l10n.tabFolders),
            ],
          ),
        ),
        body: Column(
          children: [
            const UpdateArea(),
            Expanded(
              child: TabBarView(
                children: [
                  // Builder: the callback needs a context below
                  // DefaultTabController.
                  Builder(
                    builder: (context) => RecentList(
                      onBrowseFolders: () =>
                          DefaultTabController.of(context)
                              .animateTo(_foldersTab),
                    ),
                  ),
                  const AllPdfsTab(),
                  const _StorageFolders(),
                ],
              ),
            ),
          ],
        ),
      ),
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
