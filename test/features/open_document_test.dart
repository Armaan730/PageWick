import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagewick/core/pdf/pdf_service.dart';
import 'package:pagewick/core/platform/document_source.dart';
import 'package:pagewick/core/storage/database.dart';
import 'package:pagewick/core/storage/tables.dart';
import 'package:pagewick/core/util/file_hash.dart';
import 'package:pagewick/features/library/library_repository.dart';
import 'package:pagewick/features/opening/open_document.dart';

import '../helpers.dart';

void main() {
  late AppDatabase db;
  late FakeDocumentSource source;
  late FakePdfService pdf;
  late int hashes;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    source = FakeDocumentSource();
    pdf = FakePdfService();
    hashes = 0;
  });
  tearDown(() => db.close());

  OpenDocumentUseCase useCase({bool realHash = false}) => OpenDocumentUseCase(
    source: source,
    pdf: pdf,
    library: LibraryRepository(db),
    hashFile: (path) {
      hashes++;
      return realHash ? sha256OfFile(path) : Future.value('hash-$hashes');
    },
    now: () => DateTime(2026, 12, 1, 9),
  );

  Future<OpenedDocument> open(OpenRequest request, {bool realHash = false}) =>
      useCase(realHash: realHash)(request, askPassword: () => null);

  Future<List<Document>> rows() => db.select(db.documents).get();

  test('opens a file by path and records it', () async {
    final file = tempPdf('Report.pdf');

    final opened = await open(OpenPath(file.path));

    expect(opened.displayName, 'Report.pdf');
    final row = (await rows()).single;
    expect(row.hash, opened.hash);
    expect(row.path, file.resolveSymbolicLinksSync());
    expect(row.sourceKind, SourceKind.path);
    expect(row.pageCount, 3);
    expect(row.sizeBytes, file.lengthSync());
    expect(row.lastOpenedAt, DateTime(2026, 12, 1, 9));
  });

  test('reuses the stored hash while size and modified time match', () async {
    final file = tempPdf();

    await open(OpenPath(file.path));
    await open(OpenPath(file.path));

    expect(hashes, 1);
  });

  test('hashes again after the file changes', () async {
    final file = tempPdf();
    await open(OpenPath(file.path));

    file.writeAsStringSync('%PDF-1.4 edited and longer');
    await open(OpenPath(file.path));

    expect(hashes, 2);
  });

  test('a moved file keeps its reading position', () async {
    final original = tempPdf('book.pdf', 'same bytes');
    final first = await open(OpenPath(original.path), realHash: true);
    await (db.update(db.documents)..where((d) => d.hash.equals(first.hash)))
        .write(const DocumentsCompanion(lastPage: Value(42)));

    final moved = original.copySync('${original.parent.path}/renamed.pdf');
    original.deleteSync();
    await open(OpenPath(moved.path), realHash: true);

    final row = (await rows()).single;
    expect(row.path, moved.resolveSymbolicLinksSync());
    expect(row.lastPage, 42);
  });

  test('a shared file is imported and named after the sender', () async {
    final copy = tempPdf('imported.pdf');
    source.importedPath = copy.path;
    const shared = IncomingFile(
      uri: 'content://gmail/1',
      displayName: 'Invoice from Gmail.pdf',
    );

    final opened = await open(const OpenIncoming(shared));

    expect(opened.displayName, 'Invoice from Gmail.pdf');
    expect((await rows()).single.sourceKind, SourceKind.imported);
  });

  test('a file reached through a link is recorded by its real path', () async {
    final file = tempPdf('real.pdf');
    final alias = Link('${file.parent.path}${Platform.pathSeparator}alias');
    try {
      alias.createSync(file.parent.path); // like /sdcard -> /storage/...
    } on FileSystemException {
      markTestSkipped('This machine cannot create symbolic links.');
      return;
    }

    await open(OpenPath('${alias.path}${Platform.pathSeparator}real.pdf'));
    await open(OpenPath(file.path));

    final all = await rows();
    expect(all, hasLength(1));
    expect(all.single.path, file.resolveSymbolicLinksSync());
  });

  test('reopening starts where the reader left off', () async {
    final file = tempPdf();
    final first = await open(OpenPath(file.path));
    await LibraryRepository(db).saveReadingPosition(
      first.hash,
      page: 2,
      zoomRatio: 1.5,
      mode: ScrollMode.paged,
    );

    final again = await open(OpenPath(file.path));

    expect(again.position.page, 2);
    expect(again.position.zoomRatio, 1.5);
    expect(again.position.mode, ScrollMode.paged);
  });

  test('a saved page beyond the end is clamped to the last page', () async {
    final file = tempPdf();
    final first = await open(OpenPath(file.path));
    await LibraryRepository(db).saveReadingPosition(
      first.hash,
      page: 99,
      zoomRatio: 1,
      mode: ScrollMode.continuous,
    );

    expect((await open(OpenPath(file.path))).position.page, 3);
  });

  test('a recent document reopens with its own name and kind', () async {
    final copy = tempPdf('imported.pdf');
    source.importedPath = copy.path;
    await open(
      const OpenIncoming(
        IncomingFile(uri: 'content://gmail/1', displayName: 'From Gmail.pdf'),
      ),
    );
    final row = (await rows()).single;

    final reopened = await open(OpenRecent(row));

    expect(reopened.displayName, 'From Gmail.pdf');
    expect((await rows()).single.sourceKind, SourceKind.imported);
  });

  group('failures', () {
    Future<void> expectFailure(OpenRequest request, OpenFailure failure) =>
        expectLater(
          open(request),
          throwsA(
            isA<OpenDocumentException>().having(
              (e) => e.failure,
              'failure',
              failure,
            ),
          ),
        );

    test('a file that is not a PDF', () async {
      final dir = Directory.systemTemp.createTempSync('pagewick_test');
      final text = File('${dir.path}/not-really-a.pdf')
        ..writeAsStringSync('Just some text');

      await expectFailure(OpenPath(text.path), OpenFailure.notPdf);
    });

    test('a missing file', () async {
      await expectFailure(
        const OpenPath('/definitely/not/here.pdf'),
        OpenFailure.notFound,
      );
    });

    test('a damaged PDF', () async {
      pdf = FakePdfService(damaged: true);

      await expectFailure(OpenPath(tempPdf().path), OpenFailure.damaged);
      expect(await rows(), isEmpty);
    });

    test('no space to import a shared file', () async {
      source.importError = const DocumentAccessException(
        DocumentAccessFailure.noSpace,
      );

      await expectFailure(
        const OpenIncoming(IncomingFile(uri: 'content://x/1')),
        OpenFailure.noSpace,
      );
    });

    test('cancelling the password dialog records nothing', () async {
      pdf = FakePdfService(password: 'xpdf123');

      await expectLater(
        open(OpenPath(tempPdf().path)),
        throwsA(isA<PasswordCancelled>()),
      );
      expect(await rows(), isEmpty);
    });
  });

  test('remembers the password that worked, for saving', () async {
    pdf = FakePdfService(password: 'xpdf123');
    final answers = ['wrong', 'xpdf123'];

    final opened = await useCase()(
      OpenPath(tempPdf().path),
      askPassword: () async => answers.removeAt(0),
    );

    expect(opened.password, 'xpdf123');
    // Not kept anywhere else.
    expect((await rows()).single.toString(), isNot(contains('xpdf123')));
  });

  test('a file without a password has none', () async {
    final opened = await open(OpenPath(tempPdf().path));
    expect(opened.password, isNull);
  });
}
