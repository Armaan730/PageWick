import 'dart:async';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pagewick/app/theme/app_theme.dart';
import 'package:pagewick/app/theme/tokens.dart';
import 'package:pagewick/core/pdf/pdf_service.dart';
import 'package:pagewick/core/platform/ocr_service.dart';
import 'package:pagewick/core/storage/app_storage.dart';
import 'package:pagewick/core/storage/database.dart';
import 'package:pagewick/core/storage/settings_store.dart';
import 'package:pagewick/core/util/logger.dart';
import 'package:pagewick/features/forms/form_filling.dart';
import 'package:pagewick/features/ocr/ocr_geometry.dart';
import 'package:pagewick/features/ocr/ocr_job.dart';
import 'package:pagewick/features/ocr/ocr_progress_card.dart';
import 'package:pagewick/features/ocr/ocr_repository.dart';
import 'package:pagewick/features/ocr/recognised_page.dart';
import 'package:pagewick/features/opening/open_document.dart';
import 'package:pagewick/features/reader/reader_controller.dart';
import 'package:pagewick/features/sign/signing.dart';
import 'package:pagewick/l10n/app_localizations.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers.dart';

OcrImage _words(String text) => OcrImage(
  width: 1700,
  height: 2200,
  lines: [
    OcrImageLine(
      block: 0,
      text: text,
      box: const Rect.fromLTRB(100, 200, 300, 250),
      words: [OcrImageWord(text, const Rect.fromLTRB(100, 200, 300, 250))],
    ),
  ],
);

OpenedDocument _scan({int pages = 5, bool hasTextLayer = false}) =>
    OpenedDocument(
      hash: 'scan',
      path: '/docs/scan.pdf',
      displayName: 'scan.pdf',
      pdf: OpenedPdf(
        FakePdfDocument(pageCount: pages),
        pageCount: pages,
        isEncrypted: false,
        hasTextLayer: hasTextLayer,
      ),
    );

void main() {
  final l10n = lookupAppLocalizations(const Locale('en'));

  group('stored lines', () {
    test('round-trip, a tenth of a point is enough', () {
      final lines = [
        const OcrLine(
          block: 1,
          text: 'Hello there',
          box: PdfRect(72, 720, 200, 700),
          words: [
            OcrWord('Hello', PdfRect(72.04, 720, 120.26, 700.5)),
            OcrWord('there', PdfRect(130, 719, 200, 700)),
          ],
        ),
      ];
      final json = encodeOcrLines(lines);
      expect(json, contains('["Hello",72,720,120.3,700.5]'));
      final [line] = decodeOcrLines(json);
      expect(line.block, 1);
      expect(line.text, 'Hello there');
      expect(line.words.map((w) => w.text), ['Hello', 'there']);
      expect(line.words.first.box, const PdfRect(72, 720, 120.3, 700.5));
      // The line's box is its words' boxes together.
      expect(line.box, const PdfRect(72, 720, 200, 700));
    });

    test('damaged or empty: no lines', () {
      expect(decodeOcrLines('not json'), isEmpty);
      expect(decodeOcrLines('[{"b":0,"t":"x","w":[]}]'), isEmpty);
      expect(decodeOcrLines(encodeOcrLines(const [])), isEmpty);
    });
  });

  group('the job', () {
    late AppDatabase db;
    late FakePdfService pdf;
    late FakeOcr ocr;
    late ProviderContainer container;
    late OpenedDocument document;
    late List<OcrProgress> seen;

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      pdf = FakePdfService();
      ocr = FakeOcr();
      final storage = Directory.systemTemp.createTempSync('pagewick_ocr_job');
      container = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          pdfServiceProvider.overrideWithValue(pdf),
          ocrServiceProvider.overrideWithValue(ocr),
          appStorageDirProvider.overrideWithValue(storage),
          loggerProvider.overrideWithValue(AppLogger(Directory(storage.path))),
        ],
      );
      document = _scan();
      seen = [];
      // Like the reader: listening keeps the job alive.
      container.listen(ocrJobProvider(document), (_, next) => seen.add(next));
      addTearDown(() async {
        container.dispose();
        await db.close();
        storage.deleteSync(recursive: true);
      });
    });

    OcrJob job() => container.read(ocrJobProvider(document).notifier);
    OcrRepository repository() => container.read(ocrRepositoryProvider);

    test(
      'reads each page without text of its own, once, and keeps it',
      () async {
        pdf.pagesWithText = {2};
        await repository().save(
          'scan',
          const RecognisedPage(page: 4, lines: []),
          engine: 'fake',
          at: DateTime(2026),
        );
        ocr.images.addAll([_words('One'), _words('Three')]);

        await job().start();

        expect(pdf.backgroundPages, [1, 3, 5]);
        expect(await repository().recognisedPages('scan'), {1, 3, 4, 5});
        expect((await repository().page('scan', 1))!.text, 'One');
        expect((await repository().page('scan', 3))!.text, 'Three');
        expect((await repository().page('scan', 5))!.text, '');
        final row = await (db.select(
          db.ocrPages,
        )..where((o) => o.page.equals(1))).getSingle();
        expect(row.engine, 'fake');
        expect(row.content, 'One');

        expect(
          [
            for (final s in seen)
              if (s is OcrRunning) (s.done, s.total),
          ],
          [(0, 0), (0, 3), (1, 3), (2, 3)],
        );
        final done = seen.last as OcrDone;
        expect((done.read, done.withText, done.failed), (3, 2, 0));
        expect(done.cancelled, isFalse);

        // Nothing left to read.
        pdf.backgroundPages.clear();
        await job().start();
        expect(pdf.backgroundPages, isEmpty);
        expect((seen.last as OcrDone).nothingToDo, isTrue);
      },
    );

    test('the reader asks only for pages it has not had yet', () async {
      for (final (page, text) in [(1, 'One'), (2, 'Two'), (3, '')]) {
        await repository().save(
          'scan',
          RecognisedPage(
            page: page,
            lines: text.isEmpty
                ? const []
                : recognisedPageOf(
                    _words(text),
                    FakePdfDocument().pages[0],
                  ).lines,
          ),
          engine: 'fake',
          at: DateTime(2026),
        );
      }
      final pages = await repository().pagesExcept('scan', {2});
      expect([for (final p in pages) (p.page, p.text)], [(1, 'One'), (3, '')]);
      expect(await repository().pagesExcept('other', {}), isEmpty);
    });

    test(
      'Cancel stops after the page being read; starting again carries on',
      () async {
        ocr.hold = Completer();
        final running = job().start();
        await pumpEventQueue();
        expect(seen.last, isA<OcrRunning>());
        job().cancel();
        ocr.hold!.complete();
        ocr.hold = null;
        await running;

        final stopped = seen.last as OcrDone;
        expect(stopped.cancelled, isTrue);
        expect((stopped.read, stopped.left), (1, 4));
        expect(await repository().recognisedPages('scan'), {1});

        await job().start();
        expect(await repository().recognisedPages('scan'), {1, 2, 3, 4, 5});
        expect((seen.last as OcrDone).read, 4);
      },
    );

    test('a page that can\'t be read is counted, the rest are read', () async {
      ocr.failPages.addAll({2, 4});

      await job().start();

      final done = seen.last as OcrDone;
      expect((done.read, done.failed, done.gaveUp), (3, 2, false));
      expect(done.left, 2);
      expect(await repository().recognisedPages('scan'), {1, 3, 5});
    });

    test('a page PDFium can\'t check for text is still tried, and the job '
        'finishes', () async {
      pdf.textCheckFails = {3};

      await job().start();

      final done = seen.last as OcrDone;
      expect((done.read, done.failed), (5, 0));
      expect(await repository().recognisedPages('scan'), {1, 2, 3, 4, 5});
    });

    test('page after page failing: it gives up', () async {
      ocr.error = const OcrFailed('broken');

      await job().start();

      final done = seen.last as OcrDone;
      expect((done.read, done.failed, done.gaveUp), (0, 3, true));
      expect(done.left, 5);
      expect(ocr.asked, hasLength(OcrJob.giveUpAfter));
    });

    test('closing the reader stops it quietly', () async {
      ocr.hold = Completer();
      final running = job().start();
      await pumpEventQueue();
      container.dispose();
      ocr.hold!.complete();
      await running;
      expect(ocr.asked, hasLength(1));
    });
  });

  group('Recognise text is offered', () {
    late AppDatabase db;
    late FakePdfService pdf;

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      pdf = FakePdfService()..pagesWithText = {1, 3};
    });

    /// Shows whether it's offered on [page], with the job at [progress].
    Future<bool> offered(
      WidgetTester tester,
      OpenedDocument document,
      int page, {
      OcrProgress progress = const OcrIdle(),
      Set<int> read = const {},
      bool available = true,
    }) async {
      final repository = OcrRepository(db);
      for (final page in read) {
        await repository.save(
          'scan',
          RecognisedPage(page: page, lines: const []),
          engine: 'fake',
          at: DateTime(2026),
        );
      }
      late bool offer;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            pdfServiceProvider.overrideWithValue(pdf),
            ocrServiceProvider.overrideWithValue(FakeOcr(available: available)),
            ocrJobProvider(document)
                .overrideWith(() => _StandInJob(document, progress)),
          ],
          child: Consumer(
            builder: (context, ref, _) {
              offer = canRecogniseText(ref, document, page);
              return const SizedBox();
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      // Let the database's streams close.
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
      return offer;
    }

    tearDown(() => db.close());

    testWidgets('part typed: on a page without text', (tester) async {
      final mixed = _scan(hasTextLayer: true);
      expect(await offered(tester, mixed, 2), isTrue);
      expect(await offered(tester, mixed, 1), isFalse);
      expect(await offered(tester, mixed, 2, available: false), isFalse);
    });

    testWidgets('part typed: not on a page read already', (tester) async {
      final mixed = _scan(hasTextLayer: true);
      expect(await offered(tester, mixed, 2, read: {2}), isFalse);
      expect(await offered(tester, mixed, 4), isTrue);
    });

    testWidgets('a page that can\'t be checked: not offered', (tester) async {
      pdf.textCheckFails = {2};
      expect(await offered(tester, _scan(hasTextLayer: true), 2), isFalse);
    });

    testWidgets('after Cancel: on every page, while some are left', (
      tester,
    ) async {
      final mixed = _scan(hasTextLayer: true);
      const left = OcrIdle(left: 1);
      expect(await offered(tester, mixed, 1, progress: left), isTrue);
      const done = OcrIdle(left: 0);
      expect(await offered(tester, mixed, 2, progress: done), isFalse);
      expect(await offered(tester, _scan(), 2, progress: done), isFalse);
      const running = OcrRunning(0, 2);
      expect(await offered(tester, mixed, 2, progress: running), isFalse);
    });

    testWidgets('a scanned PDF: on any page until all are read', (
      tester,
    ) async {
      expect(await offered(tester, _scan(pages: 2), 1), isTrue);
      expect(await offered(tester, _scan(pages: 2), 1, read: {1, 2}), isFalse);
    });
  });

  test('pages with text are counted apart from blank ones', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final repository = OcrRepository(db);
    final lines = recognisedPageOf(
      _words('One'),
      FakePdfDocument().pages[0],
    ).lines;
    for (final (page, found) in [(1, lines), (2, const <OcrLine>[])]) {
      await repository.save(
        'scan',
        RecognisedPage(page: page, lines: found),
        engine: 'fake',
        at: DateTime(2026),
      );
    }
    expect(await repository.watchCount('scan').first, 2);
    expect(await repository.watchCount('scan', withText: true).first, 1);
  });

  test('what it says when it has finished', () {
    String say(OcrDone done) => ocrResultMessage(l10n, done);
    expect(
      say(const OcrDone(read: 12, withText: 12, failed: 0)),
      'Text recognised on 12 pages.',
    );
    expect(
      say(const OcrDone(read: 1, withText: 1, failed: 0)),
      'Text recognised on 1 page.',
    );
    expect(
      say(const OcrDone(read: 12, withText: 10, failed: 0)),
      'Text recognised on 10 of 12 pages. The others look blank.',
    );
    expect(
      say(const OcrDone(read: 3, withText: 2, failed: 0)),
      'Text recognised on 2 of 3 pages. The other looks blank.',
    );
    expect(
      say(const OcrDone(read: 3, withText: 0, failed: 0)),
      'No text found on these 3 pages.',
    );
    expect(
      say(const OcrDone(read: 5, withText: 5, failed: 2)),
      "Text recognised on 5 pages. 2 pages couldn't be read.",
    );
    expect(
      say(const OcrDone(read: 0, withText: 0, failed: 1)),
      "1 page couldn't be read.",
    );
    expect(
      say(const OcrDone(read: 4, withText: 4, failed: 0, cancelled: true)),
      'Stopped after 4 pages. Recognise text again to carry on.',
    );
    expect(
      say(const OcrDone(read: 0, withText: 0, failed: 3, gaveUp: true)),
      "Text recognition stopped: the pages couldn't be read.",
    );
    expect(
      say(const OcrDone(read: 0, withText: 0, failed: 0)),
      'Every page has text already.',
    );
  });

  testWidgets('the card shows the page being read, and Cancel stops it', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final settings = SettingsStore(await SharedPreferences.getInstance());
    final document = _scan(pages: 3);
    final job = _StandInJob(document);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsStoreProvider.overrideWithValue(settings),
          ocrJobProvider(document).overrideWith(() => job),
        ],
        child: MaterialApp(
          theme: buildTheme(AppStyle.expressive, Brightness.light),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Scaffold(body: OcrProgressCard(document: document)),
        ),
      ),
    );
    expect(find.byType(Card), findsNothing);

    job.show(const OcrRunning(0, 0));
    await tester.pump();
    expect(find.text('Getting ready to recognise text…'), findsOneWidget);
    expect(
      tester
          .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
          .value,
      isNull,
    );

    job.show(const OcrRunning(1, 4));
    await tester.pump();
    expect(find.text('Recognising text: page 2 of 4'), findsOneWidget);
    expect(
      tester
          .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
          .value,
      0.25,
    );
    final semantics = tester.ensureSemantics();
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    semantics.dispose();

    await tester.tap(find.text('Cancel'));
    expect(job.cancelled, isTrue);

    job.show(const OcrDone(read: 1, withText: 1, failed: 0, cancelled: true));
    await tester.pump();
    expect(find.byType(Card), findsNothing);
  });

  testWidgets('the card makes way while signing, filling in and drawing', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final settings = SettingsStore(await SharedPreferences.getInstance());
    final document = _scan(pages: 3);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsStoreProvider.overrideWithValue(settings),
          ocrJobProvider(
            document,
          ).overrideWith(() => _StandInJob(document, const OcrRunning(1, 4))),
        ],
        child: MaterialApp(
          theme: buildTheme(AppStyle.expressive, Brightness.light),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Scaffold(body: OcrProgressCard(document: document)),
        ),
      ),
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(OcrProgressCard)),
    );
    final signing = container.read(signingProvider(document).notifier);
    final forms = container.read(formFillingProvider(document).notifier);
    final reader = container.read(readerProvider(document).notifier);
    for (final (name, start, stop) in [
      ('signing', signing.startTyping, signing.stop),
      ('filling in', forms.start, forms.stop),
      (
        'drawing',
        () => reader.setDrawing(true),
        () => reader.setDrawing(false),
      ),
    ]) {
      expect(find.byType(Card), findsOneWidget, reason: 'before $name');
      start();
      await tester.pump();
      expect(find.byType(Card), findsNothing, reason: name);
      stop();
      await tester.pump();
    }
    expect(find.byType(Card), findsOneWidget);
  });
}

/// A job whose progress the test sets.
class _StandInJob extends OcrJob {
  _StandInJob(super.document, [this.first = const OcrIdle()]);

  final OcrProgress first;

  bool cancelled = false;

  @override
  OcrProgress build() => first;

  void show(OcrProgress progress) => state = progress;

  @override
  void cancel() => cancelled = true;
}
