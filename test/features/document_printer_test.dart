import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:pdfrx/pdfrx.dart';
import 'package:pagewick/core/pdf/pdf_service.dart';
import 'package:pagewick/features/opening/open_document.dart';
import 'package:pagewick/features/reader/document_printer.dart';

import '../helpers.dart';

OpenedDocument _document({bool encrypted = false}) => OpenedDocument(
  hash: 'h',
  path: '/storage/emulated/0/Download/book.pdf',
  displayName: 'book.pdf',
  pdf: OpenedPdf(
    FakePdfDocument(),
    pageCount: 12,
    isEncrypted: encrypted,
    hasTextLayer: true,
  ),
);

void main() {
  late Directory work;
  late FakePdfService pdf;
  late FakeDocumentSource source;
  late DocumentPrinter printer;

  setUp(() {
    work = Directory(
      p.join(
        Directory.systemTemp.createTempSync('pagewick_print').path,
        'print',
      ),
    );
    pdf = FakePdfService();
    source = FakeDocumentSource();
    printer = DocumentPrinter(pdf: pdf, source: source, workDir: work);
  });
  tearDown(() => work.parent.deleteSync(recursive: true));

  test('an ordinary file is printed as it is, under its name', () async {
    await printer.print(_document(), rotated: false);

    expect(source.printed, [
      ('/storage/emulated/0/Download/book.pdf', 'book.pdf', false),
    ]);
    expect(pdf.unlockedCopies, isEmpty);
  });

  for (final (what, encrypted, rotated) in [
    ('a file with a password', true, false),
    ('a rotated view', false, true),
  ]) {
    test('$what is printed from a copy that is deleted afterwards', () async {
      await printer.print(_document(encrypted: encrypted), rotated: rotated);

      final copy = pdf.unlockedCopies.single;
      expect(p.dirname(copy), work.path);
      expect(p.basename(copy), matches(RegExp(r'^print-\d+\.pdf$')));
      expect(source.printed, [(copy, 'book.pdf', true)]);
    });
  }

  test('each print gets its own copy, so a second job never touches the '
      'first', () async {
    await printer.print(_document(encrypted: true), rotated: false);
    await printer.print(_document(encrypted: true), rotated: true);

    final copies = pdf.unlockedCopies;
    expect(copies.toSet(), hasLength(2));
    expect(copies.every((c) => File(c).existsSync()), isTrue);
  });

  test('a copy left by a print the app never saw finish is cleared', () async {
    work.createSync(recursive: true);
    final stale = File(p.join(work.path, 'print-1.pdf'))
      ..writeAsStringSync('%PDF-1.7 old')
      ..setLastModifiedSync(DateTime.now().subtract(const Duration(hours: 2)));
    final recent = File(p.join(work.path, 'print-2.pdf'))
      ..writeAsStringSync('%PDF-1.7 still printing');

    await printer.print(_document(encrypted: true), rotated: false);

    expect(stale.existsSync(), isFalse);
    expect(recent.existsSync(), isTrue, reason: 'may still be printing');
  });

  test('when the copy fails, nothing is printed and nothing is left', () async {
    pdf.copyFails = true;

    await expectLater(
      printer.print(_document(encrypted: true), rotated: false),
      throwsA(isA<PdfException>()),
    );
    expect(source.printed, isEmpty);
    expect(work.listSync(), isEmpty, reason: 'the failed copy is deleted');
  });

  group('the "printing allowed" flag', () {
    // PDF 32000-1, table 22: bit 3 (value 4) is printing, bit 5 (16) copying.
    const all = 0xFFFFFFFC;
    test('not encrypted: allowed', () {
      expect(PdfrxPdfService.allowsPrinting(null), isTrue);
    });
    test('all permissions: allowed', () {
      expect(
        PdfrxPdfService.allowsPrinting(const PdfPermissions(all, 4)),
        isTrue,
      );
    });
    test('printing turned off, copying on: not allowed', () {
      expect(
        PdfrxPdfService.allowsPrinting(const PdfPermissions(all & ~4, 4)),
        isFalse,
      );
    });
    test('copying turned off, printing on: allowed', () {
      expect(
        PdfrxPdfService.allowsPrinting(const PdfPermissions(all & ~16, 4)),
        isTrue,
      );
    });
  });
}
