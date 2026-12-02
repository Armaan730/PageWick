import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../core/storage/app_storage.dart';

/// First-page thumbnails for the Recent list, one PNG per document hash, in
/// app storage. They're small (about 10-30 KB each).
class ThumbnailCache {
  ThumbnailCache(Directory appStorage)
    : directory = Directory(p.join(appStorage.path, 'thumbs'));

  final Directory directory;

  File fileFor(String hash) => File(p.join(directory.path, '$hash.png'));

  bool has(String hash) => fileFor(hash).existsSync();

  Future<void> delete(String hash) async {
    final file = fileFor(hash);
    if (await file.exists()) await file.delete();
  }

  Future<File> save(String hash, Uint8List png) async {
    await directory.create(recursive: true);
    return fileFor(hash).writeAsBytes(png, flush: true);
  }
}

final thumbnailCacheProvider = Provider<ThumbnailCache>(
  (ref) => ThumbnailCache(ref.watch(appStorageDirProvider)),
);
