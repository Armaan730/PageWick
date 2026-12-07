import 'dart:ffi' hide Size;
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show Size;

import 'package:ffi/ffi.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagewick/core/pdf/annotation_writer.dart';
import 'package:pagewick/core/pdf/page_arranger.dart';
import 'package:pagewick/core/pdf/pdf_service.dart';
import 'package:path/path.dart' as p;
import 'package:pdfium_dart/pdfium_dart.dart' as pdfium_bindings;
import 'package:pdfrx/pdfrx.dart';

/// What PDFium reads back from one annotation.
typedef Found = ({int subtype, String contents, bool hasAppearance, int quads});

/// Every annotation but the links on page [page] of the PDF at [path], read
/// with PDFium itself (pdfrx doesn't list annotations). On pdfrx's worker.
Future<List<Found>> annotationsOn(
  String path,
  int page, {
  String? password,
}) async => [
  for (final found in await PdfrxEntryFunctions.instance.compute(_read, (
    modulePath: Pdfrx.pdfiumModulePath,
    path: path,
    page: page,
    password: password,
  )))
    if (found.subtype != pdfium_bindings.FPDF_ANNOT_LINK) found,
];

List<Found> _read(
  ({String? modulePath, String path, int page, String? password}) job,
) {
  final pdfium = pdfium_bindings.getPdfium(modulePath: job.modulePath);
  return using((arena) {
    final document = pdfium.FPDF_LoadDocument(
      job.path.toNativeUtf8(allocator: arena).cast(),
      job.password == null
          ? nullptr
          : job.password!.toNativeUtf8(allocator: arena).cast(),
    );
    if (document == nullptr) throw StateError('cannot open');
    final page = pdfium.FPDF_LoadPage(document, job.page - 1);
    try {
      return [
        for (var i = 0; i < pdfium.FPDFPage_GetAnnotCount(page); i++)
          () {
            final annot = pdfium.FPDFPage_GetAnnot(page, i);
            try {
              final key = 'Contents'
                  .toNativeUtf8(allocator: arena)
                  .cast<Char>();
              final bytes = pdfium.FPDFAnnot_GetStringValue(
                annot,
                key,
                nullptr,
                0,
              );
              final buffer = arena<UnsignedShort>(bytes ~/ 2 + 1);
              pdfium.FPDFAnnot_GetStringValue(annot, key, buffer.cast(), bytes);
              final units = [
                for (var j = 0; j < bytes ~/ 2 - 1; j++) buffer[j],
              ];
              return (
                subtype: pdfium.FPDFAnnot_GetSubtype(annot),
                contents: String.fromCharCodes(units),
                hasAppearance:
                    pdfium.FPDFAnnot_GetAP(
                      annot,
                      pdfium_bindings.FPDF_ANNOT_APPEARANCEMODE_NORMAL,
                      nullptr,
                      0,
                    ) >
                    2,
                quads: pdfium.FPDFAnnot_CountAttachmentPoints(annot),
              );
            } finally {
              pdfium.FPDFPage_CloseAnnot(annot);
            }
          }(),
      ];
    } finally {
      pdfium.FPDF_ClosePage(page);
      pdfium.FPDF_CloseDocument(document);
    }
  });
}

/// The boxes of [words] on [page], a box per line, as pdfrx gives them.
Future<List<PdfRect>> boxesOf(PdfPage page, String words) async {
  final text = (await page.loadText())!;
  final start = text.fullText.indexOf(words);
  expect(start, isNonNegative, reason: '"$words" is on the page');
  return [
    text.charRects
        .sublist(start, start + words.length)
        .where((r) => r.width > 0)
        .reduce((a, b) => a.merge(b)),
  ];
}

/// How much of [box] on [page] is drawn in a yellow, at 2 px a point, the
/// page turned as it shows.
Future<double> yellowIn(PdfPage page, PdfRect box) async {
  const scale = 2.0;
  final image = (await page.render(
    fullWidth: page.width * scale,
    fullHeight: page.height * scale,
    width: (page.width * scale).round(),
    height: (page.height * scale).round(),
    backgroundColor: 0xFFFFFFFF,
    annotationRenderingMode: PdfAnnotationRenderingMode.annotation,
  ))!;
  try {
    final Uint8List bgra = image.pixels;
    var yellow = 0, all = 0;
    final area = box.toRect(
      page: page,
      scaledPageSize: Size(page.width * scale, page.height * scale),
    );
    for (var y = area.top.round(); y < area.bottom; y++) {
      for (var x = area.left.round(); x < area.right; x++) {
        final i = (y * image.width + x) * 4;
        final (b, g, r) = (bgra[i], bgra[i + 1], bgra[i + 2]);
        all++;
        if (r > 180 && g > 160 && b < r - 60) yellow++;
      }
    }
    return yellow / all;
  } finally {
    image.dispose();
  }
}

void main() {
  final guide = File('test_assets/field-guide-120.pdf');
  final locked = File('test_assets/locked-xpdf123.pdf');
  final cropped = File('test_assets/cropped-box.pdf');
  final noAnnotating = File('test_assets/no-annotating.pdf');
  late Directory dir;

  setUp(() async {
    await pdfrxInitialize();
    dir = Directory.systemTemp.createTempSync('pagewick_annotate');
  });
  tearDown(() => dir.deleteSync(recursive: true));

  const yellow = 0xFFFFDD55;

  test('writes each kind as an annotation with its own appearance', () async {
    final source = await PdfDocument.openFile(guide.path);
    final page = source.pages[1];
    final highlight = await boxesOf(page, 'Line 3 of sample text');
    final underline = await boxesOf(page, 'Line 5 of sample text');
    final strikeout = await boxesOf(page, 'Line 7 of sample text');
    await source.dispose();
    final out = p.join(dir.path, 'annotated.pdf');

    await writeAnnotatedPdf(
      sourcePath: guide.path,
      outPath: out,
      marks: [
        PdfMark(
          page: 2,
          kind: PdfMarkKind.highlight,
          color: yellow,
          opacity: 0.4,
          textBoxes: highlight,
          shapes: highlight,
          text: 'A comment on the highlight',
          name: 'pagewick-1',
          modified: DateTime.utc(2026, 12, 7, 14, 30),
        ),
        PdfMark(
          page: 2,
          kind: PdfMarkKind.underline,
          color: 0xFF1E6FD9,
          textBoxes: underline,
          shapes: [
            PdfRect(
              underline.single.left,
              underline.single.bottom + 1,
              underline.single.right,
              underline.single.bottom,
            ),
          ],
        ),
        PdfMark(
          page: 2,
          kind: PdfMarkKind.strikeout,
          color: 0xFFD93A2B,
          textBoxes: strikeout,
          shapes: [
            PdfRect(
              strikeout.single.left,
              strikeout.single.bottom + 5,
              strikeout.single.right,
              strikeout.single.bottom + 4,
            ),
          ],
        ),
        const PdfMark(
          page: 2,
          kind: PdfMarkKind.note,
          color: yellow,
          points: [PdfPoint(450, 700)],
          text: 'A note: ünïcödé and € too',
        ),
        const PdfMark(
          page: 2,
          kind: PdfMarkKind.ink,
          color: 0xFF8CC8FF,
          width: 3,
          points: [PdfPoint(100, 120), PdfPoint(200, 160), PdfPoint(300, 120)],
        ),
      ],
    );

    final found = await annotationsOn(out, 2);
    expect(
      [for (final a in found) a.subtype],
      [
        pdfium_bindings.FPDF_ANNOT_HIGHLIGHT,
        pdfium_bindings.FPDF_ANNOT_UNDERLINE,
        pdfium_bindings.FPDF_ANNOT_STRIKEOUT,
        pdfium_bindings.FPDF_ANNOT_TEXT,
        pdfium_bindings.FPDF_ANNOT_INK,
      ],
    );
    expect(found.every((a) => a.hasAppearance), isTrue);
    expect([for (final a in found) a.quads], [1, 1, 1, 0, 0]);
    expect(found[0].contents, 'A comment on the highlight');
    expect(found[3].contents, 'A note: ünïcödé and € too');
    expect(await annotationsOn(out, 1), isEmpty);

    final saved = await PdfDocument.openFile(out);
    try {
      expect(saved.pages, hasLength(120));
      expect(
        await yellowIn(saved.pages[1], highlight.single),
        greaterThan(0.5),
      );
      expect(await yellowIn(saved.pages[1], underline.single), lessThan(0.05));
    } finally {
      await saved.dispose();
    }

    // For a look in other viewers: PAGEWICK_SPIKE_OUT=<folder>.
    final spike = Platform.environment['PAGEWICK_SPIKE_OUT'];
    if (spike != null) File(out).copySync(p.join(spike, 'annotated.pdf'));
  }, skip: !guide.existsSync());

  test('on a cropped page, the marks land on their text', () async {
    final source = await PdfDocument.openFile(cropped.path);
    final box = await boxesOf(source.pages[0], 'Line 3 of sample text');
    await source.dispose();
    final out = p.join(dir.path, 'cropped.pdf');

    await writeAnnotatedPdf(
      sourcePath: cropped.path,
      outPath: out,
      marks: [
        PdfMark(
          page: 1,
          kind: PdfMarkKind.highlight,
          color: yellow,
          opacity: 0.4,
          textBoxes: box,
          shapes: box,
        ),
      ],
    );

    final saved = await PdfDocument.openFile(out);
    try {
      expect(await yellowIn(saved.pages[0], box.single), greaterThan(0.5));
    } finally {
      await saved.dispose();
    }
    final spike = Platform.environment['PAGEWICK_SPIKE_OUT'];
    if (spike != null) File(out).copySync(p.join(spike, 'cropped.pdf'));
  }, skip: !cropped.existsSync());

  test('on a turned page, the marks land on their text', () async {
    final turned = p.join(dir.path, 'turned.pdf');
    await arrangePdfPages(
      sourcePath: guide.path,
      outPath: turned,
      sources: const [2],
      turns: const [1],
    );
    final source = await PdfDocument.openFile(turned);
    expect(source.pages[0].rotation, PdfPageRotation.clockwise90);
    final box = await boxesOf(source.pages[0], 'Line 3 of sample text');
    await source.dispose();
    final out = p.join(dir.path, 'turned-annotated.pdf');

    await writeAnnotatedPdf(
      sourcePath: turned,
      outPath: out,
      marks: [
        PdfMark(
          page: 1,
          kind: PdfMarkKind.highlight,
          color: yellow,
          opacity: 0.4,
          textBoxes: box,
          shapes: box,
        ),
      ],
    );

    final saved = await PdfDocument.openFile(out);
    try {
      expect(await yellowIn(saved.pages[0], box.single), greaterThan(0.5));
    } finally {
      await saved.dispose();
    }
    final spike = Platform.environment['PAGEWICK_SPIKE_OUT'];
    if (spike != null) File(out).copySync(p.join(spike, 'turned.pdf'));
  }, skip: !guide.existsSync());

  test('a protected PDF keeps its password, and the note its text', () async {
    final out = p.join(dir.path, 'locked.pdf');
    await writeAnnotatedPdf(
      sourcePath: locked.path,
      outPath: out,
      password: 'xpdf123',
      marks: const [
        PdfMark(
          page: 1,
          kind: PdfMarkKind.note,
          color: yellow,
          points: [PdfPoint(300, 400)],
          text: 'Kept secret',
        ),
      ],
    );

    await expectLater(
      PdfDocument.openFile(out, passwordProvider: () => null),
      throwsA(isA<PdfPasswordException>()),
    );
    final found = await annotationsOn(out, 1, password: 'xpdf123');
    expect(found.single.contents, 'Kept secret');
  }, skip: !locked.existsSync());

  test('a wrong password is refused', () async {
    await expectLater(
      writeAnnotatedPdf(
        sourcePath: locked.path,
        outPath: p.join(dir.path, 'out.pdf'),
        password: 'nope',
        marks: const [],
      ),
      throwsA(isA<PasswordCancelled>()),
    );
  }, skip: !locked.existsSync());

  test('a PDF that forbids annotating is refused', () async {
    final out = p.join(dir.path, 'out.pdf');
    await expectLater(
      writeAnnotatedPdf(
        sourcePath: noAnnotating.path,
        outPath: out,
        marks: const [
          PdfMark(
            page: 1,
            kind: PdfMarkKind.note,
            color: yellow,
            points: [PdfPoint(300, 400)],
          ),
        ],
      ),
      throwsA(isA<AnnotatingNotAllowed>()),
    );
    expect(File(out).existsSync(), isFalse);
  }, skip: !noAnnotating.existsSync());

  test('annotations already in the PDF stay', () async {
    final once = p.join(dir.path, 'once.pdf');
    final twice = p.join(dir.path, 'twice.pdf');
    const note = PdfMark(
      page: 1,
      kind: PdfMarkKind.note,
      color: yellow,
      points: [PdfPoint(300, 400)],
    );
    await writeAnnotatedPdf(
      sourcePath: guide.path,
      outPath: once,
      marks: const [note],
    );
    await writeAnnotatedPdf(
      sourcePath: once,
      outPath: twice,
      marks: const [note],
    );

    expect(await annotationsOn(twice, 1), hasLength(2));
  }, skip: !guide.existsSync());
}
