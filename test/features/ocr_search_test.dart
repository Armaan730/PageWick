import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pagewick/app/theme/app_theme.dart';
import 'package:pagewick/app/theme/tokens.dart';
import 'package:pagewick/core/pdf/pdf_service.dart';
import 'package:pagewick/core/platform/ocr_service.dart';
import 'package:pagewick/features/ocr/ocr_job.dart';
import 'package:pagewick/features/ocr/ocr_repository.dart';
import 'package:pagewick/features/ocr/ocr_text.dart';
import 'package:pagewick/features/ocr/recognised_page.dart';
import 'package:pagewick/features/opening/open_document.dart';
import 'package:pagewick/features/search/reader_search_bar.dart';
import 'package:pagewick/l10n/app_localizations.dart';
import 'package:pdfrx/pdfrx.dart';

import '../helpers.dart';

/// A portrait page stored sideways: /Rotate 90, so it shows landscape.
class _TurnedPage extends Fake implements PdfPage {
  @override
  int get pageNumber => 2;
  @override
  double get width => 792;
  @override
  double get height => 612;
  @override
  PdfPageRotation get rotation => PdfPageRotation.clockwise90;
}

/// A line of [words] as they show on screen (y down, from [left], [top]),
/// each 10 pt a letter with 5 pt between words, stored on [page].
OcrLine _line(
  PdfPage page,
  int block,
  List<String> words,
  double left,
  double top,
) {
  final out = <OcrWord>[];
  var x = left;
  for (final word in words) {
    final onScreen = Rect.fromLTRB(x, top, x + 10.0 * word.length, top + 12);
    out.add(OcrWord(word, onScreen.toPdfRect(page: page)));
    x = onScreen.right + 5;
  }
  return OcrLine(
    block: block,
    text: words.join(' '),
    box: out.map((w) => w.box).reduce((a, b) => a.merge(b)),
    words: out,
  );
}

RecognisedPage _page(PdfPage page) => RecognisedPage(
  page: page.pageNumber,
  lines: [
    _line(page, 0, ['Survey', 'notes'], 72, 72),
    _line(page, 0, ['Total', '1,234.50'], 72, 90),
    _line(page, 1, ['Signed'], 72, 200),
  ],
);

void main() {
  final upright = FakePdfDocument().pages.first;

  test('the text reads like the stored text, every letter with a box', () {
    final recognised = _page(upright);
    final text = ocrPageText(recognised, upright);
    expect(text.pageNumber, 1);
    expect(text.fullText, recognised.text);
    expect(text.fullText, 'Survey notes\nTotal 1,234.50\n\nSigned');
    expect(text.charRects, hasLength(text.fullText.length));
    // The fragments, one a line, hold every letter between them.
    expect(text.fragments.map((f) => f.text), [
      'Survey notes\n',
      'Total 1,234.50\n\n',
      'Signed',
    ]);
    expect(text.fragments.map((f) => f.index), [0, 13, 29]);
  });

  test('a search finds words and phrases, with their boxes', () async {
    final recognised = _page(upright);
    final text = ocrPageText(recognised, upright);
    Future<List<Rect>> find(String query) async => [
      await for (final m in text.allMatches(query, caseInsensitive: true))
        m.bounds.toRect(page: upright),
    ];

    // "notes": the second word, all of it.
    expect(await find('NOTES'), [
      _near(recognised.lines[0].words[1].box.toRect(page: upright)),
    ]);
    // A phrase covers both words and the gap between them.
    expect(await find('survey notes'), [
      _near(const Rect.fromLTRB(72, 72, 187, 84)),
    ]);
    // Part of a word: its share of the box.
    expect(await find('1,234'), [
      _near(const Rect.fromLTRB(127, 90, 177, 102)),
    ]);
    expect(await find('sign'), [_near(const Rect.fromLTRB(72, 200, 112, 212))]);
    expect(await find('nothing'), isEmpty);
  });

  test('on a turned page the letters follow the line as it reads', () async {
    final turned = _TurnedPage();
    final recognised = _page(turned);
    final text = ocrPageText(recognised, turned);
    expect(text.fullText, 'Survey notes\nTotal 1,234.50\n\nSigned');
    // The boxes are kept on the stored page, which runs the other way.
    final word = recognised.lines[0].words[0].box;
    expect(word.width, closeTo(12, 0.01));
    expect(word.height, closeTo(60, 0.01));
    // Shown upright, "Sur" is the first three letters of "Survey".
    final [match] = await text.allMatches('sur').toList();
    expect(
      match.bounds.toRect(page: turned),
      _near(const Rect.fromLTRB(72, 72, 102, 84)),
    );
  });

  group('the search bar on a scanned PDF', () {
    final document = OpenedDocument(
      hash: 'scan',
      path: '/docs/scan.pdf',
      displayName: 'scan.pdf',
      pdf: OpenedPdf(
        FakePdfDocument(),
        pageCount: 3,
        isEncrypted: false,
        hasTextLayer: false,
      ),
    );

    Future<List<int>> pump(
      WidgetTester tester, {
      required int recognised,
      bool available = true,
      bool running = false,
    }) async {
      final asked = <int>[];
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ocrAvailableProvider.overrideWith((ref) async => available),
            recognisedPageCountProvider('scan')
                .overrideWith((ref) => Stream.value(recognised)),
            if (running)
              ocrJobProvider(document)
                  .overrideWith(() => _RunningJob(document)),
          ],
          child: MaterialApp(
            theme: buildTheme(AppStyle.blotter, Brightness.light),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: Scaffold(
              body: ReaderSearchBar(
                searcher: ValueNotifier(null),
                document: document,
                onRecogniseText: () => asked.add(1),
                onQuery: (_) {},
                onPrevious: () {},
                onNext: () {},
                onClose: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return asked;
    }

    bool enabled(WidgetTester tester) =>
        tester.widget<TextField>(find.byType(TextField)).enabled ?? true;

    testWidgets('nothing recognised: it offers to recognise the text', (
      tester,
    ) async {
      final asked = await pump(tester, recognised: 0);
      expect(enabled(tester), isFalse);
      expect(
        find.text('This scanned PDF has no text yet. Recognise it to search.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Recognise text'));
      expect(asked, [1]);
    });

    testWidgets('while recognising: search waits for the first page', (
      tester,
    ) async {
      await pump(tester, recognised: 0, running: true);
      expect(enabled(tester), isFalse);
      expect(find.text('Recognise text'), findsNothing);
      expect(
        find.text('Search works once the first page is recognised.'),
        findsOneWidget,
      );
    });

    testWidgets('no recogniser on this phone: it says so', (tester) async {
      await pump(tester, recognised: 0, available: false);
      expect(find.text('Recognise text'), findsNothing);
      expect(
        find.text(
          'This looks like a scanned PDF, so it has no text to search.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('some pages recognised: it searches', (tester) async {
      await pump(tester, recognised: 1);
      expect(enabled(tester), isTrue);
      expect(find.text('Search in document'), findsOneWidget);
      expect(find.text('Recognise text'), findsNothing);
    });
  });
}

/// Recognising, as far as the search bar can tell.
class _RunningJob extends OcrJob {
  _RunningJob(super.document);

  @override
  OcrProgress build() => const OcrRunning(0, 3);
}

Matcher _near(Rect expected) => predicate<Rect>(
  (r) =>
      (r.left - expected.left).abs() < 0.01 &&
      (r.top - expected.top).abs() < 0.01 &&
      (r.right - expected.right).abs() < 0.01 &&
      (r.bottom - expected.bottom).abs() < 0.01,
  'about $expected',
);
