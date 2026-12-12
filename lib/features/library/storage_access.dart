import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../core/platform/document_source.dart';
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

/// "Storage" for the phone's own, "SD card" for a card.
String storageLabel(AppLocalizations l10n, StorageRoot root) =>
    root.kind == StorageKind.internal ? l10n.phoneStorage : l10n.sdCard;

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
