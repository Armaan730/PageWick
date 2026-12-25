import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagewick/core/saving/document_saver.dart';
import 'package:pagewick/core/saving/page_map.dart';
import 'package:pagewick/core/storage/database.dart';
import 'package:pagewick/core/storage/tables.dart';
import 'package:pagewick/features/library/library_repository.dart';
import 'package:path/path.dart' as p;

import '../helpers.dart';

void main() {
  group('PageMap', () {
    test('identity keeps every page where it was', () {
      final map = PageMap.identity(3);
      expect(map.sources, [1, 2, 3]);
      expect(map.newPagesOf(2), [2]);
      expect(map.newPageFor(3), 3);
    });

    test('follows moved, duplicated and deleted pages', () {
      // Old page 2 deleted, page 3 moved first, page 1 duplicated.
      const map = PageMap([3, 1, 1, null]);
      expect(map.pageCount, 4);
      expect(map.newPagesOf(1), [2, 3]);
      expect(map.newPagesOf(2), isEmpty);
      expect(map.newPagesOf(3), [1]);
      expect(map.newPageFor(1), 2);
      // Deleted: the nearest kept page before it.
      expect(map.newPageFor(2), 2);
    });

    test('a deleted first page goes to the next kept page', () {
      const map = PageMap([null, 3, 2]);
      expect(map.newPageFor(1), 3); // old page 2 is now page 3
    });

    test('with nothing of the old pages left, page 1', () {
      expect(const PageMap([null, null]).newPageFor(5), 1);
    });

    test('equal maps are equal', () {
      expect(const PageMap([1, 2]), PageMap.identity(2));
      expect(const PageMap([2, 1]), isNot(PageMap.identity(2)));
    });
  });

  late AppDatabase db;
  late LibraryRepository library;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    library = LibraryRepository(db);
  });
  tearDown(() => db.close());

  Future<void> record(
    String hash, {
    String? path,
    int pageCount = 3,
    int lastPage = 1,
  }) async {
    await library.recordOpened(
      hash: hash,
      path: path ?? '/docs/$hash.pdf',
      sourceKind: SourceKind.path,
      displayName: '$hash.pdf',
      sizeBytes: 1,
      mtime: DateTime(2026),
      pageCount: pageCount,
      hasTextLayer: true,
      isEncrypted: false,
      openedAt: DateTime(2026, 12, 1),
    );
    await library.saveReadingPosition(
      hash,
      page: lastPage,
      zoomRatio: 1,
      mode: ScrollMode.continuous,
    );
  }

  Future<void> annotate(String hash, int page, String note) => db
      .into(db.annotations)
      .insert(
        AnnotationsCompanion.insert(
          hash: hash,
          page: page,
          kind: AnnotationKind.note,
          color: 0xFFFFEB3B,
          geometry: '{}',
          note: Value(note),
          createdAt: DateTime(2026),
          updatedAt: DateTime(2026),
        ),
      );

  Future<List<(int, String)>> annotationsOf(String hash) async {
    final rows = await (db.select(
      db.annotations,
    )..where((a) => a.hash.equals(hash))).get();
    return [for (final a in rows) (a.page, a.note!)]
      ..sort((a, b) => a.$1 != b.$1 ? a.$1 - b.$1 : a.$2.compareTo(b.$2));
  }

  Future<void> recognise(String hash, int page, String text) => db
      .into(db.ocrPages)
      .insertOnConflictUpdate(
        OcrPagesCompanion.insert(
          hash: hash,
          page: page,
          content: text,
          lines: '[]',
          engine: 'fake',
          recognisedAt: DateTime(2026, 12, 8),
        ),
      );

  Future<List<(int, String)>> textOf(String hash) async {
    final rows = await (db.select(
      db.ocrPages,
    )..where((o) => o.hash.equals(hash))).get();
    return [for (final o in rows) (o.page, o.content)]
      ..sort((a, b) => a.$1 - b.$1);
  }

  Future<void> carry(String oldHash, PageMap pages, {bool keepOld = false}) =>
      library.carryOver(
        oldHash: oldHash,
        newHash: 'new',
        path: '/docs/new.pdf',
        displayName: 'new.pdf',
        sizeBytes: 9,
        mtime: DateTime(2026, 12, 7),
        pages: pages,
        keepOld: keepOld,
      );

  group('carryOver', () {
    setUp(() async {
      await record('old', lastPage: 3);
      await library.setFavorite('old', true);
      await library.addBookmark('old', 1, at: DateTime(2026));
      await library.addBookmark('old', 3, at: DateTime(2026));
      await annotate('old', 1, 'one');
      await annotate('old', 2, 'two');
      await annotate('old', 3, 'three');
      for (final page in [1, 2, 3]) {
        await recognise('old', page, 'p$page');
      }
      await library.setReading('old');
    });

    test('moves everything along a reorder', () async {
      await carry('old', const PageMap([3, 1, 2]));

      expect(await library.findByHash('old'), isNull);
      final row = (await library.findByHash('new'))!;
      expect(row.path, '/docs/new.pdf');
      expect(row.pageCount, 3);
      expect(row.lastPage, 1); // old page 3 is now first
      expect(row.isFavorite, isTrue);
      expect(row.thumbPath, isNull);
      expect(await library.bookmarkedPages('new'), [1, 2]);
      expect(await library.bookmarkedPages('old'), isEmpty);
      expect(await annotationsOf('new'), [
        (1, 'three'),
        (2, 'one'),
        (3, 'two'),
      ]);
      expect(await annotationsOf('old'), isEmpty);
      expect(await textOf('new'), [(1, 'p3'), (2, 'p1'), (3, 'p2')]);
      expect(await textOf('old'), isEmpty);
      expect((await library.appState()).lastOpenDocHash, 'new');
    });

    test('deletes what was on deleted pages and copies duplicates', () async {
      // Page 2 deleted, page 1 twice.
      await carry('old', const PageMap([1, 1, 3]));

      expect(await annotationsOf('new'), [
        (1, 'one'),
        (2, 'one'),
        (3, 'three'),
      ]);
      // A bookmark stays with the first copy only.
      expect(await library.bookmarkedPages('new'), [1, 3]);
      // Recognised text goes to both copies.
      expect(await textOf('new'), [(1, 'p1'), (2, 'p1'), (3, 'p3')]);
    });

    test('a copy leaves the original as it was', () async {
      await carry('old', const PageMap([2, 3]), keepOld: true);

      final old = (await library.findByHash('old'))!;
      expect(old.lastPage, 3);
      expect(old.isFavorite, isTrue);
      expect(await library.bookmarkedPages('old'), [1, 3]);
      expect(await annotationsOf('old'), [
        (1, 'one'),
        (2, 'two'),
        (3, 'three'),
      ]);
      expect((await library.appState()).lastOpenDocHash, 'old');

      final copy = (await library.findByHash('new'))!;
      expect(copy.lastPage, 2);
      expect(copy.lastOpenedAt, isNull); // not in Recent until opened
      expect(copy.isFavorite, isFalse);
      expect(await library.bookmarkedPages('new'), [2]);
      expect(await annotationsOf('new'), [(1, 'two'), (2, 'three')]);
      expect(await textOf('old'), [(1, 'p1'), (2, 'p2'), (3, 'p3')]);
      expect(await textOf('new'), [(1, 'p2'), (2, 'p3')]);
    });

    test('a copy with the same bytes as an earlier one leaves that one as it '
        'was', () async {
      await carry('old', const PageMap([2, 3]), keepOld: true);
      await library.setFavorite('new', true);
      await annotate('new', 1, 'added to the first copy');

      // The same copy again: same bytes, so the same hash.
      await library.carryOver(
        oldHash: 'old',
        newHash: 'new',
        path: '/docs/new (1).pdf',
        displayName: 'new (1).pdf',
        sizeBytes: 9,
        mtime: DateTime(2026, 12, 8),
        pages: const PageMap([2, 3]),
        keepOld: true,
      );

      final copy = (await library.findByHash('new'))!;
      expect(copy.path, '/docs/new.pdf');
      expect(copy.isFavorite, isTrue);
      expect(await annotationsOf('new'), [
        (1, 'added to the first copy'),
        (1, 'two'),
        (2, 'three'),
      ]);
      expect(await library.bookmarkedPages('new'), [2]);
    });

    test('a file saved to match another document adds nothing twice', () async {
      // Another file with the bytes the save will produce, already in the
      // library with one of the same annotations.
      await record('new', path: '/docs/other.pdf');
      await library.setFavorite('old', false);
      await library.setFavorite('new', true);
      await annotate('new', 1, 'one');
      await recognise('new', 1, 'read on the other file');

      await carry('old', PageMap.identity(3));

      final row = (await library.findByHash('new'))!;
      expect(row.path, '/docs/new.pdf');
      expect(row.isFavorite, isTrue);
      expect(await annotationsOf('new'), [
        (1, 'one'),
        (2, 'two'),
        (3, 'three'),
      ]);
      expect(await annotationsOf('old'), isEmpty);
      expect(await textOf('new'), [
        (1, 'read on the other file'),
        (2, 'p2'),
        (3, 'p3'),
      ]);
      expect(await textOf('old'), isEmpty);
      expect(await library.findByHash('old'), isNull);
    });

    test('an unchanged file only gets its new size and date', () async {
      await library.carryOver(
        oldHash: 'old',
        newHash: 'old',
        path: '/docs/old.pdf',
        displayName: 'old.pdf',
        sizeBytes: 42,
        mtime: DateTime(2026, 12, 7),
        pages: PageMap.identity(3),
      );

      final row = (await library.findByHash('old'))!;
      expect(row.sizeBytes, 42);
      expect(row.lastPage, 3);
      expect(await annotationsOf('old'), hasLength(3));
    });

    test('a snapshot puts it all back', () async {
      final before = await library.snapshot('old');
      final json =
          jsonDecode(jsonEncode(before.toJson())) as Map<String, Object?>;
      final read = LibrarySnapshot.fromJson(json);
      expect(read.annotations, hasLength(3));
      expect(read.ocrPages.map((o) => o.content), ['p1', 'p2', 'p3']);
      // A backup made before text recognition.
      expect(
        LibrarySnapshot.fromJson({...json}..remove('ocrPages')).ocrPages,
        isEmpty,
      );
      await carry('old', const PageMap([2]));

      await library.restoreSnapshot(
        before,
        hash: 'old',
        replacedHash: 'new',
        path: '/docs/old.pdf',
        sizeBytes: 1,
        mtime: DateTime(2026),
      );

      expect(await library.findByHash('new'), isNull);
      expect((await library.findByHash('old'))!.lastPage, 3);
      expect(await library.bookmarkedPages('old'), [1, 3]);
      expect(await annotationsOf('old'), [
        (1, 'one'),
        (2, 'two'),
        (3, 'three'),
      ]);
      expect(await textOf('old'), [(1, 'p1'), (2, 'p2'), (3, 'p3')]);
      expect(await textOf('new'), isEmpty);
      expect((await library.appState()).lastOpenDocHash, 'old');
    });

    test('a file changed by another app loses its recognised text, which '
        'may no longer match', () async {
      // The same path, new bytes: opened again, it's a new document.
      await record('changed', path: '/docs/old.pdf');

      expect(await library.findByHash('old'), isNull);
      expect(await annotationsOf('changed'), hasLength(3));
      expect(await textOf('changed'), isEmpty);
      expect(await textOf('old'), isEmpty);
    });
  });

  group('DocumentSaver', () {
    late Directory dir;
    late FakePdfService pdf;
    late FakeDocumentSource source;
    late File original;
    var clock = DateTime(2026, 12, 7, 10);
    // The "fingerprint" is the content, so tests can read it.
    late Future<String> Function(String path) hashFile;

    DocumentSaver saver({int keepBackups = 20, int maxBytes = 1 << 30}) =>
        DocumentSaver(
          pdf: pdf,
          library: library,
          source: source,
          hashFile: hashFile,
          backupsDir: Directory(p.join(dir.path, 'backups')),
          workDir: Directory(p.join(dir.path, 'work')),
          now: () => clock = clock.add(const Duration(minutes: 1)),
          keepBackups: keepBackups,
          maxBackupBytes: maxBytes,
        );

    Future<void> writeV2(String path) async =>
        File(path).writeAsString('%PDF v2');

    setUp(() async {
      dir = Directory.systemTemp.createTempSync('pagewick_save');
      pdf = FakePdfService(pageCount: 2);
      source = FakeDocumentSource();
      hashFile = (path) async => File(path).readAsStringSync();
      original = File(p.join(dir.path, 'Book.pdf'))
        ..writeAsStringSync('%PDF v1');
      await record('%PDF v1', path: original.path, lastPage: 3);
      await annotate('%PDF v1', 3, 'kept');
    });
    tearDown(() => dir.deleteSync(recursive: true));

    List<String> folder() =>
        dir.listSync().map((e) => p.basename(e.path)).toList()..sort();

    test('replaces the file, keeps a backup and moves the library', () async {
      final saved = await saver().replace(
        path: original.path,
        oldHash: '%PDF v1',
        pages: const PageMap([3, 1]),
        write: writeV2,
      );

      expect(original.readAsStringSync(), '%PDF v2');
      expect(saved.hash, '%PDF v2');
      expect(folder(), ['Book.pdf', 'backups']); // no temp file left
      expect(source.scannedFiles, [original.path]);

      final row = (await library.findByHash('%PDF v2'))!;
      expect(row.pageCount, 2);
      expect(row.lastPage, 1);
      expect(await annotationsOf('%PDF v2'), [(1, 'kept')]);
      expect(await library.findByHash('%PDF v1'), isNull);

      final backups = await saver().backups();
      expect(backups, hasLength(1));
      final backup = backups.single;
      expect(backup.folder, saved.backup);
      expect(File(backup.file).readAsStringSync(), '%PDF v1');
      expect(p.basename(backup.file), 'Book.pdf');
      expect(backup.originalPath, original.path);
      expect(backup.hash, '%PDF v1');
      expect(backup.library.document!.lastPage, 3);
      expect(backup.library.annotations.single.page, 3);
    });

    test('a file that comes out wrong leaves everything alone', () async {
      pdf.pageCount = 5; // not the 2 pages expected

      await expectLater(
        saver().replace(
          path: original.path,
          oldHash: '%PDF v1',
          pages: const PageMap([3, 1]),
          write: writeV2,
        ),
        throwsA(
          isA<SaveFailed>().having(
            (e) => e.failure,
            'failure',
            SaveFailure.verifyFailed,
          ),
        ),
      );

      expect(original.readAsStringSync(), '%PDF v1');
      expect(folder(), ['Book.pdf']);
      expect(await annotationsOf('%PDF v1'), [(3, 'kept')]);
      expect(source.scannedFiles, isEmpty);
    });

    test('a file that won\'t open counts as wrong', () async {
      pdf.damaged = true;

      await expectLater(
        saver().replace(
          path: original.path,
          oldHash: '%PDF v1',
          pages: const PageMap([3, 1]),
          write: writeV2,
        ),
        throwsA(isA<SaveFailed>()),
      );
      expect(original.readAsStringSync(), '%PDF v1');
      expect(folder(), ['Book.pdf']);
    });

    test('a failed write says why and leaves no temp file', () async {
      await expectLater(
        saver().replace(
          path: original.path,
          oldHash: '%PDF v1',
          pages: const PageMap([3, 1]),
          write: (path) async {
            await File(path).writeAsString('%PDF half');
            throw const FileSystemException(
              'write',
              '',
              OSError('No space left on device', 28),
            );
          },
        ),
        throwsA(
          isA<SaveFailed>().having(
            (e) => e.failure,
            'failure',
            SaveFailure.noSpace,
          ),
        ),
      );
      expect(original.readAsStringSync(), '%PDF v1');
      expect(folder(), ['Book.pdf']);
    });

    test('an encrypted file is checked with its password', () async {
      pdf = FakePdfService(password: 'secret', pageCount: 2);

      await saver().replace(
        path: original.path,
        oldHash: '%PDF v1',
        pages: const PageMap([1, 2]),
        write: writeV2,
        password: 'secret',
      );
      expect(original.readAsStringSync(), '%PDF v2');

      // A file that wants a different password isn't accepted.
      await expectLater(
        saver().replace(
          path: original.path,
          oldHash: '%PDF v2',
          pages: const PageMap([1, 2]),
          write: (path) async => File(path).writeAsString('%PDF v3'),
          password: 'wrong',
        ),
        throwsA(isA<SaveFailed>()),
      );
      expect(original.readAsStringSync(), '%PDF v2');
    });

    Matcher failsWith(SaveFailure failure) =>
        throwsA(isA<SaveFailed>().having((e) => e.failure, 'failure', failure));

    test('a file changed since it was opened is left alone', () async {
      await expectLater(
        saver().replace(
          path: original.path,
          oldHash: '%PDF v1',
          pages: const PageMap([3, 1]),
          write: (path) async {
            await writeV2(path);
            original.writeAsStringSync('%PDF from another app');
          },
        ),
        failsWith(SaveFailure.changed),
      );

      expect(original.readAsStringSync(), '%PDF from another app');
      expect(folder(), ['Book.pdf', 'backups']);
      expect(await saver().backups(), isEmpty);
      expect(await annotationsOf('%PDF v1'), [(3, 'kept')]);
    });

    test('so is one that changes while it is being checked', () async {
      hashFile = (path) async {
        final hash = File(path).readAsStringSync();
        if (path == original.path) {
          original.writeAsStringSync('%PDF from another app');
        }
        return hash;
      };

      await expectLater(
        saver().replace(
          path: original.path,
          oldHash: '%PDF v1',
          pages: const PageMap([3, 1]),
          write: writeV2,
        ),
        failsWith(SaveFailure.changed),
      );
      expect(original.readAsStringSync(), '%PDF from another app');
      expect(await saver().backups(), isEmpty);
    });

    test('two saves of one PDF: the first to finish wins, whole', () async {
      final written = Completer<String>();
      final goOn = Completer<void>();
      final slow = saver().replace(
        path: original.path,
        oldHash: '%PDF v1',
        pages: const PageMap([3, 1]),
        write: (path) async {
          await File(path).writeAsString('%PDF slow');
          written.complete(path);
          await goOn.future;
        },
      );
      final slowEnds = expectLater(slow, failsWith(SaveFailure.changed));
      final slowTemp = File(await written.future);

      await saver().replace(
        path: original.path,
        oldHash: '%PDF v1',
        pages: const PageMap([1, 2]),
        write: writeV2,
      );
      // The other one's file is still its own.
      expect(slowTemp.readAsStringSync(), '%PDF slow');
      goOn.complete();
      await slowEnds;

      expect(original.readAsStringSync(), '%PDF v2');
      expect(folder(), ['Book.pdf', 'backups']); // no temp file left
      final backup = (await saver().backups()).single;
      expect(File(backup.file).readAsStringSync(), '%PDF v1');
    });

    test('clears what interrupted saves left in the folder', () async {
      File temp(String name, Duration age) => File(p.join(dir.path, name))
        ..writeAsStringSync('half')
        ..setLastModifiedSync(DateTime.now().subtract(age));
      // One as they were named up to 1.7.0, one as they are now.
      temp('Other.pdf.pagewick-tmp', const Duration(days: 2));
      temp('123-0.pagewick-tmp', const Duration(days: 2));
      // Another PageWick may still be writing this one.
      temp('456-0.pagewick-tmp', const Duration(minutes: 1));
      temp('Old.pdf', const Duration(days: 2));

      await saver().replace(
        path: original.path,
        oldHash: '%PDF v1',
        pages: const PageMap([3, 1]),
        write: writeV2,
      );

      expect(folder(), [
        '456-0.pagewick-tmp',
        'Book.pdf',
        'Old.pdf',
        'backups',
      ]);
    });

    test('the file beside it has a short name, whatever the PDF has', () async {
      // Android allows 255 bytes, which the PDF's own name can come close to.
      late String temp;
      await saver().replace(
        path: original.path,
        oldHash: '%PDF v1',
        pages: const PageMap([3, 1]),
        write: (path) {
          temp = path;
          return writeV2(path);
        },
      );
      expect(p.basename(temp), isNot(contains('Book')));
      expect(p.dirname(temp), dir.path);
    });

    test('keeps only the newest backups', () async {
      for (var version = 2; version <= 5; version++) {
        await saver(keepBackups: 2).replace(
          path: original.path,
          oldHash: '%PDF v${version - 1}',
          pages: const PageMap([1, 2]),
          write: (path) async => File(path).writeAsString('%PDF v$version'),
        );
      }

      final backups = await saver().backups();
      expect(
        [for (final b in backups) File(b.file).readAsStringSync()],
        ['%PDF v4', '%PDF v3'],
      );
    });

    test('keeps backups under the size limit, but always the newest', () async {
      for (var version = 2; version <= 3; version++) {
        await saver(maxBytes: 1).replace(
          path: original.path,
          oldHash: '%PDF v${version - 1}',
          pages: const PageMap([1, 2]),
          write: (path) async => File(path).writeAsString('%PDF v$version'),
        );
      }

      final backups = await saver().backups();
      expect(backups, hasLength(1));
      expect(File(backups.single.file).readAsStringSync(), '%PDF v2');
    });

    test('saves a copy in Documents and leaves the original', () async {
      final saved = await saver().saveCopy(
        name: 'Book (pages).pdf',
        oldHash: '%PDF v1',
        pages: const PageMap([3, 1]),
        write: writeV2,
      );

      expect(saved.path, endsWith('/Documents/PageWick/Book (pages).pdf'));
      expect(saved.hash, '%PDF v2');
      expect(saved.backup, isNull);
      expect(utf8.decode(source.documents['Book (pages).pdf']!), '%PDF v2');
      expect(original.readAsStringSync(), '%PDF v1');
      expect(Directory(p.join(dir.path, 'work')).listSync(), isEmpty);

      expect(await annotationsOf('%PDF v1'), [(3, 'kept')]);
      expect(await annotationsOf('%PDF v2'), [(1, 'kept')]);
      final copy = (await library.findByHash('%PDF v2'))!;
      expect(copy.path, saved.path);
      expect(copy.lastOpenedAt, isNull);
    });

    group('earlier versions', () {
      /// Saves "%PDF v2" over the original and returns the backup of v1.
      Future<DocumentBackup> saveOver() async {
        await saver().replace(
          path: original.path,
          oldHash: '%PDF v1',
          pages: const PageMap([3, 1]),
          write: writeV2,
        );
        return (await saver().backups()).single;
      }

      test('a backup knows its size and name', () async {
        final backup = await saveOver();
        expect(backup.sizeBytes, '%PDF v1'.length);
        expect(backup.name, 'Book.pdf');
      });

      test('restoring puts the file and its library data back', () async {
        final backup = await saveOver();
        await annotate('%PDF v2', 1, 'added later');
        source.scannedFiles.clear();

        final path = await saver().restore(backup);

        expect(path, original.path);
        expect(original.readAsStringSync(), '%PDF v1');
        expect(source.scannedFiles, [original.path]);
        expect(folder(), ['Book.pdf', 'backups']); // no temp file left
        final row = (await library.findByHash('%PDF v1'))!;
        expect(row.path, original.path);
        expect(row.lastPage, 3);
        expect(await annotationsOf('%PDF v1'), [(3, 'kept')]);
        expect(await library.findByHash('%PDF v2'), isNull);

        // The version it replaced is now the earlier one, with its data.
        final now = await saver().backups();
        expect(now, hasLength(1));
        expect(File(now.single.file).readAsStringSync(), '%PDF v2');
        expect(
          [for (final a in now.single.library.annotations) a.note],
          ['kept', 'added later'],
        );
        expect(Directory(backup.folder).existsSync(), isFalse);
      });

      test('restoring can be undone the same way', () async {
        final backup = await saveOver();
        await saver().restore(backup);
        await saver().restore((await saver().backups()).single);

        expect(original.readAsStringSync(), '%PDF v2');
        expect(await annotationsOf('%PDF v2'), [(1, 'kept')]);
        expect(await library.findByHash('%PDF v1'), isNull);
      });

      test('a file that is gone is put back', () async {
        final backup = await saveOver();
        original.deleteSync();

        await saver().restore(backup);

        expect(original.readAsStringSync(), '%PDF v1');
        expect(await saver().backups(), isEmpty);
        expect((await library.findByHash('%PDF v1'))!.lastPage, 3);
      });

      test('put back, it is in the library once, with its star', () async {
        final backup = await saveOver();
        await library.recordOpened(
          hash: '%PDF v2',
          path: original.path,
          sourceKind: SourceKind.path,
          displayName: 'Book.pdf',
          sizeBytes: 7,
          mtime: DateTime(2026),
          pageCount: 2,
          hasTextLayer: true,
          isEncrypted: false,
          openedAt: DateTime(2026, 12, 8),
        );
        await library.setFavorite('%PDF v2', true);
        original.deleteSync();

        await saver().restore(backup);

        final row = (await library.findByPath(original.path))!;
        expect(row.hash, '%PDF v1');
        expect(row.isFavorite, isTrue);
        // The newer version keeps its data, but nothing lists it.
        final newer = (await library.findByHash('%PDF v2'))!;
        expect(newer.lastOpenedAt, isNull);
        expect(newer.isFavorite, isFalse);
        expect(await annotationsOf('%PDF v2'), [(1, 'kept')]);
      });

      test('a file renamed since keeps its new name', () async {
        await saveOver();
        final renamed = p.join(dir.path, 'Book (1).pdf');
        original.renameSync(renamed);
        await library.movePath(original.path, renamed);
        await saver().followMove(original.path, renamed);

        final path = await saver().restore((await saver().backups()).single);

        expect(path, renamed);
        final row = (await library.findByHash('%PDF v1'))!;
        expect(row.displayName, 'Book (1).pdf');
      });

      test('a file whose folder is gone too is put back in it', () async {
        final folder = Directory(p.join(dir.path, 'Taxes', '2025'))
          ..createSync(recursive: true);
        final file = File(p.join(folder.path, 'Book.pdf'))
          ..writeAsStringSync('%PDF v1');
        await saver().replace(
          path: file.path,
          oldHash: '%PDF v1',
          pages: const PageMap([3, 1]),
          write: writeV2,
        );
        final backup = (await saver().backups()).single;
        folder.parent.deleteSync(recursive: true);

        expect(await saver().restore(backup), file.path);

        expect(file.readAsStringSync(), '%PDF v1');
        expect(folder.listSync(), hasLength(1)); // no temp file left
        expect(await saver().backups(), isEmpty);
      });

      test('a failed restore leaves the file and the versions alone', () async {
        final backup = await saveOver();
        File(backup.file).deleteSync(); // can't be copied

        await expectLater(saver().restore(backup), throwsA(isA<SaveFailed>()));

        expect(original.readAsStringSync(), '%PDF v2');
        expect(folder(), ['Book.pdf', 'backups']);
        expect((await saver().backups()), isEmpty); // its file is gone
        expect(
          Directory(p.join(dir.path, 'backups')).listSync(),
          hasLength(1),
          reason: 'no backup of the current file was left behind',
        );
        expect(await annotationsOf('%PDF v2'), [(1, 'kept')]);
      });

      test('a file that changes during a restore is left alone', () async {
        final backup = await saveOver();
        hashFile = (path) async {
          final hash = File(path).readAsStringSync();
          if (path == original.path) {
            original.writeAsStringSync('%PDF from another app');
          }
          return hash;
        };

        await expectLater(
          saver().restore(backup),
          failsWith(SaveFailure.changed),
        );

        expect(original.readAsStringSync(), '%PDF from another app');
        expect(folder(), ['Book.pdf', 'backups']);
        // The version is still there to restore, and only that one.
        expect((await saver().backups()).single.folder, backup.folder);
      });

      test('saves a version as a copy, with its data, out of Recent', () async {
        final backup = await saveOver();

        final path = await saver().saveBackupCopy(
          backup,
          name: 'Book (earlier version).pdf',
        );

        expect(
          path,
          endsWith('/Documents/PageWick/Book (earlier version).pdf'),
        );
        expect(
          utf8.decode(source.documents['Book (earlier version).pdf']!),
          '%PDF v1',
        );
        expect(original.readAsStringSync(), '%PDF v2');
        expect(Directory(backup.folder).existsSync(), isTrue);
        final copy = (await library.findByHash('%PDF v1'))!;
        expect(copy.path, path);
        expect(copy.displayName, 'Book (earlier version).pdf');
        expect(copy.lastOpenedAt, isNull);
        expect(copy.lastPage, 3);
        expect(await annotationsOf('%PDF v1'), [(3, 'kept')]);
      });

      test('deletes a version', () async {
        final backup = await saveOver();
        await saver().deleteBackup(backup);
        expect(await saver().backups(), isEmpty);
        expect(original.readAsStringSync(), '%PDF v2');
        // Already gone: nothing left to do.
        await saver().deleteBackup(backup);
      });
    });

    test('saves a new PDF in Documents after checking its pages', () async {
      final path = await saver().saveNew(
        name: 'Combined.pdf',
        pageCount: 2,
        write: writeV2,
      );

      expect(path, endsWith('/Documents/PageWick/Combined.pdf'));
      expect(utf8.decode(source.documents['Combined.pdf']!), '%PDF v2');
      expect(Directory(p.join(dir.path, 'work')).listSync(), isEmpty);
    });

    test('two copies saved at once both come out right', () async {
      final s = saver();
      final gate = Completer<void>();
      final first = s.saveNew(
        name: 'One.pdf',
        pageCount: 2,
        write: (path) async {
          File(path).writeAsStringSync('%PDF one');
          await gate.future;
        },
      );
      final second = s.saveNew(
        name: 'Two.pdf',
        pageCount: 2,
        write: (path) async => File(path).writeAsStringSync('%PDF two'),
      );
      await second;
      gate.complete();
      await first;
      expect(utf8.decode(source.documents['One.pdf']!), '%PDF one');
      expect(utf8.decode(source.documents['Two.pdf']!), '%PDF two');
    });

    test("a new PDF with the wrong pages isn't saved", () async {
      await expectLater(
        saver().saveNew(name: 'Combined.pdf', pageCount: 5, write: writeV2),
        throwsA(
          isA<SaveFailed>().having(
            (e) => e.failure,
            'failure',
            SaveFailure.verifyFailed,
          ),
        ),
      );
      expect(source.documents, isEmpty);
      expect(Directory(p.join(dir.path, 'work')).listSync(), isEmpty);
    });
  });
}
