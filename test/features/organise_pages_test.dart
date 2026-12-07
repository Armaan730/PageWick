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
      hash: 'old',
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
          theme: buildTheme(AppStyle.blotter, Brightness.light),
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

  bool enabled(WidgetTester tester, String label) =>
      tester.widget<ButtonStyleButton>(button(label)).onPressed != null;

  Future<void> select(WidgetTester tester, String page) async {
    await tester.tap(find.text(page));
    await tester.pumpAndSettle();
  }

  Future<void> tool(WidgetTester tester, String tooltip) async {
    await tester.tap(find.byTooltip(tooltip));
    await tester.pumpAndSettle();
  }

  testWidgets('shows every page; nothing to save until something changes', (
    tester,
  ) async {
    await pumpOrganise(tester);

    expect(find.text('Organise pages'), findsOneWidget);
    expect(find.text('3 pages'), findsOneWidget);
    expect(pages(tester), ['p1', 'p2', 'p3']);
    expect(enabled(tester, 'Save'), isFalse);
    expect(enabled(tester, 'Save as copy'), isFalse);
  });

  testWidgets('moves, duplicates and deletes pages, with Undo', (tester) async {
    await pumpOrganise(tester);

    await select(tester, 'p1');
    expect(find.text('Page 1'), findsOneWidget);
    await tool(tester, 'Move later');
    expect(pages(tester), ['p2', 'p1', 'p3']);
    await tool(tester, 'Duplicate');
    expect(pages(tester), ['p2', 'p1', 'p1', 'p3']);
    await tool(tester, 'Delete');
    expect(pages(tester), ['p2', 'p1', 'p3']);
    expect(find.text('Page deleted'), findsOneWidget);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(pages(tester), ['p2', 'p1', 'p1', 'p3']);
    expect(enabled(tester, 'Save'), isTrue);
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
    final delete = tester.widget<IconButton>(
      find.widgetWithIcon(IconButton, Icons.delete_outline),
    );
    expect(delete.onPressed, isNull);
  });

  testWidgets('Save writes the new order over the file', (tester) async {
    await pumpOrganise(tester);

    await select(tester, 'p3');
    await tool(tester, 'Rotate');
    await tool(tester, 'Move earlier');
    await tool(tester, 'Done');
    await tester.tap(button('Save'));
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
    await tester.tap(button('Save as copy'));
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
    await tool(tester, 'Move later');
    await tool(tester, 'Done');
    await tester.tap(button('Save'));
    await pumpUntilFound(tester, find.textContaining("can't change files"));

    expect(closed, isFalse);
    expect(pages(tester), ['p2', 'p1', 'p3']);
    expect(file.readAsStringSync(), '%PDF v1');
    expect(enabled(tester, 'Save'), isTrue);
  });

  testWidgets('Back asks before throwing changes away', (tester) async {
    await pumpOrganise(tester);
    await select(tester, 'p1');
    await tool(tester, 'Move later');

    // First Back lets go of the page, the second asks.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Page 1'), findsNothing);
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
