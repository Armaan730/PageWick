import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:pagewick/core/storage/database.dart';
import 'package:pagewick/core/storage/tables.dart';
import 'package:pagewick/features/backup/library_backup.dart';
import 'package:pagewick/features/library/library_repository.dart';
import 'package:pagewick/features/library/thumbnail_cache.dart';

import '../drift/app/generated/schema_v1.dart' as v1;

/// One phone's worth of app storage: database, thumbnails, backup tool.
class _Library {
  _Library()
    : storage = Directory.systemTemp.createTempSync('pagewick_backup'),
      db = AppDatabase(NativeDatabase.memory()) {
    thumbnails = ThumbnailCache(storage);
    backup = LibraryBackup(
      db: db,
      thumbnails: thumbnails,
      workDir: Directory(p.join(storage.path, 'backup-work')),
    );
  }

  final Directory storage;
  final AppDatabase db;
  late final ThumbnailCache thumbnails;
  late final LibraryBackup backup;

  LibraryRepository get repo => LibraryRepository(db);

  Future<void> add(
    String hash, {
    required DateTime openedAt,
    int page = 1,
    String? path,
    SourceKind kind = SourceKind.path,
  }) async {
    await repo.recordOpened(
      hash: hash,
      path: path ?? '/storage/emulated/0/$hash.pdf',
      sourceKind: kind,
      displayName: '${hash.substring(0, 4)}.pdf',
      sizeBytes: 100,
      mtime: DateTime(2026, 11),
      pageCount: 120,
      hasTextLayer: true,
      isEncrypted: false,
      openedAt: openedAt,
    );
    await repo.saveReadingPosition(
      hash,
      page: page,
      zoomRatio: 1.25,
      mode: ScrollMode.paged,
    );
  }

  Future<void> dispose() async {
    await db.close();
    if (storage.existsSync()) storage.deleteSync(recursive: true);
  }
}

final hashA = 'a' * 64;
final hashB = 'b' * 64;

void main() {
  late _Library phone;
  setUp(() => phone = _Library());
  tearDown(() => phone.dispose());

  /// A second, empty library: the same phone after a reinstall.
  Future<_Library> freshLibrary() async {
    final library = _Library();
    addTearDown(library.dispose);
    return library;
  }

  test('the library survives backup → reinstall → restore', () async {
    await phone.add(hashA, openedAt: DateTime(2026, 12, 1), page: 42);
    await phone.add(hashB, openedAt: DateTime(2026, 12, 2), page: 7);
    await phone.thumbnails.save(hashA, Uint8List.fromList([1, 2, 3]));
    final zip = await phone.backup.create(now: DateTime(2026, 12, 2, 7, 15));
    expect(p.basename(zip.path), 'PageWick-backup-2026-12-02-0715.zip');

    final reinstalled = await freshLibrary();
    final opened = await reinstalled.backup.open(zip.path);
    expect(opened.documentCount, 2);
    expect(opened.createdAt, DateTime(2026, 12, 2, 7, 15));

    expect(await reinstalled.backup.restore(opened), 2);
    await reinstalled.backup.cleanUp();

    final a = (await reinstalled.repo.findByHash(hashA))!;
    expect(a.lastPage, 42);
    expect(a.lastZoom, 1.25);
    expect(a.scrollMode, ScrollMode.paged);
    expect(a.lastOpenedAt, DateTime(2026, 12, 1));
    // The thumbnail is copied into the new storage and the row points there.
    expect(a.thumbPath, reinstalled.thumbnails.fileFor(hashA).path);
    expect(File(a.thumbPath!).readAsBytesSync(), [1, 2, 3]);
    expect((await reinstalled.repo.findByHash(hashB))!.thumbPath, isNull);
    expect((await reinstalled.repo.watchRecent().first).map((d) => d.hash), [
      hashB,
      hashA,
    ]);
    expect(reinstalled.backup.workDir.existsSync(), isFalse);
  });

  test('a document in both keeps the one read more recently', () async {
    await phone.add(hashA, openedAt: DateTime(2026, 12, 1), page: 5);
    await phone.add(hashB, openedAt: DateTime(2026, 12, 1), page: 8);
    final zip = await phone.backup.create();

    final other = await freshLibrary();
    await other.add(hashA, openedAt: DateTime(2026, 12, 3), page: 99);

    final restored = await other.backup.restore(
      await other.backup.open(zip.path),
    );

    expect(restored, 1); // only B
    expect((await other.repo.findByHash(hashA))!.lastPage, 99);
    expect((await other.repo.findByHash(hashB))!.lastPage, 8);
  });

  test('bookmarks from the backup and the phone are both kept', () async {
    await phone.add(hashA, openedAt: DateTime(2026, 12, 1));
    await phone.repo.addBookmark(hashA, 12, at: DateTime(2026, 12, 1));
    await phone.repo.addBookmark(hashA, 40, at: DateTime(2026, 12, 1));
    final zip = await phone.backup.create();

    // This phone read A more recently, so its row wins, but bookmarks merge.
    final other = await freshLibrary();
    await other.add(hashA, openedAt: DateTime(2026, 12, 3));
    await other.repo.addBookmark(hashA, 40, at: DateTime(2026, 12, 3));
    await other.repo.addBookmark(hashA, 77, at: DateTime(2026, 12, 3));

    await other.backup.restore(await other.backup.open(zip.path));

    expect(await other.repo.bookmarkedPages(hashA), [12, 40, 77]);
  });

  test(
    'an imported copy that is gone comes back without showing in Recent',
    () async {
      await phone.add(
        hashA,
        openedAt: DateTime(2026, 12, 1),
        page: 12,
        path: '/data/user/0/com.armaan730.pagewick/files/imported/shared.pdf',
        kind: SourceKind.imported,
      );
      final zip = await phone.backup.create();

      final reinstalled = await freshLibrary();
      await reinstalled.backup.restore(await reinstalled.backup.open(zip.path));

      final row = (await reinstalled.repo.findByHash(hashA))!;
      expect(row.lastOpenedAt, isNull);
      expect(row.lastPage, 12); // sharing the same file again resumes here
    },
  );

  group('refuses', () {
    Future<BackupFailure?> failureOf(String path) async {
      try {
        await phone.backup.open(path);
        return null;
      } on BackupException catch (e) {
        return e.failure;
      }
    }

    String zipOf(Map<String, List<int>> entries) {
      final archive = Archive();
      entries.forEach((name, bytes) {
        archive.addFile(ArchiveFile.bytes(name, bytes));
      });
      final file = File(p.join(phone.storage.path, 'test.zip'))
        ..writeAsBytesSync(ZipEncoder().encodeBytes(archive));
      return file.path;
    }

    List<int> manifest({int schemaVersion = 2, String app = 'pagewick'}) =>
        utf8.encode(
          jsonEncode({'app': app, 'format': 1, 'schemaVersion': schemaVersion}),
        );

    test('a file that is not a zip', () async {
      final file = File(p.join(phone.storage.path, 'notes.zip'))
        ..writeAsStringSync('hello');
      expect(await failureOf(file.path), BackupFailure.notBackup);
    });

    test('a zip that is not a PageWick backup', () async {
      expect(
        await failureOf(
          zipOf({
            'photo.jpg': [1, 2],
          }),
        ),
        BackupFailure.notBackup,
      );
      expect(
        await failureOf(
          zipOf({
            'manifest.json': manifest(app: 'other'),
            'library.sqlite': [0],
          }),
        ),
        BackupFailure.notBackup,
      );
    });

    test('a backup from a newer PageWick', () async {
      expect(
        await failureOf(
          zipOf({
            'manifest.json': manifest(schemaVersion: 99),
            'library.sqlite': [0],
          }),
        ),
        BackupFailure.tooNew,
      );
    });

    test('a backup whose database is damaged', () async {
      final opened = await phone.backup.open(
        zipOf({
          'manifest.json': manifest(),
          'library.sqlite': utf8.encode('not a database'),
        }),
      );
      await expectLater(
        phone.backup.restore(opened),
        throwsA(
          isA<BackupException>().having(
            (e) => e.failure,
            'failure',
            BackupFailure.damaged,
          ),
        ),
      );
    });
  });

  test('never writes entries outside the restore folder', () async {
    await phone.add(hashA, openedAt: DateTime(2026, 12, 1));
    final real = ZipDecoder().decodeBytes(
      (await phone.backup.create()).readAsBytesSync(),
    );
    final archive = Archive();
    for (final entry in real) {
      archive.addFile(ArchiveFile.bytes(entry.name, entry.content));
    }
    archive
      ..addFile(ArchiveFile.bytes('../evil.png', [6, 6, 6]))
      ..addFile(ArchiveFile.bytes('thumbs/../../evil2.png', [6]))
      ..addFile(ArchiveFile.bytes('thumbs/${'c' * 64}.png', [9]));
    final crafted = File(p.join(phone.storage.path, 'crafted.zip'))
      ..writeAsBytesSync(ZipEncoder().encodeBytes(archive));

    final other = await freshLibrary();
    final opened = await other.backup.open(crafted.path);

    final written = opened.directory
        .listSync(recursive: true)
        .whereType<File>()
        .map((f) => p.relative(f.path, from: opened.directory.path))
        .map((path) => path.replaceAll(r'\', '/'))
        .toSet();
    expect(written, {'library.sqlite', 'thumbs/${'c' * 64}.png'});
    expect(
      other.storage
          .listSync(recursive: true)
          .where((f) => p.basename(f.path).startsWith('evil')),
      isEmpty,
    );
  });

  test('a backup made with the v1 database is upgraded on restore', () async {
    // Build a library.sqlite exactly as PageWick v1 wrote it.
    final dir = Directory.systemTemp.createTempSync('pagewick_v1');
    addTearDown(() => dir.deleteSync(recursive: true));
    final dbFile = File(p.join(dir.path, 'library.sqlite'));
    final old = v1.DatabaseAtV1(NativeDatabase(dbFile));
    await old
        .into(old.documents)
        .insert(
          v1.DocumentsData(
            hash: hashA,
            path: '/storage/emulated/0/old.pdf',
            sourceKind: 'path',
            displayName: 'old.pdf',
            sizeBytes: 10,
            mtime: 1764547200,
            isEncrypted: 0,
            lastOpenedAt: 1764547200,
            lastPage: 33,
            isFavorite: 0,
          ),
        );
    await old.close();
    final archive = Archive()
      ..addFile(
        ArchiveFile.string(
          'manifest.json',
          jsonEncode({'app': 'pagewick', 'format': 1, 'schemaVersion': 1}),
        ),
      )
      ..addFile(ArchiveFile.bytes('library.sqlite', dbFile.readAsBytesSync()));
    final zip = File(p.join(dir.path, 'v1.zip'))
      ..writeAsBytesSync(ZipEncoder().encodeBytes(archive));

    final restored = await phone.backup.restore(
      await phone.backup.open(zip.path),
    );

    expect(restored, 1);
    expect((await phone.repo.findByHash(hashA))!.lastPage, 33);
  });
}
