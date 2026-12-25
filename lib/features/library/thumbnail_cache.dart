import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../core/pdf/pdf_service.dart' show thumbnailWidth;
import '../../core/storage/app_storage.dart';

/// First-page thumbnails for the Recent list, one PNG per document hash, in
/// app storage. They're small (well under 100 KB each).
class ThumbnailCache {
  ThumbnailCache(Directory appStorage)
    : directory = Directory(p.join(appStorage.path, 'thumbs'));

  final Directory directory;

  File fileFor(String hash) => File(p.join(directory.path, '$hash.png'));

  bool has(String hash) => fileFor(hash).existsSync();

  /// Whether there is one as wide as they're made now. Older versions saved
  /// them at 160 pixels, too soft for the cards on Home.
  Future<bool> isSharp(String hash) async {
    final file = fileFor(hash);
    if (!await file.exists()) return false;
    final reader = await file.open();
    try {
      // A PNG's width is a big-endian number 16 bytes in.
      final start = await reader.read(20);
      return start.length == 20 &&
          ByteData.sublistView(start).getUint32(16) >= thumbnailWidth;
    } finally {
      await reader.close();
    }
  }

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
