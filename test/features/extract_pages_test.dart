import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pagewick/app/theme/app_theme.dart';
import 'package:pagewick/app/theme/tokens.dart';
import 'package:pagewick/core/pdf/pdf_service.dart';
import 'package:pagewick/core/saving/document_saver.dart';
import 'package:pagewick/core/storage/database.dart';
import 'package:pagewick/core/util/logger.dart';
import 'package:pagewick/features/library/library_repository.dart';
import 'package:pagewick/features/opening/open_document.dart';
import 'package:pagewick/features/split/extract_pages_screen.dart';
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
        ],
        child: MaterialApp(
          theme: buildTheme(AppStyle.blotter, Brightness.light),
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

  Finder save() => find.ancestor(
    of: find.text('Save to Documents'),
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

  testWidgets('extracts the pages typed, in that order', (tester) async {
    await pumpExtract(tester);
    expect(canSave(tester), isFalse);

    await type(tester, '1-3, 7');
    expect(find.text('Makes a PDF with 4 pages.'), findsOneWidget);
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
    await tester.tap(find.text('Split'));
    await tester.pumpAndSettle();

    // Ten pages each to start with, for a document this long.
    expect(find.text('Makes 2 PDFs.'), findsOneWidget);
    await type(tester, '0');
    expect(find.text('Type a whole number, 1 or more.'), findsOneWidget);
    expect(canSave(tester), isFalse);
    await type(tester, '5');
    expect(find.text('Makes 3 PDFs.'), findsOneWidget);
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
    await tester.tap(find.text('Split'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('By ranges'));
    await tester.pumpAndSettle();

    await type(tester, '1-4; 12');
    expect(find.text('Makes 2 PDFs.'), findsOneWidget);
    await tapSave(tester);

    expect(source.documents.keys, [
      'Book (pages 1-4).pdf',
      'Book (page 12).pdf',
    ]);
  });

  testWidgets('a short document splits a page each', (tester) async {
    pdf = FakePdfService(pageCount: 3);
    await pumpExtract(tester, opened: book(pages: 3));
    await tester.tap(find.text('Split'));
    await tester.pumpAndSettle();

    expect(find.text('Makes 3 PDFs.'), findsOneWidget);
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
