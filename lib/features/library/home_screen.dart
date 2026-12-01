import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/error_view.dart';
import '../../core/platform/document_source.dart';
import '../../l10n/app_localizations.dart';
import '../settings/settings_screen.dart';
import 'folder_view.dart';
import 'storage_access.dart';

/// For now the home screen is the folder browser for internal storage.
/// Recent and All PDFs join it in Phase 5.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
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
      ),
      body: ref
          .watch(storageRootsProvider)
          .when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, _) => const ErrorView(),
            data: (roots) {
              final internal = roots.where(
                (r) => r.kind == StorageKind.internal,
              );
              if (internal.isEmpty) return const ErrorView();
              return FolderView(
                path: internal.first.path,
                otherRoots: [
                  for (final r in roots)
                    if (r.kind == StorageKind.sdCard) r,
                ],
              );
            },
          ),
    );
  }
}
