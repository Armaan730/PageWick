import 'dart:io';
import 'dart:ui' show Rect;

import 'package:flutter_test/flutter_test.dart';
import 'package:pagewick/core/pdf/text_layer_writer.dart';
import 'package:path/path.dart' as p;
import 'package:pdfrx/pdfrx.dart';

/// Words as they show on screen (y down, the page turned upright), as
/// [TextLayerWord]s on the stored page, like recognised words.
List<TextLayerWord> wordsAt(PdfPage page, List<(String, Rect)> words) => [
  for (final (text, box) in words)
    TextLayerWord(text, box.toPdfRect(page: page)),
];

/// Where [query] is found on [page], shown upright; empty when it isn't.
Future<List<Rect>> found(PdfPage page, String query) async {
  final text = await page.loadStructuredText();
  return [
    await for (final m in text.allMatches(query, caseInsensitive: false))
      m.bounds.toRect(page: page),
  ];
}

/// [inner] lies within [outer], give or take [slack] points.
Matcher within(Rect outer, {double slack = 3}) => predicate<Rect>(
  (r) =>
      outer.inflate(slack).contains(r.topLeft) &&
      outer.inflate(slack).contains(r.bottomRight),
  'within $outer',
);

void main() {
  final scanned = File('test_assets/scanned-text.pdf');
  final locked = File('test_assets/locked-xpdf123.pdf');
  final noChanges = File('test_assets/no-changes.pdf');
  late Directory dir;

  setUp(() async {
    await pdfrxInitialize();
    dir = Directory.systemTemp.createTempSync('pagewick_text_layer');
  });
  tearDown(() => dir.deleteSync(recursive: true));

  // Where the words are on the sample, roughly, as shown.
  const survey = Rect.fromLTRB(72, 60, 170, 84);
  const notes = Rect.fromLTRB(176, 60, 240, 84);
  const turned = Rect.fromLTRB(72, 60, 160, 84);

  test(
    'other apps find the words where they are, on upright and turned pages',
    () async {
      final source = await PdfDocument.openFile(scanned.path);
      final upright = source.pages[0];
      final sideways = source.pages[1];
      expect(sideways.rotation, PdfPageRotation.clockwise90);
      final layer = [
        TextLayerPage(
          1,
          wordsAt(upright, [('Survey', survey), ('notes', notes)]),
        ),
        TextLayerPage(2, wordsAt(sideways, [('Turned', turned)])),
      ];
      await source.dispose();
      final out = p.join(dir.path, 'searchable.pdf');

      await writeTextLayerPdf(
        sourcePath: scanned.path,
        outPath: out,
        pages: layer,
      );

      final copy = await PdfDocument.openFile(out);
      addTearDown(copy.dispose);
      expect(copy.pages, hasLength(3));
      final [s] = await found(copy.pages[0], 'Survey');
      expect(s, within(survey));
      expect(s.width, greaterThan(survey.width * 0.8));
      expect(await found(copy.pages[0], 'notes'), [within(notes)]);
      // A space between the words, for every app.
      expect(await found(copy.pages[0], 'Survey notes'), hasLength(1));
      final raw = (await copy.pages[0].loadText())!.fullText;
      expect(raw, contains('Survey notes'));
      // On the turned page it reads the right way round, where it shows.
      final [t] = await found(copy.pages[1], 'Turned');
      expect(t, within(turned));
      expect(t.width, greaterThan(turned.width * 0.8));
      expect(await found(copy.pages[2], 'Turned'), isEmpty);
    },
  );

  test('the pages look exactly the same', () async {
    final source = await PdfDocument.openFile(scanned.path);
    final layer = [
      TextLayerPage(
        1,
        wordsAt(source.pages[0], [('Survey', survey), ('notes', notes)]),
      ),
    ];
    final out = p.join(dir.path, 'searchable.pdf');
    await writeTextLayerPdf(
      sourcePath: scanned.path,
      outPath: out,
      pages: layer,
    );
    final copy = await PdfDocument.openFile(out);
    addTearDown(copy.dispose);
    addTearDown(source.dispose);

    Future<List<int>> pixels(PdfPage page) async {
      final image = (await page.render(width: 153, height: 198))!;
      try {
        return List.of(image.pixels);
      } finally {
        image.dispose();
      }
    }

    expect(await pixels(copy.pages[0]), await pixels(source.pages[0]));
  });

  test('only Latin letters are written', () {
    expect(latinText('Café – “quoted” €5'), 'Café – “quoted” €5');
    expect(latinText('नमस्ते world'), ' world');
    expect(latinText('日本'), '');
  });

  test('a word runs the way its line reads on every turn', () {
    const box = PdfRect(100, 300, 200, 280); // 100 wide, 20 tall
    final upright = wordPlacement(box, 0)!;
    expect((upright.origin.x, upright.origin.y), (100.0, 280.0));
    expect((upright.along, upright.up), ((1.0, 0.0), (0.0, 1.0)));
    expect((upright.length, upright.height), (100.0, 20.0));
    // Turned a quarter: the line runs up the stored page.
    final quarter = wordPlacement(box, 1)!;
    expect((quarter.origin.x, quarter.origin.y), (200.0, 280.0));
    expect((quarter.along, quarter.up), ((0.0, 1.0), (-1.0, 0.0)));
    expect((quarter.length, quarter.height), (20.0, 100.0));
    expect(wordPlacement(const PdfRect(1, 1, 1, 1), 0), isNull);
  });

  test('a locked PDF keeps its password', () async {
    final out = p.join(dir.path, 'locked.pdf');
    final source = await PdfDocument.openFile(
      locked.path,
      passwordProvider: () => 'xpdf123',
    );
    final layer = [
      TextLayerPage(1, wordsAt(source.pages[0], [('Hidden', survey)])),
    ];
    await source.dispose();

    await writeTextLayerPdf(
      sourcePath: locked.path,
      outPath: out,
      pages: layer,
      password: 'xpdf123',
    );

    await expectLater(
      PdfDocument.openFile(out),
      throwsA(isA<PdfPasswordException>()),
    );
    final copy = await PdfDocument.openFile(
      out,
      passwordProvider: () => 'xpdf123',
    );
    addTearDown(copy.dispose);
    expect(await found(copy.pages[0], 'Hidden'), hasLength(1));
  });

  test('a PDF whose author forbids changes is refused', () async {
    final out = p.join(dir.path, 'refused.pdf');
    await expectLater(
      writeTextLayerPdf(
        sourcePath: noChanges.path,
        outPath: out,
        pages: const [
          TextLayerPage(1, [TextLayerWord('Word', PdfRect(72, 720, 120, 700))]),
        ],
      ),
      throwsA(isA<ChangingNotAllowed>()),
    );
    expect(File(out).existsSync(), isFalse);
  });

  test('a wrong page number fails without writing', () async {
    final out = p.join(dir.path, 'wrong.pdf');
    await expectLater(
      writeTextLayerPdf(
        sourcePath: scanned.path,
        outPath: out,
        pages: const [
          TextLayerPage(9, [TextLayerWord('Word', PdfRect(72, 720, 120, 700))]),
        ],
      ),
      throwsA(isA<PdfException>()),
    );
    expect(File(out).existsSync(), isFalse);
  });
}
