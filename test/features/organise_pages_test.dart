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
import 'package:pagewick/l10n/app_localizations.dart';
import 'package:path/path.dart' as p;

import '../helpers.dart';

void main() {
  late Directory dir;
  late File file;
  late FakePdfService pdf;
  late FakeDocumentSource source;
  late AppDatabase db;
  late OpenedDocument document;
  OrganiseResult? result;
  late bool closed;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('pagewick_organise');
    file = File(p.join(dir.path, 'Book.pdf'))..writeAsStringSync('%PDF v1');
    pdf = FakePdfService(pageCount: 3);
    source = FakeDocumentSource();
    db = AppDatabase(NativeDatabase.memory());
    document = OpenedDocument(
      hash: '%PDF v1',
      path: file.path,
      displayName: 'Book.pdf',
      pdf: OpenedPdf(
        FakePdfDocument(),
        pageCount: 3,
        isEncrypted: false,
        hasTextLayer: true,
      ),
    );
    result = null;
    closed = false;
  });
  tearDown(() async {
    await db.close();
    dir.deleteSync(recursive: true);
  });

  Future<void> pumpOrganise(
    WidgetTester tester, {
    OpenedDocument? opened,
  }) async {
    final logs = Directory(p.join(dir.path, 'logs'));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          pdfServiceProvider.overrideWithValue(pdf),
          loggerProvider.overrideWithValue(AppLogger(logs)),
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
          // No PDFium here: each page is a numbered box.
          pageThumbnailProvider.overrideWithValue(
            (document, page, rotation) =>
                ColoredBox(color: Colors.white, child: Text('p$page')),
          ),
        ],
        child: MaterialApp(
          theme: buildTheme(AppStyle.expressive, Brightness.light),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  result = await Navigator.of(context).push<OrganiseResult>(
                    MaterialPageRoute(
                      builder: (_) =>
                          OrganisePagesScreen(document: opened ?? document),
                    ),
                  );
                  closed = true;
                },
                child: const Text('organise'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('organise'));
    await tester.pumpAndSettle();
  }

  /// The pages in the grid, by the original page each one shows.
  List<String> pages(WidgetTester tester) => [
    for (final text in tester.widgetList<Text>(
      find.textContaining(RegExp(r'^p\d+$')),
    ))
      text.data!,
  ];

  Finder button(String label) => find.ancestor(
    of: find.text(label),
    matching: find.byWidgetPredicate((widget) => widget is ButtonStyleButton),
  );

  bool canSave(WidgetTester tester) =>
      tester.widget<MainButton>(find.byType(MainButton)).onPressed != null;

  /// Save, then which way.
  Future<void> save(WidgetTester tester, {bool copy = false}) async {
    await tester.tap(find.byType(MainButton));
    await tester.pumpAndSettle();
    await tester.tap(
      find.widgetWithText(ListTile, copy ? 'Save as copy' : 'Save'),
    );
  }

  Future<void> select(WidgetTester tester, String page) async {
    await tester.tap(find.text(page));
    await tester.pumpAndSettle();
  }

  /// Taps a tool on the dock, by its name.
  Future<void> tool(WidgetTester tester, String label) async {
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  Future<void> tip(WidgetTester tester, String tooltip) async {
    await tester.tap(find.byTooltip(tooltip));
    await tester.pumpAndSettle();
  }

  /// Moves the selected pages after page [page].
  Future<void> moveAfter(WidgetTester tester, int page) async {
    await tool(tester, 'Move');
    await tester.enterText(find.byType(TextField), '$page');
    await tester.pumpAndSettle();
    await tester.tap(button('Move').last); // the sheet's, not the dock's
    await tester.pumpAndSettle();
  }

  testWidgets('shows every page; nothing to save until something changes', (
    tester,
  ) async {
    await pumpOrganise(tester);

    expect(find.text('Organise pages'), findsOneWidget);
    expect(find.text('Book.pdf, 3 pages'), findsOneWidget);
    expect(pages(tester), ['p1', 'p2', 'p3']);
    expect(canSave(tester), isFalse);
  });

  testWidgets('moves, duplicates and deletes pages, with Undo and Redo', (
    tester,
  ) async {
    await pumpOrganise(tester);

    await select(tester, 'p1');
    expect(find.text('1 selected'), findsOneWidget);
    await moveAfter(tester, 2);
    expect(pages(tester), ['p2', 'p1', 'p3']);
    expect(find.text('3 pages: 1 moved'), findsOneWidget);
    expect(find.textContaining('was 1', findRichText: true), findsOneWidget);

    await select(tester, 'p1');
    await tool(tester, 'Duplicate');
    expect(pages(tester), ['p2', 'p1', 'p1', 'p3']);
    await select(tester, 'p3');
    await tool(tester, 'Delete');
    expect(pages(tester), ['p2', 'p1', 'p1']);
    expect(
      find.text('3 pages: 1 deleted, 1 moved, 1 duplicated'),
      findsOneWidget,
    );

    await tip(tester, 'Undo');
    expect(pages(tester), ['p2', 'p1', 'p1', 'p3']);
    await tip(tester, 'Undo');
    await tip(tester, 'Undo');
    expect(pages(tester), ['p1', 'p2', 'p3']);
    expect(canSave(tester), isFalse);

    await tip(tester, 'Redo');
    expect(pages(tester), ['p2', 'p1', 'p3']);
    expect(canSave(tester), isTrue);
  });

  testWidgets('several pages at once, to the start and the end', (
    tester,
  ) async {
    await pumpOrganise(tester);

    await select(tester, 'p2');
    await select(tester, 'p3');
    expect(find.text('2 selected'), findsOneWidget);
    await tool(tester, 'Rotate');
    // Still selected, to turn again.
    expect(find.text('2 selected'), findsOneWidget);
    await tool(tester, 'Move');
    expect(find.text('Move 2 pages'), findsOneWidget);
    await tool(tester, 'To the start');
    expect(pages(tester), ['p2', 'p3', 'p1']);
    // Page 1 was pushed along; only the two were moved.
    expect(find.text('3 pages: 2 rotated, 2 moved'), findsOneWidget);

    await select(tester, 'p2');
    await tool(tester, 'Move');
    await tool(tester, 'To the end');
    expect(pages(tester), ['p3', 'p1', 'p2']);
  });

  testWidgets('Move only goes after a page that exists', (tester) async {
    await pumpOrganise(tester);
    await select(tester, 'p1');
    await tool(tester, 'Move');
    final go = button('Move').last; // the sheet's
    bool ready() => tester.widget<ButtonStyleButton>(go).onPressed != null;
    expect(ready(), isFalse);
    await tester.enterText(find.byType(TextField), '4');
    await tester.pumpAndSettle();
    expect(ready(), isFalse);
    expect(find.text('Pages go from 1 to 3.'), findsWidgets);
    await tester.enterText(find.byType(TextField), '3');
    await tester.pumpAndSettle();
    expect(ready(), isTrue);
  });

  testWidgets('dragging a page takes the selected ones along, as one step', (
    tester,
  ) async {
    await pumpOrganise(tester);
    await select(tester, 'p2');
    await select(tester, 'p3');

    final gesture = await tester.startGesture(
      tester.getCenter(find.text('p3')),
    );
    await tester.pump(const Duration(milliseconds: 600));
    await gesture.moveTo(tester.getCenter(find.text('p1')));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();
    expect(pages(tester), ['p2', 'p3', 'p1']);

    await tip(tester, 'Undo');
    expect(pages(tester), ['p1', 'p2', 'p3']);
    expect(
      tester
          .widget<IconButton>(find.widgetWithIcon(IconButton, Icons.undo))
          .onPressed,
      isNull,
    );
  });

  testWidgets('the last page can\'t be deleted', (tester) async {
    pdf = FakePdfService(pageCount: 1);
    await pumpOrganise(
      tester,
      opened: OpenedDocument(
        hash: 'old',
        path: file.path,
        displayName: 'Book.pdf',
        pdf: OpenedPdf(
          FakePdfDocument(pageCount: 1),
          pageCount: 1,
          isEncrypted: false,
          hasTextLayer: true,
        ),
      ),
    );

    await select(tester, 'p1');
    await tool(tester, 'Delete');
    expect(find.text('A PDF needs at least one page.'), findsOneWidget);
    expect(pages(tester), ['p1']);
  });

  testWidgets('Save writes the new order over the file', (tester) async {
    await pumpOrganise(tester);

    await select(tester, 'p3');
    await tool(tester, 'Rotate');
    await moveAfter(tester, 1);
    await save(tester);
    await pumpUntil(tester, () => closed);
    await tester.pumpAndSettle();

    expect(pdf.arranged.single.$1, const [
      ArrangedPage(1),
      ArrangedPage(3, quarterTurns: 1),
      ArrangedPage(2),
    ]);
    expect(result, isA<OrganiseSaved>());
    expect(result!.path, file.path);
    expect(file.readAsStringSync(), startsWith('%PDF-1.7 arranged'));
    expect((result! as OrganiseSaved).hash, file.readAsStringSync());
  });

  testWidgets('Save as copy leaves the file and passes on the password', (
    tester,
  ) async {
    pdf = FakePdfService(password: 'secret', pageCount: 3);
    await pumpOrganise(
      tester,
      opened: OpenedDocument(
        hash: 'old',
        path: file.path,
        displayName: 'Book.pdf',
        password: 'secret',
        pdf: OpenedPdf(
          FakePdfDocument(),
          pageCount: 3,
          isEncrypted: true,
          hasTextLayer: true,
        ),
      ),
    );

    await select(tester, 'p2');
    await tool(tester, 'Delete');
    await save(tester, copy: true);
    await pumpUntil(tester, () => closed);
    await tester.pumpAndSettle();

    expect(pdf.arranged.single.$2, 'secret');
    expect(result, isA<OrganiseCopied>());
    expect(result!.path, endsWith('/Book (edited).pdf'));
    expect(source.documents.keys, ['Book (edited).pdf']);
    expect(file.readAsStringSync(), '%PDF v1');
  });

  testWidgets('a failed save says so and keeps the changes', (tester) async {
    await pumpOrganise(tester);
    pdf.arrangeError = const FileSystemException(
      'open',
      '',
      OSError('Permission denied', 13),
    );

    await select(tester, 'p1');
    await moveAfter(tester, 2);
    await save(tester);
    await pumpUntilFound(tester, find.textContaining("can't change files"));

    expect(closed, isFalse);
    expect(pages(tester), ['p2', 'p1', 'p3']);
    expect(file.readAsStringSync(), '%PDF v1');
    expect(canSave(tester), isTrue);
  });

  testWidgets('a PDF changed since it was opened is left alone', (
    tester,
  ) async {
    await pumpOrganise(tester);
    await select(tester, 'p2');
    await tool(tester, 'Delete');
    file.writeAsStringSync('%PDF from another app');

    await save(tester);
    await pumpUntilFound(
      tester,
      find.textContaining('was changed after you opened it'),
    );

    expect(closed, isFalse);
    expect(file.readAsStringSync(), '%PDF from another app');
  });

  testWidgets('Back asks before throwing changes away', (tester) async {
    await pumpOrganise(tester);
    await select(tester, 'p1');
    await moveAfter(tester, 2);
    await select(tester, 'p1');

    // First Back lets go of the page, the second asks.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('1 selected'), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Discard changes?'), findsOneWidget);

    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(closed, isTrue);
    expect(result, isNull);
    expect(pdf.arranged, isEmpty);
  });
}
