import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pagewick/core/pdf/pdf_service.dart';
import 'package:pagewick/core/saving/document_saver.dart';
import 'package:pagewick/core/storage/database.dart';
import 'package:pagewick/core/storage/tables.dart';
import 'package:pagewick/features/library/library_repository.dart';
import 'package:pagewick/features/ocr/ocr_job.dart';
import 'package:pagewick/features/ocr/ocr_repository.dart';
import 'package:pagewick/features/ocr/recognised_page.dart';
import 'package:pagewick/features/ocr/searchable_copy.dart';
import 'package:pagewick/features/opening/open_document.dart';
import 'package:path/path.dart' as p;
import 'package:pdfrx/pdfrx.dart';

import '../helpers.dart';

final _at = DateTime.utc(2026, 12, 8, 10);

RecognisedPage _page(int page, List<List<String>> lines) => RecognisedPage(
  page: page,
  lines: [
    for (final (i, words) in lines.indexed)
      OcrLine(
        block: 0,
        text: words.join(' '),
        box: PdfRect(72, 700.0 - i * 20, 300, 688.0 - i * 20),
        words: [
          for (final (j, word) in words.indexed)
            OcrWord(
              word,
              PdfRect(
                72.0 + j * 60,
                700.0 - i * 20,
                120.0 + j * 60,
                688.0 - i * 20,
              ),
            ),
        ],
      ),
  ],
);

void main() {
  test('names the copy after the document', () {
    expect(searchableCopyName('Scan.pdf'), 'Scan (searchable).pdf');
    expect(searchableCopyName('notes.PDF'), 'notes (searchable).pdf');
  });

  test('the text layer: every word in reading order, blank pages left out', () {
    final layer = textLayerOf([
      _page(1, [
        ['Survey', 'notes'],
        ['Line', 'two'],
      ]),
      _page(2, const []),
      _page(3, [
        ['', 'Last'],
      ]),
    ]);
    expect([for (final l in layer) l.page], [1, 3]);
    expect(
      [for (final w in layer.first.words) w.text],
      ['Survey', 'notes', 'Line', 'two'],
    );
    expect(layer.first.words.first.box, const PdfRect(72, 700, 120, 688));
    expect([for (final w in layer.last.words) w.text], ['Last']);
  });

  group('saveSearchableCopy', () {
    late Directory dir;
    late File file;
    late FakePdfService pdf;
    late FakeDocumentSource source;
    late AppDatabase db;
    late LibraryRepository library;
    late OcrRepository ocr;
    late DocumentSaver saver;

    setUp(() async {
      dir = Directory.systemTemp.createTempSync('pagewick_searchable');
      file = File(p.join(dir.path, 'Scan.pdf'))..writeAsStringSync('%PDF v1');
      pdf = FakePdfService(pageCount: 3);
      source = FakeDocumentSource();
      db = AppDatabase(NativeDatabase.memory());
      library = LibraryRepository(db);
      ocr = OcrRepository(db);
      saver = DocumentSaver(
        pdf: pdf,
        library: library,
        source: source,
        hashFile: (path) async => File(path).readAsStringSync(),
        backupsDir: Directory(p.join(dir.path, 'backups')),
        workDir: Directory(p.join(dir.path, 'work')),
      );
      await library.recordOpened(
        hash: 'old',
        path: file.path,
        sourceKind: SourceKind.path,
        displayName: 'Scan.pdf',
        sizeBytes: 7,
        mtime: DateTime(2026),
        pageCount: 3,
        hasTextLayer: false,
        isEncrypted: false,
        openedAt: DateTime(2026, 12, 8),
      );
      await library.saveReadingPosition(
        'old',
        page: 2,
        zoomRatio: 1,
        mode: ScrollMode.continuous,
      );
      await library.addBookmark('old', 3, at: _at);
      // Saved out of order, and page 2 is blank.
      for (final page in [
        _page(3, [
          ['Three'],
        ]),
        _page(1, [
          ['One', 'more'],
        ]),
        _page(2, const []),
      ]) {
        await ocr.save('old', page, engine: 'fake', at: _at);
      }
    });
    tearDown(() async {
      await db.close();
      dir.deleteSync(recursive: true);
    });

    OpenedDocument scan({String? password}) => OpenedDocument(
      hash: 'old',
      path: file.path,
      displayName: 'Scan.pdf',
      password: password,
      pdf: OpenedPdf(
        FakePdfDocument(pageCount: 3),
        pageCount: 3,
        isEncrypted: password != null,
        hasTextLayer: false,
      ),
    );

    test('writes the recognised words into a copy in Documents', () async {
      final path = await saveSearchableCopy(
        saver: saver,
        pdf: pdf,
        ocr: ocr,
        document: scan(password: 'secret'),
      );

      expect(p.basename(path), 'Scan (searchable).pdf');
      expect(source.documents.keys, ['Scan (searchable).pdf']);
      final (pages, password) = pdf.textLayers.single;
      expect(password, 'secret');
      expect(
        [
          for (final page in pages)
            (page.page, [for (final w in page.words) w.text].join(' ')),
        ],
        [(1, 'One more'), (3, 'Three')],
      );
      expect(file.readAsStringSync(), '%PDF v1');
    });

    test('the copy keeps the bookmarks and the page; its text is its own, '
        'so no recognised text goes with it', () async {
      await saveSearchableCopy(
        saver: saver,
        pdf: pdf,
        ocr: ocr,
        document: scan(),
      );

      const copyHash = '%PDF-1.7 searchable 2';
      final copy = (await library.findByHash(copyHash))!;
      expect(copy.lastPage, 2);
      final bookmarks = await (db.select(
        db.bookmarks,
      )..where((b) => b.hash.equals(copyHash))).get();
      expect([for (final b in bookmarks) b.page], [3]);
      expect(await ocr.recognisedPages(copyHash), isEmpty);
      // The scan keeps its own.
      expect(await ocr.recognisedPages('old'), {1, 2, 3});
    });

    test('a PDF that forbids changes says so, and nothing is saved', () async {
      pdf.textLayerError = const ChangingNotAllowed();
      await expectLater(
        saveSearchableCopy(saver: saver, pdf: pdf, ocr: ocr, document: scan()),
        throwsA(isA<ChangingNotAllowed>()),
      );
      expect(source.documents, isEmpty);
    });

    test('other failures are the saver\'s', () async {
      pdf.textLayerError = const FileSystemException(
        'full',
        '',
        OSError('', 28),
      );
      await expectLater(
        saveSearchableCopy(saver: saver, pdf: pdf, ocr: ocr, document: scan()),
        throwsA(
          isA<SaveFailed>().having(
            (e) => e.failure,
            'failure',
            SaveFailure.noSpace,
          ),
        ),
      );
    });
  });

  group('the reader offers a searchable copy', () {
    OpenedDocument scan({bool hasTextLayer = false}) => OpenedDocument(
      hash: 'scan',
      path: '/docs/scan.pdf',
      displayName: 'scan.pdf',
      pdf: OpenedPdf(
        FakePdfDocument(),
        pageCount: 3,
        isEncrypted: false,
        hasTextLayer: hasTextLayer,
      ),
    );

    Future<bool> offered(
      WidgetTester tester,
      OpenedDocument document, {
      required int recognised,
      bool running = false,
    }) async {
      late bool offer;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            recognisedTextCountProvider('scan')
                .overrideWith((ref) => Stream.value(recognised)),
            if (running)
              ocrJobProvider(document)
                  .overrideWith(() => _RunningJob(document)),
          ],
          child: Consumer(
            builder: (context, ref, _) {
              offer = canSaveSearchableCopy(ref, document);
              return const SizedBox();
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      return offer;
    }

    testWidgets('not before text is found on a page', (tester) async {
      expect(await offered(tester, scan(), recognised: 0), isFalse);
    });

    testWidgets('once text is found on a page', (tester) async {
      expect(await offered(tester, scan(), recognised: 1), isTrue);
    });

    testWidgets('not while recognising', (tester) async {
      expect(
        await offered(tester, scan(), recognised: 1, running: true),
        isFalse,
      );
    });

    testWidgets('for a PDF with some typed pages too', (tester) async {
      expect(
        await offered(tester, scan(hasTextLayer: true), recognised: 1),
        isTrue,
      );
    });
  });
}

/// Recognising, as far as the reader can tell.
class _RunningJob extends OcrJob {
  _RunningJob(super.document);

  @override
  OcrProgress build() => const OcrRunning(0, 3);
}
