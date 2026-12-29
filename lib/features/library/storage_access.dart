import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show IconData, Icons;
import 'package:path/path.dart' as p;

import '../../core/platform/document_source.dart';
import '../../core/platform/on_windows.dart';
import '../../core/storage/settings_store.dart';
import '../../l10n/app_localizations.dart';

/// Whether All files access is granted. The app re-checks it every time it
/// comes back to the front (see `PageWickApp`), because the user can change it
/// in system settings at any moment.
class StorageAccessNotifier extends AsyncNotifier<bool> {
  @override
  Future<bool> build() => ref.watch(documentSourceProvider).hasAllFilesAccess();

  Future<void> request() async {
    final granted = await ref
        .read(documentSourceProvider)
        .requestAllFilesAccess();
    state = AsyncData(granted);
    // A folder was added.
    if (onWindows) ref.invalidate(storageRootsProvider);
  }

  /// Windows: takes [folder] out of the library. Nothing happens to it or
  /// its PDFs.
  Future<void> removeFolder(String folder) async {
    final settings = ref.read(settingsStoreProvider);
    await settings.setLibraryFolders([
      for (final kept in settings.libraryFolders)
        if (kept != folder) kept,
    ]);
    ref.invalidate(storageRootsProvider);
    ref.invalidateSelf();
  }
}

final storageAccessProvider =
    AsyncNotifierProvider<StorageAccessNotifier, bool>(
      StorageAccessNotifier.new,
    );

final storageRootsProvider = FutureProvider<List<StorageRoot>>(
  (ref) => ref.watch(documentSourceProvider).storageRoots(),
);

/// The storage [path] is on: the longest top folder holding it.
StorageRoot? storageRootOf(List<StorageRoot> roots, String path) {
  StorageRoot? best;
  for (final root in roots) {
    if ((root.path == path || p.isWithin(root.path, path)) &&
        (best == null || root.path.length > best.path.length)) {
      best = root;
    }
  }
  return best;
}

/// "Storage" for the phone's own, "SD card" for a card, its own name for a
/// folder chosen on Windows.
String storageLabel(AppLocalizations l10n, StorageRoot root) =>
    switch (root.kind) {
      StorageKind.internal => l10n.phoneStorage,
      StorageKind.sdCard => l10n.sdCard,
      StorageKind.folder => p.basename(root.path),
    };

/// Its icon.
IconData storageIcon(StorageRoot root) => switch (root.kind) {
  StorageKind.internal => Icons.smartphone_outlined,
  StorageKind.sdCard => Icons.sd_card_outlined,
  StorageKind.folder => Icons.folder_special_outlined,
};

/// A folder's name as the library shows it: a storage's top folder by the
/// storage's name, any other by its own.
String folderLabel(
  AppLocalizations l10n,
  List<StorageRoot> roots,
  String path,
) {
  final root = storageRootOf(roots, path);
  return root != null && root.path == path
      ? storageLabel(l10n, root)
      : p.basename(path);
}
