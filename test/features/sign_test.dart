import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pagewick/app/theme/page_colour.dart';
import 'package:pagewick/core/pdf/pdf_service.dart';
import 'package:pagewick/core/saving/document_saver.dart';
import 'package:pagewick/core/storage/database.dart';
import 'package:pagewick/core/storage/tables.dart';
import 'package:pagewick/features/library/library_repository.dart';
import 'package:pagewick/features/opening/open_document.dart';
import 'package:pagewick/features/sign/pick_stamp_sheet.dart';
import 'package:pagewick/features/sign/signature.dart';
import 'package:pagewick/features/sign/signature_store.dart';
import 'package:pagewick/features/sign/signed_copy.dart';
import 'package:pagewick/features/sign/signing.dart';
import 'package:pagewick/features/sign/stamps.dart';
import 'package:path/path.dart' as p;
import 'package:pdfrx/pdfrx.dart';

import '../helpers.dart';

/// 200 wide and 60 tall with its pen's width, 15 of it below the line.
Signature testSignature([
  String id = 'a',
  SignatureKind kind = SignatureKind.signature,
]) => Signature(
  id: id,
  kind: kind,
  color: const Color(0xFF1B4FA8),
  width: 4,
  strokes: const [
    [Offset(-98, -43), Offset(0, 13), Offset(98, -20)],
    [Offset(10, 0)],
  ],
);

const _a4 = Size(595, 842);

OpenedDocument formDocument({
  String path = '/docs/Form.pdf',
  String? password,
}) => OpenedDocument(
  hash: 'form',
  path: path,
  displayName: 'Form.pdf',
  password: password,
  pdf: OpenedPdf(
    FakePdfDocument(),
    pageCount: 3,
    isEncrypted: password != null,
    hasTextLayer: true,
  ),
);

void main() {
  group('a signature', () {
    test('covers its ink, the pen\'s width included', () {
      expect(testSignature().bounds, const Rect.fromLTRB(-100, -45, 100, 15));
    });

    test('is saved and read back', () {
      final both = [
        testSignature(),
        testSignature('b', SignatureKind.initials),
      ];
      final back = decodeSignatures(encodeSignatures(both));
      expect([for (final s in back) s.id], ['a', 'b']);
      expect(back.last.kind, SignatureKind.initials);
      expect(back.first.color, both.first.color);
      expect(back.first.width, 4);
      expect(back.first.strokes, both.first.strokes);
    });

    test('one that can\'t be read is left out, the others kept', () {
      final good = testSignature().toJson();
      final text = jsonEncode([
        good,
        {...good, 'kind': 'stamp'},
        {...good, 'strokes': <Object>[]},
        {
          ...good,
          'strokes': [
            [1, 2, 3],
          ],
        },
        {...good, 'width': 0},
        'x',
      ]);
      expect(decodeSignatures(text), hasLength(1));
      expect(() => decodeSignatures('{}'), throwsFormatException);
    });
  });

  group('SignatureStore', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('pagewick_sign'));
    tearDown(() => dir.deleteSync(recursive: true));

    test('keeps signatures in the app\'s own storage', () async {
      expect(await SignatureStore(dir).load(), isEmpty);
      await SignatureStore(dir).save([testSignature()]);
      await SignatureStore(dir).save([testSignature(), testSignature('b')]);
      // The folder Android's backup rules leave out.
      expect(
        [
          for (final f in dir.listSync(recursive: true))
            if (f is File) p.relative(f.path, from: dir.path),
        ],
        [p.join('signatures', 'signatures.json')],
      );
      final back = await SignatureStore(dir).load();
      expect([for (final s in back) s.id], ['a', 'b']);
    });

    test('Android\'s own backup leaves the folder out', () {
      for (final rules in ['data_extraction_rules', 'backup_rules']) {
        final xml = File('android/app/src/main/res/xml/$rules.xml');
        // Not there when the tests run on a device.
        if (!xml.existsSync()) return;
        expect(
          xml.readAsStringSync(),
          contains('path="signatures/"'),
          reason: rules,
        );
      }
    });
  });

  group('placing', () {
    test('a signature sits on the tapped line, its middle there', () {
      final rect = stampRect(
        SignatureStamp(testSignature()),
        _a4,
        const Offset(300, 400),
      );
      expect(rect.width, closeTo(595 * 0.36, 0.01));
      expect(rect.center.dx, closeTo(300, 0.01));
      // 45 of its 60 are above the line.
      expect(rect.top + rect.height * 0.75, closeTo(400, 0.01));
      expect(rect.size.aspectRatio, closeTo(200 / 60, 0.001));
    });

    test('initials are smaller, and the date is the size of print', () {
      const at = Offset(300, 400);
      final initials = stampRect(
        SignatureStamp(testSignature('b', SignatureKind.initials)),
        _a4,
        at,
      );
      expect(initials.width, closeTo(595 * 0.15, 0.01));
      final date = stampRect(DateStamp('20 December 2026'), _a4, at);
      expect(date.height, lessThanOrEqualTo(595 * 0.028 + 0.01));
    });

    test('near an edge it stays on the page', () {
      final page = Offset.zero & _a4;
      for (final tap in const [
        Offset.zero,
        Offset(594, 0),
        Offset(0, 841),
        Offset(594, 841),
      ]) {
        final rect = stampRect(SignatureStamp(testSignature()), _a4, tap);
        expect(page.contains(rect.topLeft), isTrue, reason: '$tap');
        expect(page.contains(rect.bottomRight), isTrue, reason: '$tap');
      }
    });

    test('resizing keeps its corner, its shape and the page\'s edge', () {
      const rect = Rect.fromLTWH(100, 100, 200, 60);
      final larger = resizedRect(rect, const Offset(50, 15), _a4);
      expect(larger.topLeft, rect.topLeft);
      expect(larger.width, closeTo(250, 0.01));
      expect(larger.height, closeTo(75, 0.01));
      final most = resizedRect(rect, const Offset(5000, 5000), _a4);
      expect(most.right, lessThan(_a4.width));
      expect(most.size.aspectRatio, closeTo(rect.size.aspectRatio, 0.001));
      final least = resizedRect(rect, const Offset(-5000, -5000), _a4);
      expect(least.width, greaterThan(20));
      expect(least.topLeft, rect.topLeft);
    });

    test('goes to the writer in the page\'s own coordinates', () async {
      final stamps = await pdfStampsOf([
        PlacedStamp(
          page: 1,
          stamp: SignatureStamp(testSignature()),
          rect: const Rect.fromLTWH(100, 100, 100, 30), // half size
        ),
        PlacedStamp(
          page: 3,
          stamp: DateStamp('20 December 2026'),
          rect: const Rect.fromLTWH(100, 200, 120, 14),
        ),
      ], (page) => FakePdfPage(page));
      final ink = stamps.first as PdfInkStamp;
      expect((ink.page, ink.width), (1, 2.0));
      // -98, -43 is 2, 2 in from its own corner: 1, 1 at half size.
      final first = ink.strokes.first.first;
      expect(first.x, closeTo(101, 0.01));
      expect(first.y, closeTo(792 - 101, 0.01));
      final date = stamps.last as PdfTextStamp;
      expect((date.page, date.text), (3, '20 December 2026'));
      expect(date.start.x, closeTo(100, 0.01));
      expect(date.end.x, closeTo(220, 0.01));
      expect(date.start.y, date.end.y);
      expect(date.start.y, inInclusiveRange(792 - 214, 792 - 200));
    });

    test('the ink follows the page colour on screen only', () async {
      final stamp = SignatureStamp(testSignature());
      expect(
        PageColour.night.apply(stamp.signature.color),
        isNot(stamp.signature.color),
      );
      final written = await pdfStampsOf([
        PlacedStamp(
          page: 1,
          stamp: stamp,
          rect: const Rect.fromLTWH(0, 0, 100, 30),
        ),
      ], (page) => FakePdfPage(page));
      expect(written.single.color, 0xFF1B4FA8);
    });

    test('the date is written out', () async {
      await initializeDateFormatting('en');
      expect(signingDate(DateTime(2026, 12, 3), 'en'), '3 December 2026');
    });
  });

  group('SigningController', () {
    late ProviderContainer container;
    late SigningController signing;
    final document = formDocument();
    SigningState state() => container.read(signingProvider(document));

    setUp(() {
      container = ProviderContainer();
      container.listen(signingProvider(document), (_, _) {});
      signing = container.read(signingProvider(document).notifier);
    });
    tearDown(() => container.dispose());

    test('hold, place, move, remove', () {
      expect(state().active, isFalse);
      signing.hold(SignatureStamp(testSignature()));
      expect(state().active, isTrue);
      signing.place(2, _a4, const Offset(300, 400));
      expect(state().holding, isNull);
      expect(state().selected, 0);
      expect(state().placed.single.page, 2);

      signing.hold(DateStamp('today'));
      expect(state().selected, isNull);
      signing.place(1, _a4, const Offset(300, 400));
      expect(state().selected, 1);

      const to = Rect.fromLTWH(1, 2, 30, 4);
      signing.moveTo(0, to);
      expect(state().placed.first.rect, to);

      signing.remove(0);
      expect(state().placed.single.stamp, isA<DateStamp>());
      expect(state().selected, isNull);
      signing.remove(0);
      expect(state().active, isFalse);
    });

    test('nothing held, nothing placed', () {
      signing.place(1, _a4, Offset.zero);
      expect(state().placed, isEmpty);
    });

    test('typed text stays on the page as it grows', () {
      signing.startTyping();
      // The fake page 1 is Letter.
      const page = Size(612, 792);
      signing.put(1, page, const Offset(560, 780), TextStamp(''));
      signing.setText('Riverside library');
      Rect shown() => state().placed.single.rect;
      expect(shown().right, lessThanOrEqualTo(page.width + 0.01));
      expect(shown().bottom, lessThanOrEqualTo(page.height + 0.01));
      for (var i = 0; i < 6; i++) {
        signing.resizeText(2);
      }
      expect(shown().left, greaterThanOrEqualTo(-0.01));
      expect(shown().right, lessThanOrEqualTo(page.width + 0.01));
      expect(shown().bottom, lessThanOrEqualTo(page.height + 0.01));
    });

    test('stopping drops what was placed, not what was drawn', () {
      signing.remember(testSignature());
      signing.hold(SignatureStamp(testSignature()));
      signing.place(1, _a4, const Offset(300, 400));
      signing.stop();
      expect(state().placed, isEmpty);
      expect(state().unsaved, hasLength(1));
      signing.forget(testSignature());
      expect(state().unsaved, isEmpty);
    });
  });

  group('saveSignedCopy', () {
    late Directory dir;
    late File file;
    late FakePdfService pdf;
    late FakeDocumentSource source;
    late AppDatabase db;
    late LibraryRepository library;
    late DocumentSaver saver;
    const stamps = [
      PdfTextStamp(
        page: 1,
        color: 0xFF202124,
        text: 'today',
        start: PdfPoint(0, 0),
        end: PdfPoint(50, 0),
        size: 12,
      ),
    ];

    setUp(() async {
      dir = Directory.systemTemp.createTempSync('pagewick_signed');
      file = File(p.join(dir.path, 'Form.pdf'))..writeAsStringSync('%PDF v1');
      pdf = FakePdfService(pageCount: 3);
      source = FakeDocumentSource();
      db = AppDatabase(NativeDatabase.memory());
      library = LibraryRepository(db);
      saver = DocumentSaver(
        pdf: pdf,
        library: library,
        source: source,
        hashFile: (path) async => File(path).readAsStringSync(),
        backupsDir: Directory(p.join(dir.path, 'backups')),
        workDir: Directory(p.join(dir.path, 'work')),
      );
      await library.recordOpened(
        hash: 'form',
        path: file.path,
        sourceKind: SourceKind.path,
        displayName: 'Form.pdf',
        sizeBytes: 7,
        mtime: DateTime(2026),
        pageCount: 3,
        hasTextLayer: true,
        isEncrypted: false,
        openedAt: DateTime(2026, 12, 8),
      );
      await library.addBookmark('form', 3, at: DateTime.utc(2026, 12, 8));
    });
    tearDown(() async {
      await db.close();
      dir.deleteSync(recursive: true);
    });

    Future<String> save({String? password}) => saveSignedCopy(
      saver: saver,
      pdf: pdf,
      document: formDocument(path: file.path, password: password),
      stamps: stamps,
    );

    test('names the copy after the document', () {
      expect(signedCopyName('Form.PDF'), 'Form (signed).pdf');
    });

    test('writes a copy; the original stays', () async {
      final path = await save();
      expect(p.basename(path), 'Form (signed).pdf');
      expect(source.documents.keys, ['Form (signed).pdf']);
      expect(pdf.stamped.single, (stamps, null));
      expect(file.readAsStringSync(), '%PDF v1');
      // The bookmarks go along.
      final copied = await (db.select(
        db.bookmarks,
      )..where((b) => b.hash.equals('%PDF-1.7 signed 1'))).get();
      expect([for (final b in copied) b.page], [3]);
    });

    test('a locked PDF is written with its password', () async {
      await save(password: 'secret');
      expect(pdf.stamped.single.$2, 'secret');
    });

    test('a PDF that forbids changes says so, and nothing is saved', () async {
      pdf.stampError = const ChangingNotAllowed();
      await expectLater(save(), throwsA(isA<ChangingNotAllowed>()));
      expect(source.documents, isEmpty);
    });

    test('a full phone says so', () async {
      pdf.stampError = const FileSystemException('full', '', OSError('', 28));
      await expectLater(
        save(),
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
