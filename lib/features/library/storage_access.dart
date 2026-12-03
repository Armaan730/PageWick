import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/platform/document_source.dart';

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
