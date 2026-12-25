import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagewick/core/saving/document_saver.dart';
import 'package:pagewick/core/storage/database.dart';
import 'package:pagewick/core/storage/tables.dart';
import 'package:pagewick/features/library/library_repository.dart';
import 'package:pagewick/features/library/pdf_mover.dart';
import 'package:path/path.dart' as p;

import '../helpers.dart';

/// A file on another file system that can't be deleted.
class _StuckFile extends Fake implements File {
  _StuckFile(this._real);
  final File _real;

  @override
  String get path => _real.path;
  @override
  Future<bool> exists() => _real.exists();
  @override
  Future<int> length() => _real.length();
  @override
  Future<DateTime> lastModified() => _real.lastModified();
  @override
  Future<File> copy(String newPath) => _real.copy(newPath);
  @override
  Future<File> rename(String newPath) =>
      throw FileSystemException('Cross-device link', path);
  @override
  Future<FileSystemEntity> delete({bool recursive = false}) =>
      throw FileSystemException('Read-only file system', path);
}

/// A library whose database is busy the first [failures] times.
class _BusyLibrary extends LibraryRepository {
  _BusyLibrary(super.db, this.failures);
  int failures;

  @override
  Future<void> movePath(String from, String to) async {
    if (failures-- > 0) throw StateError('database is locked');
    return super.movePath(from, to);
  }
}

void main() {
  late Directory dir;
  late Directory download;
  late Directory documents;
  late AppDatabase db;
  late LibraryRepository library;
  late FakeDocumentSource source;
  late PdfMover mover;

  PdfMover moverWith(LibraryRepository library) => PdfMover(
    source: source,
    library: library,
    saver: DocumentSaver(
      pdf: FakePdfService(),
      library: library,
      source: source,
      hashFile: (path) async => 'hash',
      backupsDir: Directory(p.join(dir.path, 'backups')),
      workDir: Directory(p.join(dir.path, 'work')),
    ),
  );

  setUp(() {
    dir = Directory.systemTemp.createTempSync('pagewick_move');
    download = Directory(p.join(dir.path, 'Download'))..createSync();
    documents = Directory(p.join(dir.path, 'Documents'))..createSync();
    db = AppDatabase(NativeDatabase.memory());
    library = LibraryRepository(db);
    source = FakeDocumentSource();
    mover = moverWith(library);
  });
  tearDown(() async {
    await db.close();
    dir.deleteSync(recursive: true);
  });

  File pdf(Directory folder, String name, [String text = 'pdf']) =>
      File(p.join(folder.path, name))..writeAsStringSync(text);

  Future<void> record(File file) => library.recordOpened(
    hash: 'h',
    path: file.path,
    sourceKind: SourceKind.path,
    displayName: p.basename(file.path),
    sizeBytes: 3,
    mtime: DateTime(2026),
    pageCount: 2,
    hasTextLayer: true,
    isEncrypted: false,
    openedAt: DateTime(2026, 12, 1),
  );

  /// The note of an earlier version of [file].
  File earlierVersion(File file) {
    final version = Directory(p.join(dir.path, 'backups', 'v1'))
      ..createSync(recursive: true);
    return File(p.join(version.path, 'backup.json'))
      ..writeAsStringSync(jsonEncode({'originalPath': file.path, 'name': 'a'}));
  }

  test('moves PDFs into a folder, keeping their dates', () async {
    final a = pdf(download, 'a.pdf');
    final b = pdf(download, 'b.pdf');
    final date = DateTime(2026, 3, 4, 5, 6);
    a.setLastModifiedSync(date);

    final moves = await mover.moveTo([a.path, b.path], documents.path);

    expect(moves, [
      (from: a.path, to: p.join(documents.path, 'a.pdf')),
      (from: b.path, to: p.join(documents.path, 'b.pdf')),
    ]);
    expect(a.existsSync(), isFalse);
    expect(b.existsSync(), isFalse);
    final moved = File(p.join(documents.path, 'a.pdf'));
    expect(moved.readAsStringSync(), 'pdf');
    expect(moved.lastModifiedSync(), date);
    // Android's index is told about both ends of each move.
    expect(
      source.scannedFiles,
      containsAll([a.path, b.path, ...moves.map((m) => m.to)]),
    );
  });

  test('a name taken in the folder gets " (1)"; the other stays', () async {
    final a = pdf(download, 'a.pdf', 'new');
    pdf(documents, 'a.pdf', 'old');
    pdf(documents, 'a (1).pdf', 'older');

    final moves = await mover.moveTo([a.path], documents.path);

    expect(moves.single.to, p.join(documents.path, 'a (2).pdf'));
    expect(File(p.join(documents.path, 'a.pdf')).readAsStringSync(), 'old');
    expect(File(moves.single.to).readAsStringSync(), 'new');
  });

  test("a PDF that can't leave its card isn't left in two places", () async {
    final a = pdf(download, 'a.pdf');
    final stuck = _StuckFile(a);
    await IOOverrides.runZoned(
      () async {
        List<Object?> moves = [];
        try {
          moves = await mover.moveTo([a.path], documents.path);
        } on Object {
          // Told or thrown: what counts is what's left.
        }
        expect(moves, isEmpty);
      },
      createFile: (path) =>
          path == a.path ? stuck : Zone.root.run(() => File(path)),
    );
    expect(a.existsSync(), isTrue);
    expect(documents.listSync(), isEmpty);
  });

  test('PDFs already in the folder, or gone, are left out', () async {
    final here = pdf(documents, 'here.pdf');
    final a = pdf(download, 'a.pdf');
    final gone = p.join(download.path, 'gone.pdf');

    final moves = await mover.moveTo([here.path, gone, a.path], documents.path);

    expect(moves, [(from: a.path, to: p.join(documents.path, 'a.pdf'))]);
    expect(here.existsSync(), isTrue);
  });

  test('the library and earlier versions follow the file', () async {
    final a = pdf(download, 'a.pdf');
    await record(a);
    await library.setFavorite('h', true);
    final info = earlierVersion(a);

    final moves = await mover.moveTo([a.path], documents.path);
    final to = moves.single.to;

    final row = await library.findByHash('h');
    expect(row!.path, to);
    expect(row.isFavorite, isTrue);
    expect(row.lastOpenedAt, DateTime(2026, 12, 1));
    expect(jsonDecode(info.readAsStringSync())['originalPath'], to);

    // Undo puts it all back.
    final back = await mover.undo(moves);
    expect(back, [(from: to, to: a.path)]);
    expect(a.existsSync(), isTrue);
    expect(File(to).existsSync(), isFalse);
    expect((await library.findByHash('h'))!.path, a.path);
    expect(jsonDecode(info.readAsStringSync())['originalPath'], a.path);
  });

  test('each PDF is followed before the next one moves', () async {
    final a = pdf(download, 'a.pdf');
    final b = pdf(download, 'b.pdf');
    await record(a);

    // What the library says as the second PDF's turn comes: Android can
    // close the app any time after that.
    late Future<Document?> row;
    await mover.moveTo(
      [a.path, b.path],
      documents.path,
      onStart: (number) {
        if (number == 2) row = library.findByHash('h');
      },
    );

    expect((await row)!.path, p.join(documents.path, 'a.pdf'));
  });

  test('a library that is busy for a moment is asked again', () async {
    final a = pdf(download, 'a.pdf');
    await record(a);

    final moves = await moverWith(_BusyLibrary(db, 1))
        .moveTo([a.path], documents.path);

    expect((await library.findByHash('h'))!.path, moves.single.to);
  });

  test("a library that can't follow doesn't keep the rest", () async {
    final a = pdf(download, 'a.pdf');
    final b = pdf(download, 'b.pdf');
    await record(a);
    final info = earlierVersion(a);

    final moves = await moverWith(_BusyLibrary(db, 2))
        .moveTo([a.path, b.path], documents.path);

    // Both are where they were asked to go, and nowhere else.
    expect(moves, hasLength(2));
    expect(download.listSync(), isEmpty);
    expect(jsonDecode(info.readAsStringSync())['originalPath'], moves.first.to);
  });
}
