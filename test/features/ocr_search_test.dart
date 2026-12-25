import 'package:flutter/services.dart' show FontLoader, rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pagewick/app/theme/app_theme.dart';
import 'package:pagewick/app/theme/tokens.dart';
import 'package:pagewick/core/pdf/pdf_service.dart';
import 'package:pagewick/core/platform/ocr_service.dart';
import 'package:pagewick/features/ocr/ocr_job.dart';
import 'package:pagewick/features/ocr/ocr_repository.dart';
import 'package:pagewick/features/ocr/recognised_page.dart';
import 'package:pagewick/features/ocr/recognised_text_page.dart';
import 'package:pagewick/features/opening/open_document.dart';
import 'package:pagewick/features/reader/floating_bars.dart';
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

  // The page text as pdfrx makes it for selection and search: from the
  // raw text RecognisedTextPage gives, through pdfrx's own formatter.
  Future<PdfPageText> pageText(PdfPage page, RecognisedPage recognised) =>
      RecognisedTextPage(page, recognised).loadStructuredText();

  test('the raw text has a line a line, a box a letter', () {
    final recognised = _page(upright);
    final raw = ocrRawText(recognised, upright);
    expect(raw.fullText, 'Survey notes\nTotal 1,234.50\nSigned');
    expect(raw.charRects, hasLength(raw.fullText.length));
  });

  test('the page is the same page, but with the recognised text', () async {
    final recognised = _page(upright);
    final page = RecognisedTextPage(upright, recognised);
    expect(page.basePage, same(upright));
    expect((page.pageNumber, page.width, page.height), (1, 612.0, 792.0));
    expect(page.rotation, PdfPageRotation.none);
    final text = await pageText(upright, recognised);
    expect(text.pageNumber, 1);
    expect(text.fullText, 'Survey notes\nTotal 1,234.50\nSigned');
    expect(text.charRects, hasLength(text.fullText.length));
  });

  test('a search finds words and phrases, with their boxes', () async {
    final recognised = _page(upright);
    final text = await pageText(upright, recognised);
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

  test('selecting from one word to another copies the words between', () async {
    final text = await pageText(upright, _page(upright));
    // What a selection from "notes" to "Total" holds: pdfrx selects
    // between two letters (both included).
    final start = text.fullText.indexOf('notes');
    final end = text.fullText.indexOf('Total') + 'Total'.length - 1;
    expect(text.getRangeFromAB(start, end).text, 'notes\nTotal');
  });

  test('every word has its own box, after a new block too', () async {
    // A long-press selects the word whose box holds the finger: pdfrx
    // looks for the first such fragment.
    final text = await pageText(upright, _page(upright));
    final words = [
      for (final f in text.fragments)
        if (f.text.trim().isNotEmpty) (f.text, f.bounds.toRect(page: upright)),
    ];
    expect(
      [for (final (word, _) in words) word],
      [
        'Survey', 'notes', 'Total', '1,234.50', 'Signed', //
      ],
    );
    expect(words.last.$2, _near(const Rect.fromLTRB(72, 200, 132, 212)));
    expect(words[3].$2, _near(const Rect.fromLTRB(127, 90, 207, 102)));
  });

  test('on a turned page the letters follow the line as it reads', () async {
    final turned = _TurnedPage();
    final recognised = _page(turned);
    final text = await pageText(turned, recognised);
    expect(text.fullText, 'Survey notes\nTotal 1,234.50\nSigned');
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
      bool inBar = false,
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
            theme: buildTheme(AppStyle.expressive, Brightness.light),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: Builder(
              builder: (context) {
                final bar = ReaderSearchBar(
                  document: document,
                  onRecogniseText: () => asked.add(1),
                  onQuery: (_) {},
                );
                return Scaffold(
                  body: inBar
                      ? Align(
                          alignment: Alignment.topCenter,
                          child: FloatingTopBar(field: bar),
                        )
                      : bar,
                );
              },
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
      expect(find.text('No text yet'), findsOneWidget);
      await tester.tap(find.text('Recognise text'));
      expect(asked, [1]);
    });

    testWidgets('the hint and the button share a narrow bar', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 640);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      // Its real letters: the test's own are twice as wide.
      final font = FontLoader(Tokens.font)
        ..addFont(
          rootBundle.load('assets/fonts/AtkinsonHyperlegible-Regular.ttf'),
        );
      await tester.runAsync(font.load);
      await pump(tester, recognised: 0, inBar: true);
      expect(tester.takeException(), isNull);
      final bar = tester.getRect(find.byType(ReaderSearchBar));
      final hint = tester.getRect(find.text('No text yet'));
      expect(hint.top, greaterThanOrEqualTo(bar.top));
      expect(hint.bottom, lessThanOrEqualTo(bar.bottom));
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

  testWidgets('the search box takes the focus from the page', (tester) async {
    // The viewer has it after a scroll or a tap on the page.
    final viewer = FocusNode();
    addTearDown(viewer.dispose);
    final searching = ValueNotifier(false);
    addTearDown(searching.dispose);
    final document = OpenedDocument(
      hash: 'typed',
      path: '/docs/typed.pdf',
      displayName: 'typed.pdf',
      pdf: OpenedPdf(
        FakePdfDocument(),
        pageCount: 3,
        isEncrypted: false,
        hasTextLayer: true,
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ocrAvailableProvider.overrideWith((ref) async => true),
          recognisedPageCountProvider('typed')
              .overrideWith((ref) => Stream.value(0)),
        ],
        child: MaterialApp(
          theme: buildTheme(AppStyle.expressive, Brightness.light),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Scaffold(
            body: Column(
              children: [
                ValueListenableBuilder(
                  valueListenable: searching,
                  builder: (context, on, _) => on
                      ? ReaderSearchBar(
                          document: document,
                          onRecogniseText: () {},
                          onQuery: (_) {},
                        )
                      : const SizedBox(),
                ),
                Focus(focusNode: viewer, child: const SizedBox(height: 100)),
              ],
            ),
          ),
        ),
      ),
    );
    viewer.requestFocus();
    await tester.pumpAndSettle();
    expect(viewer.hasFocus, isTrue);

    searching.value = true;
    await tester.pumpAndSettle();
    expect(viewer.hasFocus, isFalse);
    expect(tester.testTextInput.isVisible, isTrue);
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
