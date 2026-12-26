import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:drift/native.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:pagewick/app/parts/floating_dock.dart';
import 'package:pagewick/app/theme/app_theme.dart';
import 'package:pagewick/app/theme/tokens.dart';
import 'package:pagewick/core/pdf/pdf_service.dart';
import 'package:pagewick/core/saving/document_saver.dart';
import 'package:pagewick/core/storage/database.dart';
import 'package:pagewick/core/storage/settings_store.dart';
import 'package:pagewick/core/util/logger.dart';
import 'package:pagewick/features/compress/compare_box.dart';
import 'package:pagewick/features/compress/compress_screen.dart';
import 'package:pagewick/features/compress/compress_sizes.dart';
import 'package:pagewick/features/library/library_repository.dart';
import 'package:pagewick/features/opening/open_document.dart';
import 'package:pagewick/features/organise/organise_pages_screen.dart';
import 'package:pagewick/l10n/app_localizations.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers.dart';

void main() {
  late Directory dir;
  late File file;
  late FakePdfService pdf;
  late FakeDocumentSource source;
  late AppDatabase db;
  CompressResult? result;
  late bool closed;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('pagewick_compress');
    file = File(p.join(dir.path, 'Book.pdf'))..writeAsStringSync('%PDF v1');
    pdf = FakePdfService(pageCount: 12);
    source = FakeDocumentSource();
    db = AppDatabase(NativeDatabase.memory());
    result = null;
    closed = false;
  });
  tearDown(() async {
    await db.close();
    dir.deleteSync(recursive: true);
  });

  Future<void> openScreen(
    WidgetTester tester, {
    int pages = 12,
    String? password,
  }) async {
    final document = OpenedDocument(
      hash: 'old',
      path: file.path,
      displayName: 'Book.pdf',
      password: password,
      pdf: OpenedPdf(
        FakePdfDocument(pageCount: pages),
        pageCount: pages,
        isEncrypted: password != null,
        hasTextLayer: true,
      ),
    );
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsStoreProvider.overrideWithValue(SettingsStore(prefs)),
          pdfServiceProvider.overrideWithValue(pdf),
          loggerProvider.overrideWithValue(
            AppLogger(Directory(p.join(dir.path, 'logs'))),
          ),
          documentSaverProvider.overrideWithValue(
            DocumentSaver(
              pdf: pdf,
              library: LibraryRepository(db),
              source: source,
              hashFile: (path) async => File(path).readAsStringSync(),
              backupsDir: Directory(p.join(dir.path, 'backups')),
              workDir: Directory(p.join(dir.path, 'work')),
            ),
          ),
          pageThumbnailProvider.overrideWithValue(
            (document, page, rotation) => const SizedBox.expand(),
          ),
        ],
        child: MaterialApp(
          theme: buildTheme(AppStyle.expressive, Brightness.light),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  result = await Navigator.of(context).push<CompressResult>(
                    MaterialPageRoute(
                      builder: (_) => CompressScreen(document: document),
                    ),
                  );
                  closed = true;
                },
                child: const Text('compress'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('compress'));
    await tester.pump();
    await pumpUntil(
      tester,
      () => find.byType(CompressScreen).evaluate().isNotEmpty,
    );
    await pumpUntil(
      tester,
      () => find.byType(CircularProgressIndicator).evaluate().isEmpty,
    );
    await tester.pumpAndSettle();
  }

  Future<void> tapShown(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text));
    await tester.pumpAndSettle();
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  Future<void> save(WidgetTester tester) async {
    await tester.tap(find.text('Save smaller copy'));
    await tester.pump();
    await pumpUntil(tester, () => find.byType(DockProgress).evaluate().isEmpty);
    await tester.pumpAndSettle();
  }

  List<String> workFiles() => [
    for (final file in Directory(p.join(dir.path, 'work')).listSync())
      p.basename(file.path),
  ];

  test('names and limits', () {
    expect(smallerCopyName('Book.pdf'), 'Book (smaller).pdf');
    expect(sizeLabel(200000), '200 KB');
    expect(sizeLabel(1000000), '1 MB');
    expect(sizeLabel(1500000), '1.5 MB');
    expect(sizeLabel(999700), '1 MB');
    expect(sizeLabel(510900), '511 KB');

    // 1.1 MB at its smallest, 2 MB at its sharpest, 10.5 MB now.
    final shrinker = FakePdfShrinker();
    expect(shrinker.usualLimits.possible, [2000000, 5000000, 10000000]);
    expect(shrinker.usualLimits.tooSmall, 1000000);
    expect(shrinker.levelsUnder(1500000).first, balancedLevel);
    expect(shrinker.levelsUnder(1000000), isEmpty);
  });

  testWidgets('saves a balanced copy, and opens it', (tester) async {
    await openScreen(tester);
    expect(find.text('Book.pdf, 12 pages'), findsOneWidget);
    expect(find.text('Now 10.5 MB'), findsOneWidget);
    expect(find.text('About 1.5 MB'), findsOneWidget);

    await save(tester);
    expect(pdf.shrinker.writes, [balancedLevel]);
    expect(find.text('Smaller copy saved'), findsOneWidget);
    expect(
      find.text('It was 10.5 MB. The copy is 85% smaller.'),
      findsOneWidget,
    );
    expect(find.text('Book (smaller).pdf'), findsOneWidget);
    expect(file.readAsStringSync(), '%PDF v1');

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(
      result,
      isA<CompressOpenCopy>().having(
        (result) => p.basename(result.path),
        'the copy',
        'Book (smaller).pdf',
      ),
    );
    expect(pdf.shrinker.disposed, isTrue);
    expect(workFiles(), isEmpty);
  });

  testWidgets('another size is saved as chosen', (tester) async {
    await openScreen(tester);
    await tapShown(tester, 'Small');
    expect(find.text('About 1.1 MB'), findsOneWidget);
    await save(tester);
    expect(pdf.shrinker.writes, [smallLevel]);
  });

  testWidgets('a limit takes the sharpest that fits, and tries again', (
    tester,
  ) async {
    pdf.shrinker.off = 1.2; // comes out larger than guessed
    await openScreen(tester);
    await tapShown(tester, 'Fit a size limit');
    // It can't get there.
    expect(
      find.text('Under 1 MB, the pages would be too blurred to read.'),
      findsOneWidget,
    );
    await tester.tap(find.text('1 MB'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.text('Choose a size'), findsOneWidget);

    await tester.tap(find.widgetWithText(ChoiceChip, '2 MB'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Keep it under 2 MB'));
    await tester.pumpAndSettle();
    expect(find.text('Under 2 MB'), findsOneWidget);
    await save(tester);
    expect(pdf.shrinker.writes, [sharpLevel, balancedLevel]);
    expect(find.text('Smaller copy saved'), findsOneWidget);
  });

  testWidgets('a limit of any size', (tester) async {
    pdf.shrinker.off = 1.2;
    await openScreen(tester);
    await tapShown(tester, 'Fit a size limit');
    await tester.tap(find.text('Other…'));
    await tester.pumpAndSettle();
    Future<void> type(String text) async {
      await tester.enterText(find.byType(TextField), text);
      await tester.pumpAndSettle();
    }

    TextButton ok() =>
        tester.widget(find.widgetWithText(TextButton, 'OK').last);
    await type('one');
    expect(find.text('Type a number, like 1.5.'), findsOneWidget);
    await type('0.5');
    expect(find.textContaining('The least is about 1.1 MB.'), findsOneWidget);
    await type('50');
    expect(find.text('The PDF is already smaller than that.'), findsOneWidget);
    expect(ok().onPressed, isNull);
    await type('1,2');
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Keep it under 1.2 MB'));
    await tester.pumpAndSettle();

    // The one that should have fitted didn't.
    await save(tester);
    expect(pdf.shrinker.writes, [smallLevel]);
    expect(find.textContaining("Couldn't get it under 1.2 MB"), findsOneWidget);
    expect(find.text('Save smaller copy'), findsOneWidget);
    expect(workFiles(), isEmpty);
  });

  testWidgets('Back waits while saving; Cancel stops it', (tester) async {
    final gate = pdf.shrinker.gate = Completer();
    await openScreen(tester);
    await tester.tap(find.text('Save smaller copy'));
    await pumpUntil(
      tester,
      () => find.text('Image 1 of 4').evaluate().isNotEmpty,
    );
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(closed, isFalse);

    await tester.tap(find.text('Cancel'));
    await tester.pump();
    gate.complete();
    await pumpUntil(tester, () => find.byType(DockProgress).evaluate().isEmpty);
    await tester.pumpAndSettle();
    expect(find.text('Save smaller copy'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
    expect(workFiles(), isEmpty);
  });

  testWidgets('sizes that hardly help are off', (tester) async {
    pdf.shrinker.sizeAtDpi = (dpi) => dpi > 120 ? 10 << 20 : 5 << 20;
    await openScreen(tester);
    expect(find.text('Hardly smaller than now'), findsNWidgets(2));
    await tapShown(tester, 'Sharp');
    expect(find.text('About 5.2 MB'), findsOneWidget);
    await save(tester);
    expect(pdf.shrinker.writes, [smallLevel]);
  });

  testWidgets('says that the copy of a locked PDF is open', (tester) async {
    await openScreen(tester, password: 'secret');
    expect(
      find.textContaining("The copy won't ask for a password."),
      findsOneWidget,
    );
  });

  testWidgets('a small PDF: take out pages instead', (tester) async {
    pdf.shrinker.hasImages = false;
    await openScreen(tester);
    expect(find.text('This PDF is already small'), findsOneWidget);
    expect(pdf.shrinker.disposed, isTrue);
    await tester.tap(find.text('Extract pages'));
    await tester.pumpAndSettle();
    expect(result, isA<CompressExtractPages>());
  });

  testWidgets('a small PDF of one page has none to take out', (tester) async {
    pdf.shrinker.hasImages = false;
    await openScreen(tester, pages: 1);
    expect(find.text('This PDF is already small'), findsOneWidget);
    expect(find.text('Extract pages'), findsNothing);
  });

  testWidgets('says why a PDF is refused, or broken', (tester) async {
    pdf.shrinkError = const ChangingNotAllowed();
    await openScreen(tester);
    expect(find.text("This PDF can't be compressed"), findsOneWidget);
    await tester.pumpWidget(const SizedBox());

    pdf.shrinkError = const PdfDamaged('broken');
    await openScreen(tester);
    expect(find.text("Couldn't read this PDF"), findsOneWidget);
  });

  testWidgets('the piece now is left of the line, the smaller one right', (
    tester,
  ) async {
    img.Image plain(int width, int height, img.Color colour) =>
        img.Image(width: width, height: height)..clear(colour);
    final red = img.ColorRgb8(255, 0, 0), blue = img.ColorRgb8(0, 0, 255);
    final white = img.ColorRgb8(255, 255, 255);
    // The image lies on its side: its left is the page's top. Only its
    // bottom half is shown, which is blue.
    final before = img.fillRect(
      plain(80, 160, white),
      x1: 0,
      y1: 0,
      x2: 39,
      y2: 159,
      color: red,
    );
    final after = img.fillRect(
      plain(40, 160, white),
      x1: 0,
      y1: 80,
      x2: 39,
      y2: 159,
      color: blue,
    );
    final key = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(AppStyle.expressive, Brightness.light),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Center(
          child: RepaintBoundary(
            key: key,
            child: SizedBox(
              width: 200,
              height: 100,
              child: CompareBox(
                level: smallLevel,
                sample: ShrinkSample(
                  before: img.encodeJpg(before),
                  after: {smallLevel: img.encodeJpg(after)},
                  piece: const Rect.fromLTRB(0, 0.5, 1, 1),
                  quarterTurns: 1,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    Future<String> at(int x, int y) async {
      final colour = await tester.runAsync(() async {
        final boundary =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image = await boundary.toImage();
        final bytes = await image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        );
        image.dispose();
        final i = (y * 200 + x) * 4;
        return [for (var c = 0; c < 3; c++) bytes!.getUint8(i + c) > 127];
      });
      return switch (colour) {
        [true, false, false] => 'red',
        [false, false, true] => 'blue',
        [true, true, true] => 'white',
        _ => '$colour',
      };
    }

    for (var i = 0; i < 50 && await at(160, 50) != 'blue'; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
    expect(await at(40, 20), 'red');
    expect(await at(40, 80), 'white');
    expect(await at(160, 20), 'blue');

    // Dragged most of the way right, and moved back by TalkBack.
    await tester.dragFrom(
      tester.getCenter(find.byType(CompareBox)) + const Offset(0, 30),
      const Offset(80, 0),
    );
    await tester.pump();
    expect(await at(160, 20), 'red');
    final box = tester.getSemantics(find.byType(CompareBox));
    expect(box.value, '90%');
    box.owner!.performAction(box.id, SemanticsAction.decrease);
    await tester.pump();
    expect(tester.getSemantics(find.byType(CompareBox)).value, '80%');
  });
}
