import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../core/storage/database.dart';
import '../../core/storage/tables.dart';
import 'annotation_geometry.dart';
import 'ink.dart';

/// Text marked on one page: its line boxes (PDF coordinates) and the text.
class MarkedText {
  const MarkedText({required this.page, required this.lines, this.quote});

  final int page;
  final List<PdfRect> lines;

  /// Null when the PDF doesn't allow copying its text.
  final String? quote;
}

/// Reads and writes the `annotations` table (PLAN.md, Phase 9). Moving and
/// deleting a document's annotations with the document is done by
/// `LibraryRepository`, in the same transaction as the document.
class AnnotationsRepository {
  AnnotationsRepository(this._db);

  final AppDatabase _db;

  /// A document's annotations, page by page, oldest first. Updates live.
  Stream<List<Annotation>> watch(String hash) =>
      (_db.select(_db.annotations)
            ..where((a) => a.hash.equals(hash))
            ..orderBy([
              (a) => OrderingTerm.asc(a.page),
              (a) => OrderingTerm.asc(a.id),
            ]))
          .watch();

  /// Saves a highlight, underline or strikethrough: one row per page it
  /// covers. Pages with no boxes left after merging are skipped. Returns the
  /// new rows' ids.
  Future<List<int>> addTextMark(
    String hash, {
    required AnnotationKind kind,
    required int color,
    required Iterable<MarkedText> pieces,
    required DateTime at,
  }) => _db.transaction(() async {
    final ids = <int>[];
    for (final piece in pieces) {
      if (piece.lines.isEmpty) continue;
      final quote = piece.quote?.trim();
      ids.add(
        await _db
            .into(_db.annotations)
            .insert(
              AnnotationsCompanion.insert(
                hash: hash,
                page: piece.page,
                kind: kind,
                color: color,
                geometry: encodeRects(piece.lines),
                quote: Value(quote == null || quote.isEmpty ? null : quote),
                createdAt: at,
                updatedAt: at,
              ),
            ),
      );
    }
    return ids;
  });

  /// Saves a sticky note at [point] (PDF coordinates) on [page].
  Future<int> addNote(
    String hash, {
    required int page,
    required PdfPoint point,
    required String text,
    required int color,
    required DateTime at,
  }) => _db
      .into(_db.annotations)
      .insert(
        AnnotationsCompanion.insert(
          hash: hash,
          page: page,
          kind: AnnotationKind.note,
          color: color,
          geometry: encodePoint(point),
          note: Value(text),
          createdAt: at,
          updatedAt: at,
        ),
      );

  /// Saves a pen stroke on [page]: its [width] and [points] in PDF points.
  Future<int> addInk(
    String hash, {
    required int page,
    required double width,
    required List<PdfPoint> points,
    required int color,
    required DateTime at,
  }) => _db
      .into(_db.annotations)
      .insert(
        AnnotationsCompanion.insert(
          hash: hash,
          page: page,
          kind: AnnotationKind.ink,
          color: color,
          geometry: encodeInk(width, points),
          createdAt: at,
          updatedAt: at,
        ),
      );

  /// Changes the words of a note, or a highlight's comment (null removes
  /// the comment).
  Future<void> setNote(int id, String? text, {required DateTime at}) =>
      (_db.update(_db.annotations)..where((a) => a.id.equals(id))).write(
        AnnotationsCompanion(note: Value(text), updatedAt: Value(at)),
      );

  Future<void> delete(int id) =>
      (_db.delete(_db.annotations)..where((a) => a.id.equals(id))).go();

  /// Changes the colour of [ids].
  Future<void> setColor(Iterable<int> ids, int color, {required DateTime at}) =>
      (_db.update(_db.annotations)..where((a) => a.id.isIn(ids))).write(
        AnnotationsCompanion(color: Value(color), updatedAt: Value(at)),
      );

  /// The rows [ids] as they are now (those that still exist).
  Future<List<Annotation>> rows(Iterable<int> ids) =>
      (_db.select(_db.annotations)..where((a) => a.id.isIn(ids))).get();

  /// Takes out the rows [remove] and puts back [restore] exactly as they
  /// were (same ids), in one go: how undo and redo apply a change.
  Future<void> swap({
    required Iterable<int> remove,
    required Iterable<Annotation> restore,
  }) => _db.transaction(() async {
    await (_db.delete(_db.annotations)..where((a) => a.id.isIn(remove))).go();
    for (final row in restore) {
      await _db.into(_db.annotations).insert(row, mode: InsertMode.replace);
    }
  });

  /// Deletes several at once (strokes the eraser touched).
  Future<void> deleteAll(Iterable<int> ids) =>
      (_db.delete(_db.annotations)..where((a) => a.id.isIn(ids))).go();
}

final annotationsRepositoryProvider = Provider<AnnotationsRepository>(
  (ref) => AnnotationsRepository(ref.watch(databaseProvider)),
);

/// The annotations of one document, by its hash.
final annotationsProvider = StreamProvider.autoDispose
    .family<List<Annotation>, String>(
      (ref, hash) => ref.watch(annotationsRepositoryProvider).watch(hash),
    );
