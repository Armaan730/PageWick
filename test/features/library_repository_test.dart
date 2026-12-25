import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagewick/core/saving/page_map.dart';
import 'package:pagewick/core/storage/database.dart';
import 'package:pagewick/core/storage/tables.dart';
import 'package:pagewick/features/library/library_repository.dart';

void main() {
  late AppDatabase db;
  late LibraryRepository library;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    library = LibraryRepository(db);
  });
  tearDown(() => db.close());

  Future<void> record(String hash, DateTime openedAt) => library.recordOpened(
    hash: hash,
    path: '/$hash.pdf',
    sourceKind: SourceKind.path,
    displayName: '$hash.pdf',
    sizeBytes: 1,
    mtime: DateTime(2026),
    pageCount: 10,
    hasTextLayer: true,
    isEncrypted: false,
    openedAt: openedAt,
  );

  test('recent documents come newest first', () async {
    await record('old', DateTime(2026, 11, 1));
    await record('new', DateTime(2026, 12, 1));
    await record('mid', DateTime(2026, 11, 15));

    final recent = await library.watchRecent().first;

    expect(recent.map((d) => d.hash), ['new', 'mid', 'old']);
  });

  test('saves and keeps the reading position', () async {
    await record('a', DateTime(2026, 12, 1));

    await library.saveReadingPosition(
      'a',
      page: 7,
      zoomRatio: 2,
      mode: ScrollMode.paged,
    );
    await record('a', DateTime(2026, 12, 2)); // opened again

    final row = (await library.findByHash('a'))!;
    expect(row.lastPage, 7);
    expect(row.lastZoom, 2);
    expect(row.scrollMode, ScrollMode.paged);
  });

  test(
    'the reading flag is set while reading and cleared on leaving',
    () async {
      expect((await library.appState()).wasReading, isFalse);

      await library.setReading('a');
      final reading = await library.appState();
      expect(reading.wasReading, isTrue);
      expect(reading.lastOpenDocHash, 'a');

      await library.clearReading();
      final left = await library.appState();
      expect(left.wasReading, isFalse);
      expect(left.lastOpenDocHash, 'a'); // kept; only the flag changes
    },
  );

  test('a changed file at the same path replaces its old row', () async {
    await record('v1', DateTime(2026, 11, 1)); // path /v1.pdf
    await library.saveReadingPosition(
      'v1',
      page: 7,
      zoomRatio: 1.5,
      mode: ScrollMode.paged,
    );

    // The file at /v1.pdf was edited elsewhere, so its hash is now v2.
    await library.recordOpened(
      hash: 'v2',
      path: '/v1.pdf',
      sourceKind: SourceKind.path,
      displayName: 'v1.pdf',
      sizeBytes: 2,
      mtime: DateTime(2026, 12),
      pageCount: 10,
      hasTextLayer: true,
      isEncrypted: false,
      openedAt: DateTime(2026, 12, 1),
    );

    final rows = await library.watchRecent().first;
    expect(rows.map((d) => d.hash), ['v2']); // no duplicate in Recent
    expect(rows.single.lastPage, 7); // reading position carried over
    expect(rows.single.scrollMode, ScrollMode.paged);
  });

  test(
    'removing from Recent keeps the reading position; Undo restores',
    () async {
      await record('a', DateTime(2026, 12, 1, 9));
      await library.saveReadingPosition(
        'a',
        page: 7,
        zoomRatio: 1,
        mode: ScrollMode.continuous,
      );

      final openedAt = await library.removeFromRecent('a');

      expect(await library.watchRecent().first, isEmpty);
      expect((await library.findByHash('a'))!.lastPage, 7); // still known

      await library.restoreToRecent('a', openedAt!);
      expect((await library.watchRecent().first).single.hash, 'a');
    },
  );

  test('relink points a document at its new location', () async {
    await record('a', DateTime(2026, 12, 1));

    await library.relink(
      'a',
      path: '/new/place/a.pdf',
      sizeBytes: 5,
      mtime: DateTime(2026, 12, 2),
    );

    final row = (await library.findByHash('a'))!;
    expect(row.path, '/new/place/a.pdf');
    expect(row.sizeBytes, 5);
  });

  test('setThumbPath stores where the thumbnail is', () async {
    await record('a', DateTime(2026, 12, 1));

    await library.setThumbPath('a', '/thumbs/a.png');

    expect((await library.findByHash('a'))!.thumbPath, '/thumbs/a.png');
  });

  test('clearRecent empties the list but keeps reading positions', () async {
    await record('a', DateTime(2026, 12, 1));
    await library.saveReadingPosition(
      'a',
      page: 7,
      zoomRatio: 1,
      mode: ScrollMode.continuous,
    );

    await library.clearRecent();

    expect(await library.watchRecent().first, isEmpty);
    expect((await library.findByHash('a'))!.lastPage, 7);
  });

  test('forgetPath removes the rows at that path and returns them', () async {
    await record('a', DateTime(2026, 12, 1));
    await record('b', DateTime(2026, 12, 2));

    expect(await library.forgetPath('/a.pdf'), ['a']);

    expect(await library.findByHash('a'), isNull);
    expect(await library.findByHash('b'), isNotNull);
  });

  group('bookmarks', () {
    test('are listed in page order, each page once', () async {
      await record('a', DateTime(2026, 12, 1));
      final at = DateTime(2026, 12, 5);
      await library.addBookmark('a', 9, at: at);
      await library.addBookmark('a', 2, at: at);
      await library.addBookmark('a', 9, at: at); // twice keeps one
      await library.addBookmark('b', 4, at: at); // another document

      expect(await library.bookmarkedPages('a'), [2, 9]);

      await library.removeBookmark('a', 9);
      expect(await library.bookmarkedPages('a'), [2]);
    });

    test('move to the new row when the file at a path changes', () async {
      await record('v1', DateTime(2026, 11, 1)); // 10 pages, at /v1.pdf
      final at = DateTime(2026, 12, 5);
      for (final page in [3, 8, 10]) {
        await library.addBookmark('v1', page, at: at);
      }

      // Edited elsewhere: a new hash, and two pages fewer.
      await library.recordOpened(
        hash: 'v2',
        path: '/v1.pdf',
        sourceKind: SourceKind.path,
        displayName: 'v1.pdf',
        sizeBytes: 2,
        mtime: DateTime(2026, 12),
        pageCount: 8,
        hasTextLayer: true,
        isEncrypted: false,
        openedAt: DateTime(2026, 12, 1),
      );

      expect(await library.bookmarkedPages('v2'), [3, 8]); // 10 is gone
      expect(await library.bookmarkedPages('v1'), isEmpty);
    });

    test('go with a forgotten imported copy', () async {
      await record('a', DateTime(2026, 12, 1));
      await record('b', DateTime(2026, 12, 1));
      await library.addBookmark('a', 1, at: DateTime(2026, 12, 5));
      await library.addBookmark('b', 1, at: DateTime(2026, 12, 5));

      await library.forgetPath('/a.pdf');

      expect(await library.bookmarkedPages('a'), isEmpty);
      expect(await library.bookmarkedPages('b'), [1]);
    });
  });

  test('starring a copy of a PDF in the library stars that copy', () async {
    await record('same', DateTime(2026, 12, 1));
    await library.saveReadingPosition(
      'same',
      page: 7,
      zoomRatio: 2,
      mode: ScrollMode.paged,
    );

    await library.addFavourite(
      hash: 'same',
      path: '/Copies/copy.pdf',
      displayName: 'copy.pdf',
      sizeBytes: 1,
      mtime: DateTime(2026, 2),
    );

    final row = (await library.watchAll().first).single;
    expect(row.path, '/Copies/copy.pdf');
    expect(row.displayName, 'copy.pdf');
    expect(row.mtime, DateTime(2026, 2));
    expect(row.isFavorite, isTrue);
    // The same PDF, so it keeps its place and its turn in Recent.
    expect(row.lastPage, 7);
    expect(row.lastOpenedAt, DateTime(2026, 12, 1));
  });

  test('any number of favourites leaves room for what was opened', () async {
    for (var i = 0; i < 60; i++) {
      await library.addFavourite(
        hash: 'favourite-$i',
        path: '/favourite-$i.pdf',
        displayName: 'favourite-$i.pdf',
        sizeBytes: 1,
        mtime: DateTime(2026),
      );
      await record('opened-$i', DateTime(2026, 12).add(Duration(minutes: i)));
    }

    final rows = await library.watchRecent().first;

    expect(rows.where((d) => d.isFavorite), hasLength(60));
    final others = rows.where((d) => !d.isFavorite).toList();
    expect(others, hasLength(50));
    expect(others.first.hash, 'opened-59');
    expect(others.last.hash, 'opened-10');
  });

  test('favourites come first and stay when removed from Recent', () async {
    await record('a', DateTime(2026, 12, 1));
    await record('b', DateTime(2026, 12, 3));
    await record('c', DateTime(2026, 12, 2));

    await library.setFavorite('a', true);
    expect((await library.watchRecent().first).map((d) => d.hash), [
      'a',
      'b',
      'c',
    ]);

    await library.removeFromRecent('a');
    await library.clearRecent();
    final rows = await library.watchRecent().first;
    expect(rows.map((d) => d.hash), ['a'], reason: 'still a favourite');

    await library.setFavorite('a', false);
    expect(await library.watchRecent().first, isEmpty);
  });

  group('a different PDF where another one was', () {
    Future<void> openAt(String path, String hash) => library.recordOpened(
      hash: hash,
      path: path,
      sourceKind: SourceKind.path,
      displayName: 'invoice.pdf',
      sizeBytes: 2,
      mtime: DateTime(2026, 12),
      pageCount: 10,
      hasTextLayer: true,
      isEncrypted: false,
      openedAt: DateTime(2026, 12, 2),
    );

    /// The document "old" at /old.pdf, on page 7 with a bookmark.
    Future<void> oldOne() async {
      await record('old', DateTime(2026, 12, 1));
      await library.setFavorite('old', true);
      await library.addBookmark('old', 5, at: DateTime(2026));
      await library.saveReadingPosition(
        'old',
        page: 7,
        zoomRatio: 1,
        mode: ScrollMode.paged,
      );
    }

    Future<void> expectApart(String hash) async {
      final row = (await library.findByHash(hash))!;
      expect(row.lastPage, 1);
      expect(row.isFavorite, isFalse);
      expect(await library.bookmarkedPages(hash), isEmpty);
      // The old one keeps its own, for when its file is put back.
      expect((await library.findByHash('old'))!.lastPage, 7);
      expect(await library.bookmarkedPages('old'), [5]);
    }

    test('that was deleted gets none of its data', () async {
      await oldOne();
      await library.putAway('/old.pdf');
      await openAt('/old.pdf', 'new');
      await expectApart('new');
      expect((await library.watchRecent().first).map((d) => d.hash), ['new']);
    });

    test('put back from the trash, it has everything again', () async {
      await oldOne();
      await library.putAway('/old.pdf');
      final gone = (await library.findByHash('old'))!;
      expect(gone.lastKnownPath, '/old.pdf');
      await openAt('/old.pdf', 'old');
      final row = (await library.findByHash('old'))!;
      expect(row.path, '/old.pdf');
      expect(row.lastPage, 7);
      expect(await library.bookmarkedPages('old'), [5]);
    });

    test('moved there gets none of its data', () async {
      await oldOne(); // its file was deleted in another app
      await record('new', DateTime(2026, 12, 1));
      await library.movePath('/new.pdf', '/old.pdf');
      await openAt('/old.pdf', 'new');
      await expectApart('new');
    });

    test('never opened, and moved there, gets none of its data', () async {
      await oldOne();
      await library.movePath('/new.pdf', '/old.pdf');
      await openAt('/old.pdf', 'new');
      await expectApart('new');
    });

    test('a copy saved there gets none of its data', () async {
      await oldOne();
      await record('book', DateTime(2026, 12, 1));
      await library.carryOver(
        oldHash: 'book',
        newHash: 'copy',
        path: '/old.pdf',
        displayName: 'old.pdf',
        sizeBytes: 2,
        mtime: DateTime(2026, 12),
        pages: PageMap.identity(10),
        keepOld: true,
      );
      await openAt('/old.pdf', 'copy');
      await expectApart('copy');
    });
  });
}
