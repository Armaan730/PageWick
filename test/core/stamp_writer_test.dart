import 'dart:io';
import 'dart:ui' show Color, Offset, Rect, Size;

import 'package:flutter_test/flutter_test.dart';
import 'package:pagewick/core/pdf/stamp_writer.dart';
import 'package:pagewick/core/pdf/text_layer_writer.dart'
    show ChangingNotAllowed;
import 'package:pagewick/features/sign/signature.dart';
import 'package:pagewick/features/sign/stamps.dart';
import 'package:path/path.dart' as p;
import 'package:pdfrx/pdfrx.dart';

const _blue = Color(0xFF1B4FA8);

/// A tall "L": its corner shows which way up it was written.
final _corner = Signature(
  id: 'L',
  kind: SignatureKind.signature,
  color: _blue,
  width: 4,
  strokes: const [
    [Offset(0, -60), Offset(0, -30), Offset(0, 0)],
    [Offset(0, 0), Offset(50, 0), Offset(100, 0)],
  ],
);

/// A page's pixels as it's shown, two per point.
class _Shown {
  _Shown(this.image);

  final PdfImage image;

  static Future<_Shown> of(PdfPage page) async {
    final w = page.width * 2, h = page.height * 2;
    final image = await page.render(
      width: w.round(),
      height: h.round(),
      fullWidth: w,
      fullHeight: h,
      backgroundColor: 0xFFFFFFFF,
    );
    return _Shown(image!);
  }

  (int, int, int) _at(int x, int y) {
    final i = (y * image.width + x) * 4; // BGRA
    final px = image.pixels;
    return (px[i + 2], px[i + 1], px[i]);
  }

  /// What every pixel close to [color] covers, in points; null for none.
  Rect? covering(Color color, {Rect? within, int slack = 40}) {
    final argb = color.toARGB32();
    final r = (argb >> 16) & 0xFF, g = (argb >> 8) & 0xFF, b = argb & 0xFF;
    Rect? box;
    for (var y = 0; y < image.height; y++) {
      for (var x = 0; x < image.width; x++) {
        final point = Offset(x / 2, y / 2);
        if (within != null && !within.contains(point)) continue;
        final (pr, pg, pb) = _at(x, y);
        if ((pr - r).abs() > slack ||
            (pg - g).abs() > slack ||
            (pb - b).abs() > slack) {
          continue;
        }
        final dot = point & const Size.square(0.5);
        box = box?.expandToInclude(dot) ?? dot;
      }
    }
    return box;
  }
}

Matcher _about(Rect want, {double slack = 1.5}) => predicate<Rect?>(
  (r) =>
      r != null &&
      (r.left - want.left).abs() <= slack &&
      (r.top - want.top).abs() <= slack &&
      (r.right - want.right).abs() <= slack &&
      (r.bottom - want.bottom).abs() <= slack,
  'about $want',
);

void main() {
  final form = File('test_assets/form.pdf');
  late Directory dir;

  setUp(() async {
    await pdfrxInitialize();
    dir = Directory.systemTemp.createTempSync('pagewick_stamps');
  });
  tearDown(() => dir.deleteSync(recursive: true));

  Future<PdfDocument> stamped(
    File source,
    List<PlacedStamp> stamps, {
    String? password,
  }) async {
    final before = await PdfDocument.openFile(
      source.path,
      passwordProvider: password == null ? null : () => password,
    );
    final written = await pdfStampsOf(stamps, (page) => before.pages[page - 1]);
    await before.dispose();
    final out = p.join(dir.path, 'out.pdf');
    await writeStampedPdf(
      sourcePath: source.path,
      outPath: out,
      stamps: written,
      password: password,
    );
    final copy = await PdfDocument.openFile(
      out,
      passwordProvider: password == null ? null : () => password,
    );
    addTearDown(copy.dispose);
    return copy;
  }

  // Letters Helvetica doesn't have go in as a picture. The test font draws
  // every letter as a filled box, so the ink's edges are the text's.
  for (final page in [1, 2, 3]) {
    test('typed Hindi and rupees are kept, in place, on page $page', () async {
      final stamp = TextStamp('नमस्ते ₹500');
      final rect = const Offset(200, 420) & stamp.size;
      final copy = await stamped(form, [
        PlacedStamp(page: page, stamp: stamp, rect: rect),
      ]);
      final shown = await _Shown.of(copy.pages[page - 1]);
      final ink = shown.covering(TextStamp.color, within: rect.inflate(12));
      expect(ink, isNotNull);
      expect(ink!.left, closeTo(rect.left, 4));
      expect(ink.width, greaterThan(rect.width * 0.8));
      expect(rect.inflate(2).contains(ink.topLeft), isTrue);
      expect(rect.inflate(2).contains(ink.bottomRight), isTrue);
    });
  }

  // Page 1 is upright, page 2 stored sideways, page 3 cropped.
  for (final page in [1, 2, 3]) {
    test('a signature lands where it was placed, on page $page', () async {
      final stamp = SignatureStamp(_corner);
      final source = await PdfDocument.openFile(form.path);
      final size = Size(
        source.pages[page - 1].width,
        source.pages[page - 1].height,
      );
      await source.dispose();
      final rect = stampRect(stamp, size, const Offset(180, 400));
      final copy = await stamped(form, [
        PlacedStamp(page: page, stamp: stamp, rect: rect),
      ]);

      final shown = await _Shown.of(copy.pages[page - 1]);
      expect(shown.covering(_blue), _about(rect));
      // The right way up: nothing in the upper right.
      expect(
        shown.covering(
          _blue,
          within: Rect.fromLTRB(
            rect.left + rect.width * 0.2,
            rect.top,
            rect.right,
            rect.bottom - rect.height * 0.2,
          ),
        ),
        isNull,
      );
      // No other page has it.
      for (final other in [1, 2, 3]) {
        if (other == page) continue;
        final elsewhere = await _Shown.of(copy.pages[other - 1]);
        expect(elsewhere.covering(_blue), isNull, reason: 'page $other');
      }
    });

    test('the date is text where it was placed, on page $page', () async {
      final stamp = DateStamp('20 December 2026');
      const rect = Rect.fromLTWH(360, 520, 120, 14);
      final copy = await stamped(form, [
        PlacedStamp(page: page, stamp: stamp, rect: rect),
      ]);

      final shown = copy.pages[page - 1];
      final text = await shown.loadStructuredText();
      final found = await text.allMatches('20 December 2026').toList();
      expect(found, hasLength(1));
      final box = found.single.bounds.toRect(page: shown);
      expect(box.left, closeTo(rect.left, 3));
      expect(box.right, closeTo(rect.right, 3));
      expect(box.top, greaterThan(rect.top - 6));
      expect(box.bottom, lessThan(rect.bottom + 6));
      // What was there is still there.
      expect(text.fullText, contains('both sides agree'));
    });
  }

  test('a tap with the pen is a dot', () async {
    final dot = Signature(
      id: 'dot',
      kind: SignatureKind.initials,
      color: _blue,
      width: 10,
      strokes: const [
        [Offset(0, -20)],
      ],
    );
    const rect = Rect.fromLTWH(200, 400, 20, 20);
    final copy = await stamped(form, [
      PlacedStamp(page: 1, stamp: SignatureStamp(dot), rect: rect),
    ]);
    expect((await _Shown.of(copy.pages[0])).covering(_blue), _about(rect));
  });

  test('several on one page', () async {
    final stamp = SignatureStamp(_corner);
    const first = Rect.fromLTWH(80, 300, 104, 64);
    const second = Rect.fromLTWH(300, 500, 52, 32);
    final copy = await stamped(form, [
      PlacedStamp(page: 1, stamp: stamp, rect: first),
      PlacedStamp(page: 1, stamp: stamp, rect: second),
    ]);
    final shown = await _Shown.of(copy.pages[0]);
    expect(shown.covering(_blue, within: first.inflate(20)), _about(first));
    expect(shown.covering(_blue, within: second.inflate(20)), _about(second));
  });

  test('a locked PDF keeps its password', () async {
    final locked = File('test_assets/locked-xpdf123.pdf');
    await stamped(locked, [
      PlacedStamp(
        page: 1,
        stamp: SignatureStamp(_corner),
        rect: const Rect.fromLTWH(200, 400, 104, 64),
      ),
    ], password: 'xpdf123');
    await expectLater(
      PdfDocument.openFile(p.join(dir.path, 'out.pdf')),
      throwsA(isA<PdfPasswordException>()),
    );
  });

  test('a PDF whose author forbids changes is refused', () async {
    final out = p.join(dir.path, 'refused.pdf');
    await expectLater(
      writeStampedPdf(
        sourcePath: 'test_assets/no-changes.pdf',
        outPath: out,
        stamps: const [
          PdfTextStamp(
            page: 1,
            color: 0xFF202124,
            text: 'Date',
            start: PdfPoint(100, 100),
            end: PdfPoint(150, 100),
            size: 12,
          ),
        ],
      ),
      throwsA(isA<ChangingNotAllowed>()),
    );
    expect(File(out).existsSync(), isFalse);
  });

  test('a page that isn\'t there fails without writing', () async {
    final out = p.join(dir.path, 'wrong.pdf');
    await expectLater(
      writeStampedPdf(
        sourcePath: form.path,
        outPath: out,
        stamps: const [
          PdfInkStamp(
            page: 9,
            color: 0xFF202124,
            width: 2,
            strokes: [
              [PdfPoint(1, 1), PdfPoint(2, 2)],
            ],
          ),
        ],
      ),
      throwsA(isA<PdfException>()),
    );
    expect(File(out).existsSync(), isFalse);
  });

  test('a certificate signature is noticed, an empty field is not', () async {
    expect(
      await pdfHasDigitalSignature('test_assets/signed-digitally.pdf'),
      isTrue,
    );
    expect(await pdfHasDigitalSignature(form.path), isFalse);
    expect(
      await pdfHasDigitalSignature(
        'test_assets/locked-xpdf123.pdf',
        password: 'xpdf123',
      ),
      isFalse,
    );
  });
}
