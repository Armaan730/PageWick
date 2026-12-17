import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:pagewick/core/platform/ocr_service.dart';
import 'package:pagewick/features/ocr/recognised_page.dart';
import 'package:pdfrx/pdfrx.dart';

import '../helpers.dart';

/// A 612 × 792 point page drawn 2200 pixels high: 2200 / 792 pixels a point.
const _scale = 2200 / 792;

OcrImageLine _line(int block, String text, List<(String, Rect)> words) =>
    OcrImageLine(
      block: block,
      text: text,
      box: words.map((w) => w.$2).reduce((a, b) => a.expandToInclude(b)),
      words: [for (final (text, box) in words) OcrImageWord(text, box)],
    );

/// A one-page document whose page can be swapped, as turning the view does.
class _TurningDocument extends FakePdfDocument {
  _TurningDocument() : super(pageCount: 1);

  List<PdfPage> shown = [FakePdfPage(1)];

  @override
  List<PdfPage> get pages => shown;
}

/// The page of [FakePdfDocument] turned a quarter clockwise.
class _TurnedPage extends FakePdfPage {
  _TurnedPage() : super(1, landscape: true);

  @override
  PdfPageRotation get rotation => PdfPageRotation.clockwise90;
}

void main() {
  test('reads what OcrEngine.kt sends', () {
    final image = ocrImageFromMap({
      'width': 1700,
      'height': 2200,
      'lines': [
        {
          'block': 0,
          'text': 'Hello there',
          'box': [100, 200, 520, 250],
          'words': [
            {
              'text': 'Hello',
              'box': [100, 200, 300, 250],
            },
            {
              'text': 'there',
              'box': [320, 200, 520, 250],
            },
          ],
        },
      ],
    });
    expect(image.width, 1700);
    expect(image.height, 2200);
    final line = image.lines.single;
    expect(line.block, 0);
    expect(line.text, 'Hello there');
    expect(line.box, const Rect.fromLTRB(100, 200, 520, 250));
    expect(line.words.map((w) => w.text), ['Hello', 'there']);
    expect(line.words.last.box, const Rect.fromLTRB(320, 200, 520, 250));
  });

  group('recognisedPageOf', () {
    final page = FakePdfDocument().pages.first; // 612 × 792, unturned

    test('boxes go from pixels, y down, to points on the page, y up', () {
      final result = recognisedPageOf(
        OcrImage(
          width: 1700,
          height: 2200,
          lines: [
            _line(0, 'Hello', [
              ('Hello', const Rect.fromLTRB(100, 200, 300, 250)),
            ]),
          ],
        ),
        page,
      );
      expect(result.page, 1);
      final box = result.lines.single.words.single.box;
      expect(box.left, closeTo(100 / _scale, 0.01));
      expect(box.right, closeTo(300 / _scale, 0.01));
      expect(box.top, closeTo(792 - 200 / _scale, 0.01));
      expect(box.bottom, closeTo(792 - 250 / _scale, 0.01));
      expect(result.lines.single.box, box);
    });

    test('the text: lines on their own lines, blocks apart', () {
      const box = Rect.fromLTRB(0, 0, 10, 10);
      final result = recognisedPageOf(
        OcrImage(
          width: 1700,
          height: 2200,
          lines: [
            _line(0, 'Title', [('Title', box)]),
            _line(1, 'First line', [('First', box), ('line', box)]),
            _line(1, 'second line', [('second', box), ('line', box)]),
          ],
        ),
        page,
      );
      expect(result.text, 'Title\n\nFirst line\nsecond line');
      expect(
        recognisedPageOf(
          const OcrImage(width: 1, height: 1, lines: []),
          page,
        ).text,
        '',
      );
    });
  });

  group('recognisePage', () {
    late Directory work;
    setUp(() => work = Directory.systemTemp.createTempSync('pagewick_ocr'));
    tearDown(() => work.deleteSync(recursive: true));

    test(
      'draws the page in the background, recognises it, tidies up',
      () async {
        final pdf = FakePdfService();
        final ocr = FakeOcr()
          ..images.add(
            OcrImage(
              width: 1700,
              height: 2200,
              lines: [
                _line(0, 'Hello', [
                  ('Hello', const Rect.fromLTRB(100, 200, 300, 250)),
                ]),
              ],
            ),
          );
        final document = FakePdfDocument();

        final result = await recognisePage(
          pdf: pdf,
          ocr: ocr,
          document: document,
          pageNumber: 3,
          workDir: work,
        );

        expect(pdf.backgroundPages, [3]);
        expect(result.page, 3);
        expect(result.text, 'Hello');
        final (path, existed) = ocr.asked.single;
        expect(existed, isTrue);
        expect(File(path).existsSync(), isFalse);
        expect(work.listSync(), isEmpty);
      },
    );

    test('turning the view meanwhile doesn\'t move the words', () async {
      Future<RecognisedPage> read({required bool turn}) async {
        final ocr = FakeOcr()
          ..hold = Completer<void>()
          ..images.add(
            OcrImage(
              width: 1700,
              height: 2200,
              lines: [
                _line(0, 'Hello', [
                  ('Hello', const Rect.fromLTRB(100, 200, 300, 250)),
                ]),
              ],
            ),
          );
        final document = _TurningDocument();
        final reading = recognisePage(
          pdf: FakePdfService(),
          ocr: ocr,
          document: document,
          pageNumber: 1,
          workDir: work,
        );
        while (ocr.asked.isEmpty) {
          await Future<void>.delayed(const Duration(milliseconds: 5));
        }
        if (turn) document.shown = [_TurnedPage()];
        ocr.hold!.complete();
        return reading;
      }

      final still = await read(turn: false);
      final turned = await read(turn: true);
      expect(turned.lines.single.box, still.lines.single.box);
      expect(
        turned.lines.single.words.single.box,
        still.lines.single.words.single.box,
      );
    });

    test('a page that can\'t be drawn, or recognition failing, throws '
        'OcrFailed and leaves nothing behind', () async {
      final pdf = FakePdfService()..pagePng = null;
      final ocr = FakeOcr();
      await expectLater(
        recognisePage(
          pdf: pdf,
          ocr: ocr,
          document: FakePdfDocument(),
          pageNumber: 1,
          workDir: work,
        ),
        throwsA(isA<OcrFailed>()),
      );
      expect(ocr.asked, isEmpty);

      pdf.pagePng = FakePdfService().pagePng;
      ocr.error = const OcrFailed('broken');
      await expectLater(
        recognisePage(
          pdf: pdf,
          ocr: ocr,
          document: FakePdfDocument(),
          pageNumber: 1,
          workDir: work,
        ),
        throwsA(isA<OcrFailed>()),
      );
      expect(work.listSync(), isEmpty);
    });
  });

  test('without the recogniser', () async {
    expect(await const NoOcr().isAvailable(), isFalse);
    await expectLater(
      const NoOcr().recognize('x.png'),
      throwsA(isA<OcrFailed>()),
    );
  });
}
