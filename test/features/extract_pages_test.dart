import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pagewick/app/parts/floating_dock.dart';
import 'package:pagewick/app/theme/app_theme.dart';
import 'package:pagewick/app/theme/tokens.dart';
import 'package:pagewick/core/pdf/pdf_service.dart';
import 'package:pagewick/core/saving/document_saver.dart';
import 'package:pagewick/core/storage/database.dart';
import 'package:pagewick/core/util/logger.dart';
import 'package:pagewick/features/library/library_repository.dart';
import 'package:pagewick/features/opening/open_document.dart';
import 'package:pagewick/features/organise/organise_pages_screen.dart';
import 'package:pagewick/features/split/extract_pages_screen.dart';
import 'package:pagewick/features/split/picked_pages.dart';
import 'package:pagewick/features/tools/page_tile.dart';
import 'package:pagewick/l10n/app_localizations.dart';
import 'package:path/path.dart' as p;

import '../helpers.dart';

void main() {
  late Directory dir;
  late File file;
  late FakePdfService pdf;
  late FakeDocumentSource source;
  late AppDatabase db;
  List<String>? result;
  late bool closed;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('pagewick_extract');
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

  OpenedDocument book({int pages = 12, String? password}) => OpenedDocument(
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

  Future<void> pumpExtract(
    WidgetTester tester, {
    OpenedDocument? opened,
  }) async {
    final document = opened ?? book();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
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
          // No PDFium here: each page is a blank box.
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
                  result = await Navigator.of(context).push<List<String>>(
                    MaterialPageRoute(
                      builder: (_) => ExtractPagesScreen(document: document),
                    ),
                  );
                  closed = true;
                },
                child: const Text('extract'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('extract'));
    await tester.pumpAndSettle();
  }

  /// The one button at the bottom.
  Finder save() => find.descendant(
    of: find.byType(MainButton),
    matching: find.byWidgetPredicate((widget) => widget is ButtonStyleButton),
  );

  bool canSave(WidgetTester tester) =>
      tester.widget<ButtonStyleButton>(save()).onPressed != null;

  Future<void> type(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField), text);
    await tester.pumpAndSettle();
  }

  Future<void> tapSave(WidgetTester tester) async {
    await tester.tap(save());
    await pumpUntil(tester, () => closed);
    await tester.pumpAndSettle();
  }

  Finder tile(int page) => find.byWidgetPredicate(
    (widget) => widget is PageTile<int> && widget.number == page,
  );

  /// The pages ticked in the grid, of those on screen.
  List<int> selected(WidgetTester tester) => [
    for (final tile in tester.widgetList<PageTile<int>>(
      find.byType(PageTile<int>),
    ))
      if (tile.selected) tile.number,
  ];

  String typed(WidgetTester tester) =>
      tester.widget<TextField>(find.byType(TextField)).controller!.text;

  test('tapped pages join in order, or last when the order is the user\'s', () {
    expect(togglePage(const [], 4), [4]);
    expect(togglePage(const [1, 5], 3), [1, 3, 5]);
    expect(togglePage(const [1, 3, 5], 3), [1, 5]);
    expect(togglePage(const [5, 1], 3), [5, 1, 3]);
    expect(addPagesBetween(const [2], 2, 5), [2, 3, 4, 5]);
    expect(addPagesBetween(const [6], 6, 4), [4, 5, 6]);
    expect(addPagesBetween(const [5, 1], 1, 3), [5, 1, 2, 3]);
  });

  testWidgets('a tap takes a page, holding takes every page up to it', (
    tester,
  ) async {
    await pumpExtract(tester);
    expect(find.text('Book.pdf, 12 pages'), findsOneWidget);
    expect(find.text('Extract'), findsOneWidget);
    expect(canSave(tester), isFalse);

    await tester.tap(tile(2));
    await tester.pumpAndSettle();
    expect(typed(tester), '2');
    expect(canSave(tester), isTrue);

    await tester.longPress(tile(5));
    await tester.pumpAndSettle();
    expect(typed(tester), '2-5');
    expect(selected(tester), [2, 3, 4, 5]);

    await tester.tap(tile(4));
    await tester.pumpAndSettle();
    expect(typed(tester), '2-3, 5');
    expect(find.text('Extract 3 pages'), findsOneWidget);
  });

  testWidgets('a tap keeps the pages when what\'s typed is half done', (
    tester,
  ) async {
    await pumpExtract(tester);
    await type(tester, '2, 3');
    await type(tester, '2, 3-');
    expect(canSave(tester), isFalse);

    await tester.tap(tile(5));
    await tester.pumpAndSettle();
    expect(typed(tester), '2-3, 5');
    expect(canSave(tester), isTrue);

    await type(tester, '');
    expect(selected(tester), isEmpty);
  });

  testWidgets('the pages in each PDF step up and down', (tester) async {
    await pumpExtract(tester);
    await tester.tap(find.text('Every few pages'));
    await tester.pumpAndSettle();
    expect(find.text('Pages 1-10'), findsOneWidget);
    expect(find.text('Pages 11-12'), findsOneWidget);

    await tester.tap(find.byTooltip('Fewer pages'));
    await tester.pumpAndSettle();
    expect(typed(tester), '9');
    await tester.tap(find.byTooltip('More pages'));
    await tester.tap(find.byTooltip('More pages'));
    await tester.pumpAndSettle();
    expect(find.text('Pages 1-11'), findsOneWidget);
    expect(find.text('Page 12'), findsOneWidget);

    await type(tester, '12');
    await tester.tap(find.byTooltip('More pages'));
    await tester.pumpAndSettle();
    expect(typed(tester), '12', reason: 'no more than the PDF has');
  });

  testWidgets('extracts the pages typed, in that order', (tester) async {
    await pumpExtract(tester);
    expect(canSave(tester), isFalse);

    await type(tester, '1-3, 7');
    expect(
      find.text('Book (pages 1-3, 7).pdf\n4 pages, in Documents/PageWick'),
      findsOneWidget,
    );
    expect(selected(tester), [1, 2, 3, 7], reason: 'the grid follows');
    await tapSave(tester);

    expect(pdf.arranged.single.$1, const [
      ArrangedPage(1),
      ArrangedPage(2),
      ArrangedPage(3),
      ArrangedPage(7),
    ]);
    expect(source.documents.keys, ['Book (pages 1-3, 7).pdf']);
    expect(result, [
      '/storage/emulated/0/Documents/PageWick/Book (pages 1-3, 7).pdf',
    ]);
    expect(file.readAsStringSync(), '%PDF v1', reason: 'left as it was');
  });

  testWidgets('says what it can\'t read', (tester) async {
    await pumpExtract(tester);

    await type(tester, '1 to 3');
    expect(find.textContaining('separated by commas'), findsOneWidget);
    expect(canSave(tester), isFalse);

    await type(tester, '2, 13');
    expect(find.text('Pages go from 1 to 12.'), findsOneWidget);
    expect(canSave(tester), isFalse);

    await type(tester, '2');
    expect(find.text('Pages go from 1 to 12.'), findsNothing);
    expect(canSave(tester), isTrue);
  });

  testWidgets('splits every few pages', (tester) async {
    await pumpExtract(tester);
    await tester.tap(find.text('Every few pages'));
    await tester.pumpAndSettle();

    // Ten pages each to start with, for a document this long.
    expect(find.text('Split into 2'), findsOneWidget);
    await type(tester, '0');
    expect(find.text('Type a whole number, 1 or more.'), findsOneWidget);
    expect(canSave(tester), isFalse);
    await type(tester, '5');
    expect(find.text('Split into 3'), findsOneWidget);
    await tapSave(tester);

    expect([for (final call in pdf.arranged) call.$1.length], [5, 5, 2]);
    expect(source.documents.keys, [
      'Book (pages 1-5).pdf',
      'Book (pages 6-10).pdf',
      'Book (pages 11-12).pdf',
    ]);
    expect(result, hasLength(3));
  });

  testWidgets('splits by the ranges typed', (tester) async {
    await pumpExtract(tester);
    await tester.tap(find.text('By ranges'));
    await tester.pumpAndSettle();

    await type(tester, '1-4; 12');
    expect(find.text('Split into 2'), findsOneWidget);
    await tapSave(tester);

    expect(source.documents.keys, [
      'Book (pages 1-4).pdf',
      'Book (page 12).pdf',
    ]);
  });

  testWidgets('a short document splits a page each', (tester) async {
    pdf = FakePdfService(pageCount: 3);
    await pumpExtract(tester, opened: book(pages: 3));
    await tester.tap(find.text('Every few pages'));
    await tester.pumpAndSettle();

    expect(find.text('Split into 3'), findsOneWidget);
  });

  testWidgets('a protected document passes on its password', (tester) async {
    pdf = FakePdfService(password: 'secret', pageCount: 12);
    await pumpExtract(tester, opened: book(password: 'secret'));

    await type(tester, '5');
    await tapSave(tester);

    expect(pdf.arranged.single.$2, 'secret');
    expect(source.documents.keys, ['Book (page 5).pdf']);
  });

  testWidgets('a failed save says so and stays open', (tester) async {
    await pumpExtract(tester);
    pdf.arrangeError = const FileSystemException('write');

    await type(tester, '1-2');
    await tester.tap(save());
    await pumpUntilFound(tester, find.text("Couldn't save the pages."));

    expect(closed, isFalse);
    expect(source.documents, isEmpty);
    expect(canSave(tester), isTrue);
  });
}
