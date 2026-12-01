import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/error_view.dart';
import '../../core/platform/document_source.dart';
import '../../l10n/app_localizations.dart';
import '../settings/settings_screen.dart';
import 'folder_view.dart';
import 'recent_list.dart';
import 'storage_access.dart';

/// Two tabs for now: Recent and Folders. All PDFs joins them in Phase 5.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(l10n.appTitle),
          actions: [
            const SortButton(),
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
              Tab(text: l10n.tabFolders),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            // Builder: the callback needs a context below DefaultTabController.
            Builder(
              builder: (context) => RecentList(
                onBrowseFolders: () =>
                    DefaultTabController.of(context).animateTo(1),
              ),
            ),
            const _StorageFolders(),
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
