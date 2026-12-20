import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/storage/database.dart';
import 'ocr_geometry.dart';
import 'recognised_page.dart';

/// Reads and writes the text recognised on scanned pages (`ocr_pages`).
/// The library repository moves and deletes the rows with their document.
class OcrRepository {
  OcrRepository(this._db);

  final AppDatabase _db;

  /// The pages of [hash] that have been read, including those where
  /// nothing was found.
  Future<Set<int>> recognisedPages(String hash) async => {
    for (final row
        in await (_db.selectOnly(_db.ocrPages)
              ..addColumns([_db.ocrPages.page])
              ..where(_db.ocrPages.hash.equals(hash)))
            .get())
      row.read(_db.ocrPages.page)!,
  };

  /// How many pages of [hash] have been read, or with [withText] only those
  /// where text was found. Updates live.
  Stream<int> watchCount(String hash, {bool withText = false}) {
    final count = _db.ocrPages.page.count();
    var which = _db.ocrPages.hash.equals(hash);
    if (withText) which = which & _db.ocrPages.content.equals('').not();
    return (_db.selectOnly(_db.ocrPages)
          ..addColumns([count])
          ..where(which))
        .map((row) => row.read(count) ?? 0)
        .watchSingle();
  }

  /// Keeps [page] as read by [engine] at [at], in place of what was read
  /// before.
  Future<void> save(
    String hash,
    RecognisedPage page, {
    required String engine,
    required DateTime at,
  }) => _db
      .into(_db.ocrPages)
      .insertOnConflictUpdate(
        OcrPagesCompanion.insert(
          hash: hash,
          page: page.page,
          content: page.text,
          lines: encodeOcrLines(page.lines),
          engine: engine,
          recognisedAt: at,
        ),
      );

  /// What was read on the pages of [hash] other than [except].
  Future<List<RecognisedPage>> pagesExcept(String hash, Set<int> except) async {
    final rows =
        await (_db.select(_db.ocrPages)..where(
              (o) => o.hash.equals(hash) & o.page.isNotIn(except.toList()),
            ))
            .get();
    return [for (final row in rows) recognisedPageFromRow(row)];
  }

  /// What was read on [page] of [hash], or null when it hasn't been.
  Future<RecognisedPage?> page(String hash, int page) async {
    final row =
        await (_db.select(_db.ocrPages)
              ..where((o) => o.hash.equals(hash) & o.page.equals(page)))
            .getSingleOrNull();
    return row == null ? null : recognisedPageFromRow(row);
  }
}

RecognisedPage recognisedPageFromRow(OcrPageRow row) =>
    RecognisedPage(page: row.page, lines: decodeOcrLines(row.lines));

final ocrRepositoryProvider = Provider<OcrRepository>(
  (ref) => OcrRepository(ref.watch(databaseProvider)),
);

/// How many pages of a document (by hash) have been read. Updates live.
final recognisedPageCountProvider = StreamProvider.autoDispose
    .family<int, String>(
      (ref, hash) => ref.watch(ocrRepositoryProvider).watchCount(hash),
    );

/// How many of those pages text was found on. Updates live.
final recognisedTextCountProvider = StreamProvider.autoDispose
    .family<int, String>(
      (ref, hash) =>
          ref.watch(ocrRepositoryProvider).watchCount(hash, withText: true),
    );
