import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagewick/core/storage/database.dart';
import 'package:pagewick/core/storage/tables.dart';

void main() {
  late AppDatabase db;

  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  test('a new database has the single app_state row', () async {
    final rows = await db.select(db.appState).get();

    expect(rows, hasLength(1));
    expect(rows.single.id, 0);
    expect(rows.single.wasReading, isFalse);
  });

  test('stores a document with its defaults', () async {
    await db
        .into(db.documents)
        .insert(
          DocumentsCompanion.insert(
            hash: 'abc123',
            path: '/sdcard/Download/a.pdf',
            sourceKind: SourceKind.path,
            displayName: 'a.pdf',
            sizeBytes: 1024,
            mtime: DateTime(2026, 11, 30),
          ),
        );

    final doc = await (db.select(
      db.documents,
    )..where((d) => d.hash.equals('abc123'))).getSingle();
    expect(doc.sourceKind, SourceKind.path);
    expect(doc.lastPage, 1);
    expect(doc.isFavorite, isFalse);
    expect(doc.scrollMode, isNull);
  });

  test('the same hash cannot be stored twice', () async {
    final row = DocumentsCompanion.insert(
      hash: 'same',
      path: '/a.pdf',
      sourceKind: SourceKind.path,
      displayName: 'a.pdf',
      sizeBytes: 1,
      mtime: DateTime(2026),
    );
    await db.into(db.documents).insert(row);

    expect(
      () => db.into(db.documents).insert(row),
      throwsA(isA<SqliteException>()),
    );
  });
}
