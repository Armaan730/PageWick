import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../core/saving/page_map.dart';
import '../../core/storage/database.dart';
import '../../core/storage/tables.dart';

/// A document's library data at one moment: its row, bookmarks,
/// annotations and recognised text. A backup of a file keeps one, so
/// restoring the file brings back exactly what went with it.
class LibrarySnapshot {
  const LibrarySnapshot({
    required this.document,
    required this.bookmarks,
    required this.annotations,
    this.ocrPages = const [],
  });

  factory LibrarySnapshot.fromJson(Map<String, Object?> json) =>
      LibrarySnapshot(
        document: json['document'] == null
            ? null
            : Document.fromJson(json['document']! as Map<String, Object?>),
        bookmarks: [
          for (final b in json['bookmarks']! as List)
            Bookmark.fromJson(b as Map<String, Object?>),
        ],
        annotations: [
          for (final a in json['annotations']! as List)
            Annotation.fromJson(a as Map<String, Object?>),
        ],
        // Not in backups made before text recognition (v1.3).
        ocrPages: [
          for (final o in json['ocrPages'] as List? ?? const [])
            OcrPageRow.fromJson(o as Map<String, Object?>),
        ],
      );

  /// Null when the library didn't know the file.
  final Document? document;
  final List<Bookmark> bookmarks;
  final List<Annotation> annotations;
  final List<OcrPageRow> ocrPages;

  Map<String, Object?> toJson() => {
    'document': document?.toJson(),
    'bookmarks': [for (final b in bookmarks) b.toJson()],
    'annotations': [for (final a in annotations) a.toJson()],
    'ocrPages': [for (final o in ocrPages) o.toJson()],
  };
}

/// What [LibraryRepository.leavePath] puts before the path of a document
/// whose file is known to be gone from there.
const _goneMark = 'gone:';

extension DocumentPath on Document {
  /// Where the file is, or was when it's known to be gone.
  String get lastKnownPath =>
      path.startsWith(_goneMark) ? path.substring(_goneMark.length) : path;
}

/// Reads and writes the `documents` table and the bookmarks that belong to
/// each document. A document's annotations and recognised text are moved
/// and deleted with it here too; `AnnotationsRepository` and
/// `OcrRepository` read and write them otherwise.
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
  /// twice in Recent and the reader still opens where it was. A row whose
  /// file PageWick knows to be gone from [path] isn't there any more
  /// ([leavePath]), so an unrelated PDF with the same name gets none of it.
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
  /// removed from Recent. [limit] counts only the others, so that many
  /// favourites don't push out what was just opened. Updates live.
  Stream<List<Document>> watchRecent({int limit = 50}) {
    final others = _db.alias(_db.documents, 'others');
    final recent = _db.selectOnly(others)
      ..addColumns([others.hash])
      ..where(others.lastOpenedAt.isNotNull() & others.isFavorite.not())
      ..orderBy([OrderingTerm.desc(others.lastOpenedAt)])
      ..limit(limit);
    return (_db.select(_db.documents)
          ..where((d) => d.isFavorite | d.hash.isInQuery(recent))
          ..orderBy([
            (d) => OrderingTerm.desc(d.isFavorite),
            (d) => OrderingTerm.desc(d.lastOpenedAt),
          ]))
        .watch();
  }

  /// Every document the library knows, the most recently opened first and
  /// never-opened favourites last: All PDFs looks its files up in this.
  Stream<List<Document>> watchAll() => (_db.select(
    _db.documents,
  )..orderBy([(d) => OrderingTerm.desc(d.lastOpenedAt)])).watch();

  /// Stars a file that may never have been opened. A new [hash] gets a row
  /// with no reading state, which stays out of Recent until the file is
  /// opened (opening fills in the rest). A known one is the same PDF in
  /// another place (a copy): its row now points at [path], as when that copy
  /// is opened, so the star shows on the file it was tapped on.
  Future<void> addFavourite({
    required String hash,
    required String path,
    required String displayName,
    required int sizeBytes,
    required DateTime mtime,
    String? thumbPath,
  }) => _db.transaction(() async {
    if (await findByHash(hash) != null) {
      return _updateDocument(
        hash,
        DocumentsCompanion(
          path: Value(path),
          sourceKind: const Value(SourceKind.path),
          displayName: Value(displayName),
          sizeBytes: Value(sizeBytes),
          mtime: Value(mtime),
          isFavorite: const Value(true),
        ),
      );
    }
    await _db
        .into(_db.documents)
        .insert(
          DocumentsCompanion.insert(
            hash: hash,
            path: path,
            sourceKind: SourceKind.path,
            displayName: displayName,
            sizeBytes: sizeBytes,
            mtime: mtime,
            thumbPath: Value(thumbPath),
            isFavorite: const Value(true),
          ),
        );
  });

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

  /// Takes the documents at [path] off Recent and Favourites (the file was
  /// moved to the trash). Reading positions, bookmarks and annotations stay:
  /// put back from the trash, the file is the same and resumes where it was.
  Future<void> putAway(String path) => _db.transaction(() async {
    await (_db.update(_db.documents)..where((d) => d.path.equals(path))).write(
      const DocumentsCompanion(
        lastOpenedAt: Value(null),
        isFavorite: Value(false),
      ),
    );
    await leavePath(path);
  });

  /// The files of the documents at [path] are gone from there: deleted, or
  /// PageWick just put another file in their place, which it only does where
  /// there was none. They keep everything, and are found by their hash when
  /// the file turns up again, but the next PDF at [path] isn't taken for a
  /// newer version of them ([recordOpened]). [except] is the hash of the
  /// document that is there now.
  Future<void> leavePath(String path, {String? except}) =>
      (_db.update(_db.documents)..where(
            (d) => except == null
                ? d.path.equals(path)
                : d.path.equals(path) & d.hash.equals(except).not(),
          ))
          .write(DocumentsCompanion(path: Value('$_goneMark$path')));

  /// The file at [from] was moved to [to] (Move in the library): its rows
  /// follow it, so it keeps its place in Recent, its star, bookmarks and
  /// annotations, and isn't hashed again (size and date are unchanged). A
  /// file is only moved to where there is none, so rows still at [to] are of
  /// files that have gone.
  Future<void> movePath(String from, String to) => _db.transaction(() async {
    await leavePath(to);
    await (_db.update(_db.documents)..where((d) => d.path.equals(from))).write(
      DocumentsCompanion(path: Value(to), displayName: Value(p.basename(to))),
    );
  });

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
    await (_db.delete(_db.ocrPages)..where((o) => o.hash.equals(hash))).go();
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

  /// Everything the library keeps for [hash].
  Future<LibrarySnapshot> snapshot(String hash) async => LibrarySnapshot(
    document: await findByHash(hash),
    bookmarks: await _bookmarksOf(hash),
    annotations: await _annotationsOf(hash),
    ocrPages: await _ocrPagesOf(hash),
  );

  /// Whether [hash] has [annotation] on [page] already: the same mark, made
  /// at the same moment, as restoring a library backup judges it.
  Future<bool> _hasAnnotation(
    String hash,
    int page,
    Annotation annotation,
  ) async =>
      await (_db.select(_db.annotations)
            ..where(
              (a) =>
                  a.hash.equals(hash) &
                  a.page.equals(page) &
                  a.kind.equalsValue(annotation.kind) &
                  a.createdAt.equals(annotation.createdAt) &
                  a.geometry.equals(annotation.geometry),
            )
            ..limit(1))
          .getSingleOrNull() !=
      null;

  Future<List<OcrPageRow>> _ocrPagesOf(String hash) =>
      (_db.select(_db.ocrPages)
            ..where((o) => o.hash.equals(hash))
            ..orderBy([(o) => OrderingTerm.asc(o.page)]))
          .get();

  Future<List<Annotation>> _annotationsOf(String hash) =>
      (_db.select(_db.annotations)
            ..where((a) => a.hash.equals(hash))
            ..orderBy([(a) => OrderingTerm.asc(a.id)]))
          .get();

  /// The file of [oldHash] was saved with changes as the file at [path],
  /// now [newHash]; [pages] says where each old page went. The library data
  /// follows its pages: the reading position, bookmarks, annotations and
  /// recognised text. Those on deleted pages are deleted; a duplicated page
  /// gets copies of its annotations and text, while a bookmark stays with its
  /// first copy.
  ///
  /// With [keepOld] (Save as copy) the old document keeps everything and the
  /// copy gets its own; the copy isn't in Recent until it's opened.
  ///
  /// [newHash] may already be in the library: another file with the very
  /// same bytes. A copy then leaves that document's data as it is (as
  /// `DocumentSaver.saveBackupCopy` does). A saved file takes the document
  /// over, keeping it a favourite if it was one, and none of its annotations
  /// is added twice.
  Future<void> carryOver({
    required String oldHash,
    required String newHash,
    required String path,
    required String displayName,
    required int sizeBytes,
    required DateTime mtime,
    required PageMap pages,
    bool keepOld = false,
    bool withAnnotations = true,
    bool withRecognisedText = true,
  }) => _db.transaction(() async {
    if (oldHash == newHash) {
      await _updateDocument(
        newHash,
        DocumentsCompanion(sizeBytes: Value(sizeBytes), mtime: Value(mtime)),
      );
      return;
    }
    // A copy never replaces a file.
    if (keepOld) await leavePath(path, except: newHash);
    final old = await findByHash(oldHash);
    final existing = await findByHash(newHash);
    if (keepOld && existing != null) return;
    final facts = DocumentsCompanion(
      hash: Value(newHash),
      path: Value(path),
      displayName: Value(displayName),
      sizeBytes: Value(sizeBytes),
      mtime: Value(mtime),
      pageCount: Value(pages.pageCount),
      // A new picture of page 1 is made when it's next opened.
      thumbPath: const Value(null),
    );
    final row = old == null
        ? facts.copyWith(sourceKind: const Value(SourceKind.path))
        : old
              .toCompanion(false)
              .copyWith(
                hash: facts.hash,
                path: facts.path,
                displayName: facts.displayName,
                sizeBytes: facts.sizeBytes,
                mtime: facts.mtime,
                pageCount: facts.pageCount,
                thumbPath: facts.thumbPath,
                lastPage: Value(pages.newPageFor(old.lastPage)),
                // A copy is its own document: not opened, not a favourite.
                lastOpenedAt: keepOld ? const Value(null) : null,
                isFavorite: keepOld
                    ? const Value(false)
                    : existing?.isFavorite ?? false
                    ? const Value(true)
                    : null,
              );
    await _db.into(_db.documents).insertOnConflictUpdate(row);

    for (final bookmark in await _bookmarksOf(oldHash)) {
      final moved = pages.newPagesOf(bookmark.page);
      if (moved.isEmpty) continue;
      await _db
          .into(_db.bookmarks)
          .insert(
            bookmark.copyWith(hash: newHash, page: moved.first),
            mode: InsertMode.insertOrIgnore,
          );
    }
    // A copy with its annotations written into the file shows them already.
    final annotations = keepOld && !withAnnotations
        ? const <Annotation>[]
        : await _annotationsOf(oldHash);
    // Only when the document of [newHash] was there before: it may have
    // these annotations already.
    Future<bool> isThere(Annotation annotation, int page) async =>
        existing != null && await _hasAnnotation(newHash, page, annotation);
    for (final annotation in annotations) {
      final moved = pages.newPagesOf(annotation.page);
      // Moving keeps the row (and its id) for the first copy.
      final copies = keepOld ? moved : moved.skip(1);
      if (!keepOld) {
        if (moved.isEmpty || await isThere(annotation, moved.first)) {
          await (_db.delete(
            _db.annotations,
          )..where((a) => a.id.equals(annotation.id))).go();
          continue;
        }
        await (_db.update(
          _db.annotations,
        )..where((a) => a.id.equals(annotation.id))).write(
          AnnotationsCompanion(hash: Value(newHash), page: Value(moved.first)),
        );
      }
      for (final page in copies) {
        if (await isThere(annotation, page)) continue;
        await _db
            .into(_db.annotations)
            .insert(
              annotation
                  .toCompanion(false)
                  .copyWith(
                    id: const Value.absent(),
                    hash: Value(newHash),
                    page: Value(page),
                  ),
            );
      }
    }
    // Recognised text goes with its pages, to each copy of a duplicated
    // one. What the document of [newHash] had read already stays. A copy
    // with it written in as text has no use for it.
    final recognised = keepOld && !withRecognisedText
        ? const <OcrPageRow>[]
        : await _ocrPagesOf(oldHash);
    for (final row in recognised) {
      for (final page in pages.newPagesOf(row.page)) {
        await _db
            .into(_db.ocrPages)
            .insert(
              row.copyWith(hash: newHash, page: page),
              mode: InsertMode.insertOrIgnore,
            );
      }
    }
    if (keepOld) return;
    await (_db.delete(
      _db.bookmarks,
    )..where((b) => b.hash.equals(oldHash))).go();
    await (_db.delete(_db.ocrPages)..where((o) => o.hash.equals(oldHash))).go();
    await (_db.delete(
      _db.documents,
    )..where((d) => d.hash.equals(oldHash))).go();
    await (_db.update(_db.appState)
          ..where((s) => s.lastOpenDocHash.equals(oldHash)))
        .write(AppStateCompanion(lastOpenDocHash: Value(newHash)));
  });

  /// Puts [snapshot] back as the library data of the file at [path], now
  /// [hash] again (a backup was restored over it), in place of the data of
  /// [replacedHash], the file it replaced.
  ///
  /// The file may have been gone when it was put back. The document that was
  /// at [path] then keeps its data, but leaves Recent and Favourites to this
  /// one: it would only be listed there as missing.
  ///
  /// With [asCopy] the file is a copy of the backup somewhere new: it isn't
  /// in Recent or the favourites until the user puts it there.
  Future<void> restoreSnapshot(
    LibrarySnapshot snapshot, {
    required String hash,
    required String replacedHash,
    required String path,
    required int sizeBytes,
    required DateTime mtime,
    bool asCopy = false,
  }) => _db.transaction(() async {
    final replaced =
        await findByHash(replacedHash) ??
        (asCopy ? null : await findByPath(path));
    if (replacedHash != hash) await _deleteDocument(replacedHash);
    await _deleteDocument(hash);
    await (asCopy ? leavePath(path) : putAway(path));
    final document = snapshot.document;
    if (document != null) {
      await _db
          .into(_db.documents)
          .insert(
            document
                .toCompanion(false)
                .copyWith(
                  hash: Value(hash),
                  path: Value(path),
                  sizeBytes: Value(sizeBytes),
                  mtime: Value(mtime),
                  thumbPath: const Value(null),
                  // A copy is named after its own file, and so is a file
                  // that was given another name when it was moved. One from
                  // another app keeps the name it came with.
                  displayName: asCopy || document.sourceKind == SourceKind.path
                      ? Value(p.basename(path))
                      : null,
                  // Still where the user left it, as a favourite or not.
                  lastOpenedAt: Value(
                    asCopy
                        ? null
                        : replaced?.lastOpenedAt ?? document.lastOpenedAt,
                  ),
                  isFavorite: Value(
                    !asCopy && (replaced?.isFavorite ?? document.isFavorite),
                  ),
                ),
          );
    }
    for (final bookmark in snapshot.bookmarks) {
      await _db
          .into(_db.bookmarks)
          .insert(
            bookmark.copyWith(hash: hash),
            mode: InsertMode.insertOrIgnore,
          );
    }
    for (final annotation in snapshot.annotations) {
      await _db
          .into(_db.annotations)
          .insert(
            annotation
                .toCompanion(false)
                .copyWith(id: const Value.absent(), hash: Value(hash)),
          );
    }
    for (final row in snapshot.ocrPages) {
      await _db
          .into(_db.ocrPages)
          .insert(row.copyWith(hash: hash), mode: InsertMode.insertOrIgnore);
    }
    await (_db.update(_db.appState)
          ..where((s) => s.lastOpenDocHash.equals(replacedHash)))
        .write(AppStateCompanion(lastOpenDocHash: Value(hash)));
  });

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
