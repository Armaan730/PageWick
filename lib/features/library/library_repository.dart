import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/storage/database.dart';
import '../../core/storage/tables.dart';

/// Reads and writes the `documents` table.
class LibraryRepository {
  LibraryRepository(this._db);

  final AppDatabase _db;

  /// The most recently opened row for [path], if any.
  Future<Document?> findByPath(String path) =>
      (_db.select(_db.documents)
            ..where((d) => d.path.equals(path))
            ..orderBy([(d) => OrderingTerm.desc(d.lastOpenedAt)])
            ..limit(1))
          .getSingleOrNull();

  Future<Document?> findByHash(String hash) => (_db.select(
    _db.documents,
  )..where((d) => d.hash.equals(hash))).getSingleOrNull();

  /// Records that a document was just opened. A new hash inserts a row; a
  /// known hash updates the file facts (path, size …) but keeps reading
  /// state such as `lastPage` and `isFavorite`, so a moved or renamed file
  /// picks up where it left off.
  Future<void> recordOpened({
    required String hash,
    required String path,
    required SourceKind sourceKind,
    required String displayName,
    required int sizeBytes,
    required DateTime mtime,
    required int pageCount,
    required bool hasTextLayer,
    required bool isEncrypted,
    required DateTime openedAt,
  }) {
    final facts = DocumentsCompanion(
      path: Value(path),
      sourceKind: Value(sourceKind),
      displayName: Value(displayName),
      sizeBytes: Value(sizeBytes),
      mtime: Value(mtime),
      pageCount: Value(pageCount),
      hasTextLayer: Value(hasTextLayer),
      isEncrypted: Value(isEncrypted),
      lastOpenedAt: Value(openedAt),
    );
    return _db
        .into(_db.documents)
        .insert(
          facts.copyWith(hash: Value(hash)),
          onConflict: DoUpdate((_) => facts),
        );
  }
}

final libraryRepositoryProvider = Provider<LibraryRepository>(
  (ref) => LibraryRepository(ref.watch(databaseProvider)),
);
