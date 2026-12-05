// dart format width=80
// ignore_for_file: unused_local_variable, unused_import
import 'package:drift/drift.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:pagewick/core/storage/database.dart';
import 'package:flutter_test/flutter_test.dart';

import 'generated/schema.dart';

import 'generated/schema_v1.dart' as v1;
import 'generated/schema_v2.dart' as v2;
import 'generated/schema_v3.dart' as v3;

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late SchemaVerifier verifier;

  setUpAll(() {
    verifier = SchemaVerifier(GeneratedHelper());
  });

  group('simple database migrations', () {
    // These simple tests verify all possible schema updates with a simple (no
    // data) migration. This is a quick way to ensure that written database
    // migrations properly alter the schema.
    const versions = GeneratedHelper.versions;
    for (final (i, fromVersion) in versions.indexed) {
      group('from $fromVersion', () {
        for (final toVersion in versions.skip(i + 1)) {
          test('to $toVersion', () async {
            final schema = await verifier.schemaAt(fromVersion);
            final db = AppDatabase(schema.newConnection());
            await verifier.migrateAndValidate(db, toVersion);
            await db.close();
          });
        }
      });
    }
  });

  // A real library must come through every upgrade unchanged.
  test('migration from v1 to v2 keeps every row', () async {
    final opened = DateTime(2026, 12, 1, 9, 30).millisecondsSinceEpoch ~/ 1000;
    final mtime = DateTime(2026, 11, 20).millisecondsSinceEpoch ~/ 1000;
    final oldDocumentsData = [
      v1.DocumentsData(
        hash: 'a' * 64,
        path: '/storage/emulated/0/Download/book.pdf',
        sourceKind: 'path',
        displayName: 'book.pdf',
        sizeBytes: 1536,
        mtime: mtime,
        pageCount: 120,
        hasTextLayer: 1,
        isEncrypted: 0,
        lastOpenedAt: opened,
        lastPage: 42,
        lastZoom: 1.5,
        scrollMode: 'paged',
        thumbPath:
            '/data/user/0/com.armaan730.pagewick/files/thumbs/${'a' * 64}.png',
        isFavorite: 1,
      ),
      v1.DocumentsData(
        hash: 'b' * 64,
        path: '/data/user/0/com.armaan730.pagewick/files/imported/shared.pdf',
        sourceKind: 'imported',
        displayName: 'shared.pdf',
        sizeBytes: 10,
        mtime: mtime,
        isEncrypted: 1,
        lastPage: 1,
        isFavorite: 0,
      ),
    ];
    final expectedNewDocumentsData = [
      for (final row in oldDocumentsData)
        v2.DocumentsData.fromJson(row.toJson()),
    ];

    final oldAppStateData = [
      v1.AppStateData(id: 0, lastOpenDocHash: 'a' * 64, wasReading: 1),
    ];
    final expectedNewAppStateData = [
      v2.AppStateData(id: 0, lastOpenDocHash: 'a' * 64, wasReading: 1),
    ];

    await verifier.testWithDataIntegrity(
      oldVersion: 1,
      newVersion: 2,
      createOld: v1.DatabaseAtV1.new,
      createNew: v2.DatabaseAtV2.new,
      openTestedDatabase: AppDatabase.new,
      createItems: (batch, oldDb) {
        batch.insertAll(oldDb.documents, oldDocumentsData);
        batch.insertAll(oldDb.appState, oldAppStateData);
      },
      validateItems: (newDb) async {
        expect(
          await newDb.select(newDb.documents).get(),
          expectedNewDocumentsData,
        );
        expect(
          await newDb.select(newDb.appState).get(),
          expectedNewAppStateData,
        );
      },
    );
  });

  // 1.0.0 shipped with v2: its library must reach v3 untouched.
  test('migration from v2 to v3 keeps every row and adds bookmarks', () async {
    final opened = DateTime(2026, 12, 5, 8).millisecondsSinceEpoch ~/ 1000;
    final oldDocumentsData = [
      v2.DocumentsData(
        hash: 'c' * 64,
        path: '/storage/emulated/0/Download/manual.pdf',
        sourceKind: 'path',
        displayName: 'manual.pdf',
        sizeBytes: 4096,
        mtime: opened,
        pageCount: 300,
        hasTextLayer: 1,
        isEncrypted: 0,
        lastOpenedAt: opened,
        lastPage: 120,
        lastZoom: 1.25,
        scrollMode: 'continuous',
        isFavorite: 0,
      ),
    ];
    final oldAppStateData = [
      v2.AppStateData(id: 0, lastOpenDocHash: 'c' * 64, wasReading: 0),
    ];

    await verifier.testWithDataIntegrity(
      oldVersion: 2,
      newVersion: 3,
      createOld: v2.DatabaseAtV2.new,
      createNew: v3.DatabaseAtV3.new,
      openTestedDatabase: AppDatabase.new,
      createItems: (batch, oldDb) {
        batch.insertAll(oldDb.documents, oldDocumentsData);
        batch.insertAll(oldDb.appState, oldAppStateData);
      },
      validateItems: (newDb) async {
        expect(await newDb.select(newDb.documents).get(), [
          for (final row in oldDocumentsData)
            v3.DocumentsData.fromJson(row.toJson()),
        ]);
        expect(await newDb.select(newDb.appState).get(), [
          for (final row in oldAppStateData)
            v3.AppStateData.fromJson(row.toJson()),
        ]);
        expect(await newDb.select(newDb.bookmarks).get(), isEmpty);
      },
    );
  });
}
