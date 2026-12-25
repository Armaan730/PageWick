import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pagewick/core/pdf/pdf_service.dart';
import 'package:path/path.dart' as p;
import 'package:pdfrx/pdfrx.dart';

import '../helpers.dart' show pdfOf;

void main() {
  group('the pages checked for text', () {
    test('a short document: every page', () {
      expect(PdfrxPdfService.textSamplePages(1), [0]);
      expect(PdfrxPdfService.textSamplePages(3), [0, 1, 2]);
      expect(PdfrxPdfService.textSamplePages(0), isEmpty);
    });

    test('a book: the first three, then spread through to the last', () {
      final pages = PdfrxPdfService.textSamplePages(300);
      expect(pages.take(3), [0, 1, 2]);
      expect(pages.last, 299);
      expect(pages, hasLength(9));
      // Past the front matter: a scanned cover and title pages don't decide.
      expect(pages.where((i) => i > 10), hasLength(6));
    });
  });

  test('a PDF with no pages counts as damaged', () async {
    await pdfrxInitialize();
    final dir = Directory.systemTemp.createTempSync('pagewick_empty');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File(p.join(dir.path, 'empty.pdf'))
      ..writeAsBytesSync(
        pdfOf([
          '<< /Type /Catalog /Pages 2 0 R >>',
          '<< /Type /Pages /Kids [] /Count 0 >>',
        ]),
      );
    await expectLater(
      PdfrxPdfService().open(file.path, () async => null),
      throwsA(isA<PdfDamaged>()),
    );
  });

  // Real PDFium, on this PC only: the sample files aren't on a device.
  final locked = File('test_assets/locked-xpdf123.pdf');
  group('writeArranged', () {
    late Directory dir;
    setUp(() async {
      await pdfrxInitialize();
      dir = Directory.systemTemp.createTempSync('pagewick_arrange');
    });
    tearDown(() => dir.deleteSync(recursive: true));

    test(
      'reorders, repeats, leaves out and turns pages, keeping the password',
      () async {
        final out = p.join(dir.path, 'out.pdf');
        await PdfrxPdfService().writeArranged(locked.path, out, const [
          ArrangedPage(5, quarterTurns: 1),
          ArrangedPage(1),
          ArrangedPage(1, quarterTurns: 2),
        ], password: 'xpdf123');

        // Still protected: it won't open without the password.
        await expectLater(
          PdfDocument.openFile(out, passwordProvider: () => null),
          throwsA(isA<PdfPasswordException>()),
        );
        final original = await PdfDocument.openFile(
          locked.path,
          passwordProvider: () => 'xpdf123',
        );
        final saved = await PdfDocument.openFile(
          out,
          passwordProvider: () => 'xpdf123',
        );
        try {
          expect(saved.pages, hasLength(3));
          expect(saved.pages.map((page) => page.rotation), [
            PdfPageRotation.clockwise90,
            PdfPageRotation.none,
            PdfPageRotation.clockwise180,
          ]);
          // Each sample page says which it is; a turned page's text comes
          // out in another order, so look for that line alone.
          Future<String?> chapterOf(PdfDocument document, int index) async =>
              RegExp(r'Chapter page \d+')
                  .firstMatch(
                    (await document.pages[index].loadText())?.fullText ?? '',
                  )
                  ?.group(0);
          expect(await chapterOf(original, 4), 'Chapter page 5');
          expect(await chapterOf(saved, 0), 'Chapter page 5');
          expect(await chapterOf(saved, 1), 'Chapter page 1');
          expect(await chapterOf(saved, 2), 'Chapter page 1');
        } finally {
          await saved.dispose();
          await original.dispose();
        }
      },
      skip: !locked.existsSync(),
    );

    final guide = File('test_assets/field-guide-120.pdf');
    test('the table of contents follows the pages it points to', () async {
      // Page 3 first, page 2 deleted, the rest in order.
      final sources = [3, 1, for (var page = 4; page <= 120; page++) page];
      final out = p.join(dir.path, 'guide.pdf');
      await PdfrxPdfService().writeArranged(guide.path, out, [
        for (final page in sources) ArrangedPage(page),
      ]);

      List<int?> targets(List<PdfOutlineNode> nodes) => [
        for (final node in nodes) ...[
          node.dest?.pageNumber,
          ...targets(node.children),
        ],
      ];
      final original = await PdfDocument.openFile(guide.path);
      final saved = await PdfDocument.openFile(out);
      try {
        expect(saved.pages, hasLength(119));
        final before = targets(await original.loadOutline());
        final after = targets(await saved.loadOutline());
        expect(before, isNotEmpty);
        expect(after, hasLength(before.length));
        for (var i = 0; i < before.length; i++) {
          final old = before[i];
          if (old == null || old == 2) continue; // nowhere, or deleted
          expect(after[i], sources.indexOf(old) + 1, reason: 'entry $i');
        }
      } finally {
        await saved.dispose();
        await original.dispose();
      }
    }, skip: !guide.existsSync());

    test(
      'combines PDFs, the protected one with its password, into one without',
      () async {
        final out = p.join(dir.path, 'combined.pdf');
        await PdfrxPdfService().writeCombined(out, [
          PdfSource(locked.path, password: 'xpdf123'),
          PdfSource(guide.path),
        ]);

        // No password now: it opens as it is.
        final combined = await PdfDocument.openFile(out);
        try {
          expect(combined.isEncrypted, isFalse);
          expect(combined.pages, hasLength(5 + 120));
          Future<String?> chapterOf(int index) async =>
              RegExp(r'Chapter page \d+')
                  .firstMatch(
                    (await combined.pages[index].loadText())?.fullText ?? '',
                  )
                  ?.group(0);
          expect(
            await chapterOf(4),
            'Chapter page 5',
          ); // the locked file's last
          expect(await chapterOf(5), 'Chapter page 1'); // the guide's first
          expect(await chapterOf(124), 'Chapter page 120');
        } finally {
          await combined.dispose();
        }
      },
      skip: !locked.existsSync() || !guide.existsSync(),
    );

    test('a wrong password is refused', () async {
      await expectLater(
        PdfrxPdfService().writeArranged(
          locked.path,
          p.join(dir.path, 'out.pdf'),
          const [ArrangedPage(1)],
          password: 'nope',
        ),
        throwsA(isA<PasswordCancelled>()),
      );
    }, skip: !locked.existsSync());
  });

  group('writeUnlockedCopy (printing)', () {
    late Directory dir;
    setUp(() async {
      await pdfrxInitialize();
      dir = Directory.systemTemp.createTempSync('pagewick_print_copy');
    });
    tearDown(() => dir.deleteSync(recursive: true));

    test('writes the pages turned, without the password, and leaves the '
        "reader's document as it was", () async {
      // The reader's document, turned for viewing as the reader does it.
      final shown = await PdfDocument.openFile(
        locked.path,
        passwordProvider: () => 'xpdf123',
      );
      try {
        final upright = [for (final page in shown.pages) page.rotation];
        shown.pages = [
          for (final page in shown.pages)
            page.rotatedBy(PdfPageRotation.clockwise90),
        ];
        final turnedPages = shown.pages;

        final out = p.join(dir.path, 'print.pdf');
        await PdfrxPdfService().writeUnlockedCopy(
          locked.path,
          out,
          password: 'xpdf123',
          quarterTurns: 1,
        );

        // pdfrx's saveTo would have swapped in its own pages and written the
        // turn into the document (docs/gotchas.md).
        expect(identical(shown.pages, turnedPages), isTrue);
        final printed = await PdfDocument.openFile(
          out,
          passwordProvider: () => null,
        );
        try {
          expect(printed.isEncrypted, isFalse);
          expect(printed.pages, hasLength(upright.length));
          for (var i = 0; i < upright.length; i++) {
            expect(
              printed.pages[i].rotation.index,
              (upright[i].index + 1) % 4,
              reason: 'page ${i + 1}',
            );
          }
        } finally {
          await printed.dispose();
        }
      } finally {
        await shown.dispose();
      }
    }, skip: !locked.existsSync());

    test('a wrong password is refused', () async {
      await expectLater(
        PdfrxPdfService().writeUnlockedCopy(
          locked.path,
          p.join(dir.path, 'print.pdf'),
          password: 'nope',
        ),
        throwsA(isA<PasswordCancelled>()),
      );
    }, skip: !locked.existsSync());
  });

  group('the "copying allowed" flag', () {
    // PDF 32000-1, table 22: bit 3 (value 4) is printing, bit 5 (16) copying.
    const all = 0xFFFFFFFC;
    test('not encrypted: allowed', () {
      expect(PdfrxPdfService.allowsCopying(null), isTrue);
    });
    test('copying turned off, printing on: not allowed', () {
      expect(
        PdfrxPdfService.allowsCopying(const PdfPermissions(all & ~16, 4)),
        isFalse,
      );
    });
    test('printing turned off, copying on: allowed', () {
      expect(
        PdfrxPdfService.allowsCopying(const PdfPermissions(all & ~4, 4)),
        isTrue,
      );
    });

    for (final (file, copying, printing) in [
      ('no-copying.pdf', false, true),
      ('no-printing.pdf', true, false),
    ]) {
      test(
        '$file opens with copying $copying and printing $printing',
        () async {
          await pdfrxInitialize();
          final opened = await PdfrxPdfService().open(
            'test_assets/$file',
            () => null,
          );
          try {
            expect(opened.allowsCopying, copying);
            expect(opened.allowsPrinting, printing);
          } finally {
            await opened.document.dispose();
          }
        },
      );
    }
  });
}
