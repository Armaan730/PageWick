import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagewick/core/pdf/pdf_service.dart';
import 'package:pagewick/core/saving/document_saver.dart';
import 'package:pagewick/core/storage/database.dart';
import 'package:pagewick/core/storage/tables.dart';
import 'package:pagewick/features/annotations/annotated_copy.dart';
import 'package:pagewick/features/annotations/annotation_geometry.dart';
import 'package:pagewick/features/annotations/annotations_repository.dart';
import 'package:pagewick/features/annotations/ink.dart';
import 'package:pagewick/features/library/library_repository.dart';
import 'package:pagewick/features/opening/open_document.dart';
import 'package:path/path.dart' as p;
import 'package:pdfrx/pdfrx.dart';

import '../helpers.dart';

final _at = DateTime.utc(2026, 12, 7, 15);

Annotation _row(
  int id,
  AnnotationKind kind,
  String geometry, {
  int page = 2,
  int color = 0xFF1E6FD9,
  String? note,
}) => Annotation(
  id: id,
  hash: 'old',
  page: page,
  kind: kind,
  color: color,
  geometry: geometry,
  note: note,
  createdAt: _at,
  updatedAt: _at,
);

void main() {
  test('names the copy after the document', () {
    expect(annotatedCopyName('Book.pdf'), 'Book (annotated).pdf');
    expect(annotatedCopyName('notes.PDF'), 'notes (annotated).pdf');
  });

  group('pdfMarksOf', () {
    const line = PdfRect(72, 700, 300, 688);

    test('marked text: the line boxes, drawn as the reader draws them', () {
      final [highlight, underline, strikeout] = pdfMarksOf([
        _row(
          1,
          AnnotationKind.highlight,
          encodeLines([const TextLine(line)]),
          color: 0xFFFFDD55,
          note: 'Why?',
        ),
        _row(2, AnnotationKind.underline, encodeLines([const TextLine(line)])),
        _row(3, AnnotationKind.strikeout, encodeLines([const TextLine(line)])),
      ]);

      expect(highlight.kind, PdfMarkKind.highlight);
      expect(highlight.page, 2);
      expect(highlight.color, 0xFFFFDD55);
      expect(highlight.opacity, exportedHighlightOpacity);
      expect(highlight.textBoxes, [line]);
      expect(highlight.shapes, [line]);
      expect(highlight.text, 'Why?');
      expect(highlight.name, 'pagewick-1');
      expect(highlight.modified, _at);

      expect(underline.kind, PdfMarkKind.underline);
      expect(underline.opacity, 1);
      expect(underline.textBoxes, [line]);
      expect(underline.shapes.single.bottom, line.bottom);
      expect(underline.shapes.single.height, closeTo(0.84, 0.01));

      expect(strikeout.kind, PdfMarkKind.strikeout);
      expect(strikeout.shapes.single.center.y, closeTo(694, 0.01));
    });

    test('text stored sideways: the line is under it, not at its end', () {
      // Reads up the page, so "under" is the right side.
      const line = PdfRect(130, 200, 142, 100);
      final mark = pdfMarksOf([
        _row(
          1,
          AnnotationKind.underline,
          encodeLines([const TextLine(line, 1)]),
        ),
      ]).single;
      expect(mark.textBoxes, [line]);
      final under = mark.shapes.single;
      expect((under.top, under.bottom, under.right), (200, 100, 142));
      expect(under.width, closeTo(0.84, 0.01));
    });

    test('a note at its point, with its words', () {
      final note = pdfMarksOf([
        _row(
          4,
          AnnotationKind.note,
          encodePoint(const PdfPoint(100, 200)),
          note: 'Read again',
        ),
      ]).single;
      expect(note.kind, PdfMarkKind.note);
      expect(note.points, [const PdfPoint(100, 200)]);
      expect(note.text, 'Read again');
    });

    test('a pen stroke with its width', () {
      final points = [const PdfPoint(10, 20), const PdfPoint(30, 40)];
      final ink = pdfMarksOf([
        _row(5, AnnotationKind.ink, encodeInk(2.5, points)),
      ]).single;
      expect(ink.kind, PdfMarkKind.ink);
      expect(ink.points, points);
      expect(ink.width, 2.5);
      expect(ink.opacity, 1);
    });

    test('rows that are damaged are left out', () {
      expect(
        pdfMarksOf([
          _row(6, AnnotationKind.highlight, 'not json'),
          _row(7, AnnotationKind.note, '[1]'),
          _row(8, AnnotationKind.ink, '{}'),
        ]),
        isEmpty,
      );
    });
  });

  group('saveAnnotatedCopy', () {
    late Directory dir;
    late File file;
    late FakePdfService pdf;
    late FakeDocumentSource source;
    late AppDatabase db;
    late LibraryRepository library;
    late AnnotationsRepository annotations;
    late DocumentSaver saver;

    setUp(() async {
      dir = Directory.systemTemp.createTempSync('pagewick_annotated');
      file = File(p.join(dir.path, 'Book.pdf'))..writeAsStringSync('%PDF v1');
      pdf = FakePdfService(pageCount: 3);
      source = FakeDocumentSource();
      db = AppDatabase(NativeDatabase.memory());
      library = LibraryRepository(db);
      annotations = AnnotationsRepository(db);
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
        displayName: 'Book.pdf',
        sizeBytes: 7,
        mtime: DateTime(2026),
        pageCount: 3,
        hasTextLayer: true,
        isEncrypted: false,
        openedAt: DateTime(2026, 12, 7),
      );
      await library.saveReadingPosition(
        'old',
        page: 2,
        zoomRatio: 1,
        mode: ScrollMode.continuous,
      );
      await library.addBookmark('old', 3, at: _at);
      await annotations.addTextMark(
        'old',
        kind: AnnotationKind.highlight,
        color: 0xFFFFDD55,
        pieces: const [
          MarkedText(page: 1, lines: [TextLine(PdfRect(72, 700, 300, 688))]),
        ],
        at: _at,
      );
      await annotations.addNote(
        'old',
        page: 3,
        point: const PdfPoint(50, 60),
        text: 'Later',
        color: 0xFFFFD54F,
        at: _at,
      );
    });
    tearDown(() async {
      await db.close();
      dir.deleteSync(recursive: true);
    });

    OpenedDocument book({String? password}) => OpenedDocument(
      hash: 'old',
      path: file.path,
      displayName: 'Book.pdf',
      password: password,
      pdf: OpenedPdf(
        FakePdfDocument(pageCount: 3),
        pageCount: 3,
        isEncrypted: password != null,
        hasTextLayer: true,
      ),
    );

    Future<List<Annotation>> rowsOf(String hash) =>
        (db.select(db.annotations)..where((a) => a.hash.equals(hash))).get();

    test('writes every annotation into a copy in Documents', () async {
      final path = await saveAnnotatedCopy(
        saver: saver,
        pdf: pdf,
        document: book(password: 'secret'),
        annotations: await rowsOf('old'),
      );

      expect(p.basename(path), 'Book (annotated).pdf');
      expect(source.documents.keys, ['Book (annotated).pdf']);
      final (marks, password) = pdf.annotated.single;
      expect(password, 'secret');
      expect(
        [for (final m in marks) (m.kind, m.page)],
        [(PdfMarkKind.highlight, 1), (PdfMarkKind.note, 3)],
      );
      expect(file.readAsStringSync(), '%PDF v1');
    });

    test('the copy keeps the bookmarks and the page, not a second set of '
        'annotations', () async {
      await saveAnnotatedCopy(
        saver: saver,
        pdf: pdf,
        document: book(),
        annotations: await rowsOf('old'),
      );

      const copyHash = '%PDF-1.7 annotated 2';
      final copy = (await library.findByHash(copyHash))!;
      expect(copy.lastPage, 2);
      expect(copy.lastOpenedAt, isNull);
      final bookmarks = await (db.select(
        db.bookmarks,
      )..where((b) => b.hash.equals(copyHash))).get();
      expect([for (final b in bookmarks) b.page], [3]);
      expect(await rowsOf(copyHash), isEmpty);
      // The document keeps its own.
      expect(await rowsOf('old'), hasLength(2));
    });

    test(
      'a PDF that forbids annotating says so, and nothing is saved',
      () async {
        pdf.annotateError = const AnnotatingNotAllowed();
        await expectLater(
          saveAnnotatedCopy(
            saver: saver,
            pdf: pdf,
            document: book(),
            annotations: await rowsOf('old'),
          ),
          throwsA(isA<AnnotatingNotAllowed>()),
        );
        expect(source.documents, isEmpty);
      },
    );

    test('other failures are the saver\'s', () async {
      pdf.annotateError = const FileSystemException(
        'full',
        '',
        OSError('', 28),
      );
      await expectLater(
        saveAnnotatedCopy(
          saver: saver,
          pdf: pdf,
          document: book(),
          annotations: await rowsOf('old'),
        ),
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
}
