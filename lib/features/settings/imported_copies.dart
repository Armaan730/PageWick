import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../core/storage/app_storage.dart';
import '../library/library_repository.dart';
import '../library/thumbnail_cache.dart';

/// A PDF that another app shared without a real path, so Pagewick keeps its
/// own copy (Android writes them to `filesDir/imported/`).
class ImportedCopy {
  const ImportedCopy({
    required this.path,
    required this.sizeBytes,
    required this.modified,
  });

  final String path;
  final int sizeBytes;
  final DateTime modified;

  String get name => p.basename(path);
}

/// The `imported` folder inside app storage. On Android, path_provider's
/// support directory is `filesDir`, the same folder FileBridge.kt copies into.
Directory importedDirectory(Directory appStorage) =>
    Directory(p.join(appStorage.path, 'imported'));

/// Every imported copy, newest first.
final importedCopiesProvider = FutureProvider.autoDispose<List<ImportedCopy>>((
  ref,
) async {
  final dir = importedDirectory(ref.watch(appStorageDirProvider));
  if (!await dir.exists()) return const [];
  final copies = <ImportedCopy>[];
  await for (final entity in dir.list()) {
    if (entity is! File) continue;
    final stat = await entity.stat();
    copies.add(
      ImportedCopy(
        path: entity.path,
        sizeBytes: stat.size,
        modified: stat.modified,
      ),
    );
  }
  copies.sort((a, b) => b.modified.compareTo(a.modified));
  return copies;
});

/// Deletes the copy and everything Pagewick kept about it: its library rows
/// (so it leaves Recent) and its thumbnail.
Future<void> deleteImportedCopy(
  ImportedCopy copy, {
  required LibraryRepository library,
  required ThumbnailCache thumbnails,
}) async {
  final file = File(copy.path);
  if (await file.exists()) await file.delete();
  for (final hash in await library.forgetPath(copy.path)) {
    await thumbnails.delete(hash);
  }
}
