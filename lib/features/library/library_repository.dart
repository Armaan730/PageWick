import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/storage/database.dart';
import '../../core/storage/tables.dart';

/// Reads and writes the `documents` table and the bookmarks that belong to
/// each document. A document's annotations are moved and deleted with it
/// here too; `AnnotationsRepository` reads and writes them otherwise.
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
  ///
  /// If a *different* file now sits at [path] (edited in another app, or
  /// replaced), the old row is stale: it is removed, and a brand-new row
  /// inherits its reading position, bookmarks and annotations, so the file doesn't appear
  /// twice in Recent and the reader still opens where it was.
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
  }) => _db.transaction(() async {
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
    final isNew = await findByHash(hash) == null;
    final stale =
        await (_db.select(_db.documents)
              ..where((d) => d.path.equals(path) & d.hash.equals(hash).not())
              ..orderBy([(d) => OrderingTerm.desc(d.lastOpenedAt)]))
            .get();

    var row = facts.copyWith(hash: Value(hash));
    if (isNew && stale.isNotEmpty) {
      final previous = stale.first;
      row = row.copyWith(
        lastPage: Value(previous.lastPage.clamp(1, pageCount)),
        lastZoom: Value(previous.lastZoom),
        scrollMode: Value(previous.scrollMode),
        isFavorite: Value(previous.isFavorite),
      );
    }
    await _db
        .into(_db.documents)
        .insert(row, onConflict: DoUpdate((_) => facts));
    for (final old in stale) {
      // Bookmarks beyond the new last page have nowhere to go.
      for (final bookmark in await _bookmarksOf(old.hash)) {
        if (bookmark.page > pageCount) continue;
        await _db
            .into(_db.bookmarks)
            .insert(
              bookmark.copyWith(hash: hash),
              mode: InsertMode.insertOrIgnore,
            );
      }
      // So do annotations; the rest move with the document.
      await (_db.update(_db.annotations)..where(
            (a) =>
                a.hash.equals(old.hash) &
                a.page.isSmallerOrEqualValue(pageCount),
          ))
          .write(AnnotationsCompanion(hash: Value(hash)));
      await _deleteDocument(old.hash);
    }
  });

  /// The home screen's list: favourites first, then documents opened
  /// before, each most recent first. A favourite stays even after it is
  /// removed from Recent. Updates live.
  Stream<List<Document>> watchRecent({int limit = 50}) =>
      (_db.select(_db.documents)
            ..where((d) => d.lastOpenedAt.isNotNull() | d.isFavorite)
            ..orderBy([
              (d) => OrderingTerm.desc(d.isFavorite),
              (d) => OrderingTerm.desc(d.lastOpenedAt),
            ])
            ..limit(limit))
          .watch();

  Future<void> setFavorite(String hash, bool favorite) =>
      _updateDocument(hash, DocumentsCompanion(isFavorite: Value(favorite)));

  /// Saves where the reader is in a document.
  Future<void> saveReadingPosition(
    String hash, {
    required int page,
    required double zoomRatio,
    required ScrollMode mode,
  }) => (_db.update(_db.documents)..where((d) => d.hash.equals(hash))).write(
    DocumentsCompanion(
      lastPage: Value(page),
      lastZoom: Value(zoomRatio),
      scrollMode: Value(mode),
    ),
  );

  // ---- Recent list -----------------------------------------------------

  Future<void> setThumbPath(String hash, String path) =>
      _updateDocument(hash, DocumentsCompanion(thumbPath: Value(path)));

  /// Takes a document off the Recent list but keeps its reading position,
  /// so opening it again later still resumes. Returns when it was opened,
  /// for Undo.
  Future<DateTime?> removeFromRecent(String hash) async {
    final openedAt = (await findByHash(hash))?.lastOpenedAt;
    await _updateDocument(
      hash,
      const DocumentsCompanion(lastOpenedAt: Value(null)),
    );
    return openedAt;
  }

  /// Empties the Recent list; reading positions are kept.
  Future<void> clearRecent() => _db
      .update(_db.documents)
      .write(const DocumentsCompanion(lastOpenedAt: Value(null)));

  /// Forgets every document stored at [path] (an imported copy being
  /// deleted). Returns their hashes, so their thumbnails can go too.
  Future<List<String>> forgetPath(String path) async {
    final rows = await (_db.select(
      _db.documents,
    )..where((d) => d.path.equals(path))).get();
    await _db.transaction(() async {
      for (final row in rows) {
        await _deleteDocument(row.hash);
      }
    });
    return [for (final row in rows) row.hash];
  }

  /// A document and everything keyed by its hash.
  Future<void> _deleteDocument(String hash) async {
    await (_db.delete(_db.bookmarks)..where((b) => b.hash.equals(hash))).go();
    await (_db.delete(_db.annotations)..where((a) => a.hash.equals(hash))).go();
    await (_db.delete(_db.documents)..where((d) => d.hash.equals(hash))).go();
  }

  Future<void> restoreToRecent(String hash, DateTime openedAt) =>
      _updateDocument(hash, DocumentsCompanion(lastOpenedAt: Value(openedAt)));

  /// The file was found again somewhere else (Locate…): point the row there.
  Future<void> relink(
    String hash, {
    required String path,
    required int sizeBytes,
    required DateTime mtime,
  }) => _updateDocument(
    hash,
    DocumentsCompanion(
      path: Value(path),
      sizeBytes: Value(sizeBytes),
      mtime: Value(mtime),
    ),
  );

  Future<void> _updateDocument(String hash, DocumentsCompanion values) =>
      (_db.update(
        _db.documents,
      )..where((d) => d.hash.equals(hash))).write(values);

  // ---- Bookmarks -----------------------------------------------------------

  /// The bookmarked pages of a document, in page order.
  Future<List<int>> bookmarkedPages(String hash) async => [
    for (final bookmark in await _bookmarksOf(hash)) bookmark.page,
  ];

  Future<List<Bookmark>> _bookmarksOf(String hash) =>
      (_db.select(_db.bookmarks)
            ..where((b) => b.hash.equals(hash))
            ..orderBy([(b) => OrderingTerm.asc(b.page)]))
          .get();

  /// Bookmarking a page twice keeps the first bookmark.
  Future<void> addBookmark(String hash, int page, {required DateTime at}) => _db
      .into(_db.bookmarks)
      .insert(
        BookmarksCompanion.insert(hash: hash, page: page, createdAt: at),
        mode: InsertMode.insertOrIgnore,
      );

  Future<void> removeBookmark(String hash, int page) => (_db.delete(
    _db.bookmarks,
  )..where((b) => b.hash.equals(hash) & b.page.equals(page))).go();

  // ---- app_state: reopening after Android kills the app ------------------

  Future<AppStateData> appState() =>
      (_db.select(_db.appState)..where((s) => s.id.equals(0))).getSingle();

  /// A document is open in the reader. If the app is killed now, the next
  /// cold start reopens it.
  Future<void> setReading(String hash) => _writeAppState(
    AppStateCompanion(
      lastOpenDocHash: Value(hash),
      wasReading: const Value(true),
    ),
  );

  /// The user left the reader themselves, so don't reopen it.
  Future<void> clearReading() =>
      _writeAppState(const AppStateCompanion(wasReading: Value(false)));

  Future<void> _writeAppState(AppStateCompanion values) =>
      (_db.update(_db.appState)..where((s) => s.id.equals(0))).write(values);
}

final libraryRepositoryProvider = Provider<LibraryRepository>(
  (ref) => LibraryRepository(ref.watch(databaseProvider)),
);
