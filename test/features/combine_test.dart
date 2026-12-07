import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pagewick/app/theme/app_theme.dart';
import 'package:pagewick/app/theme/tokens.dart';
import 'package:pagewick/core/pdf/pdf_service.dart';
import 'package:pagewick/core/platform/document_source.dart';
import 'package:pagewick/core/saving/document_saver.dart';
import 'package:pagewick/core/storage/app_storage.dart';
import 'package:pagewick/core/storage/database.dart';
import 'package:pagewick/core/util/logger.dart';
import 'package:pagewick/features/combine/combine_screen.dart';
import 'package:pagewick/features/library/library_repository.dart';
import 'package:pagewick/features/opening/open_document.dart';
import 'package:pagewick/features/opening/open_document_screen.dart';
import 'package:pagewick/l10n/app_localizations.dart';
import 'package:path/path.dart' as p;

import '../helpers.dart';

void main() {
  late Directory dir;
  late Directory storage;
  late FakePdfService pdf;
  late FakeDocumentSource source;
  late AppDatabase db;
  late bool closed;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('pagewick_combine');
    storage = Directory(p.join(dir.path, 'storage'))..createSync();
    pdf = FakePdfService(pageCount: 3);
    source = FakeDocumentSource();
    db = AppDatabase(NativeDatabase.memory());
    closed = false;
  });
  tearDown(() async {
    await db.close();
    dir.deleteSync(recursive: true);
  });

  /// A PDF in "Downloads" for the picker to return.
  String download(String name) {
    final file = File(p.join(dir.path, name))..writeAsStringSync('%PDF $name');
    return file.path;
  }

  Directory copies() => Directory(p.join(storage.path, 'combine'));

  Future<void> pumpCombine(WidgetTester tester, {OpenedDocument? first}) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          pdfServiceProvider.overrideWithValue(pdf),
          documentSourceProvider.overrideWithValue(source),
          appStorageDirProvider.overrideWithValue(storage),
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
          // Opening the result goes no further than its first screen here.
          openDocumentProvider.overrideWithValue(
            OpenDocumentUseCase(
              source: source,
              pdf: FakePdfService(damaged: true),
              library: LibraryRepository(db),
              hashFile: (path) async => 'hash-of-$path',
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
                  await Navigator.of(context).push<void>(
                    MaterialPageRoute(
                      builder: (_) => CombineScreen(first: first),
                    ),
                  );
                  closed = true;
                },
                child: const Text('combine'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('combine'));
    await tester.pumpAndSettle();
  }

  Finder button(String label) => find.ancestor(
    of: find.text(label),
    matching: find.byWidgetPredicate((widget) => widget is ButtonStyleButton),
  );

  bool enabled(WidgetTester tester, String label) =>
      tester.widget<ButtonStyleButton>(button(label)).onPressed != null;

  Future<void> add(WidgetTester tester, String path) async {
    source.pickedFile = path;
    await tester.tap(button('Add PDF'));
    await tester.pump(); // now busy: copying and opening for real
    await pumpUntil(tester, () => enabled(tester, 'Add PDF'));
    await tester.pumpAndSettle();
  }

  /// The names listed, top to bottom.
  List<String> listed(WidgetTester tester) => [
    for (final tile in tester.widgetList<ListTile>(find.byType(ListTile)))
      (tile.title! as Text).data!,
  ];

  testWidgets('adds PDFs, then combines them into one and opens it', (
    tester,
  ) async {
    await pumpCombine(tester);
    expect(find.textContaining('Add the PDFs to combine'), findsOneWidget);
    expect(enabled(tester, 'Combine'), isFalse);

    await add(tester, download('a.pdf'));
    expect(source.pickedMimeTypes, ['application/pdf']);
    expect(enabled(tester, 'Combine'), isFalse, reason: 'needs two');
    await add(tester, download('b.pdf'));
    expect(listed(tester), ['a.pdf', 'b.pdf']);
    expect(find.text('2 PDFs, 6 pages'), findsOneWidget);
    expect(find.text("The combined PDF won't have a password."), findsNothing);

    await tester.tap(button('Combine'));
    await pumpUntilFound(tester, find.byType(OpenDocumentScreen));

    // Combined from PageWick's own copies of the picks.
    final sources = pdf.combined.single;
    expect(
      [for (final s in sources) p.basename(s.path)],
      ['1-a.pdf', '2-b.pdf'],
    );
    expect(sources.every((s) => p.isWithin(copies().path, s.path)), isTrue);
    final name = source.documents.keys.single;
    expect(name, startsWith('Combined '));
    final request = tester
        .widget<OpenDocumentScreen>(find.byType(OpenDocumentScreen))
        .request;
    expect(
      request,
      isA<OpenPath>().having((r) => r.path, 'path', endsWith('/$name')),
    );
    await tester.pump(const Duration(seconds: 1)); // the page transition
    expect(find.text('Combine PDFs'), findsNothing, reason: 'replaced');
  });

  testWidgets('starts with the open document and keeps every password', (
    tester,
  ) async {
    pdf = FakePdfService(password: 'secret', pageCount: 3);
    final book = File(p.join(dir.path, 'Book.pdf'))..writeAsStringSync('%PDF');
    await pumpCombine(
      tester,
      first: OpenedDocument(
        hash: 'old',
        path: book.path,
        displayName: 'Book.pdf',
        password: 'secret',
        pdf: OpenedPdf(
          FakePdfDocument(pageCount: 4),
          pageCount: 4,
          isEncrypted: true,
          hasTextLayer: true,
        ),
      ),
    );
    expect(listed(tester), ['Book.pdf']);
    expect(
      find.text("The combined PDF won't have a password."),
      findsOneWidget,
    );

    source.pickedFile = download('locked.pdf');
    await tester.tap(button('Add PDF'));
    await pumpUntilFound(tester, find.text('Password needed'));
    await tester.enterText(find.byType(TextField), 'secret');
    await tester.tap(find.text('Open'));
    await tester.pump();
    await pumpUntil(tester, () => enabled(tester, 'Add PDF'));
    await tester.pumpAndSettle();
    expect(find.text('2 PDFs, 7 pages'), findsOneWidget);

    await tester.tap(button('Combine'));
    await pumpUntilFound(tester, find.byType(OpenDocumentScreen));

    expect(pdf.combined.single, [
      PdfSource(book.path, password: 'secret'),
      PdfSource(p.join(copies().path, '1-locked.pdf'), password: 'secret'),
    ]);
  });

  testWidgets('drags a PDF to another place in the list', (tester) async {
    await pumpCombine(tester);
    await add(tester, download('a.pdf'));
    await add(tester, download('b.pdf'));
    await add(tester, download('c.pdf'));

    final handle = find.byTooltip('Drag to reorder');
    final gesture = await tester.startGesture(tester.getCenter(handle.last));
    // The handle starts a drag at once, no hold needed.
    await tester.pump(const Duration(milliseconds: 50));
    final rowHeight =
        tester.getCenter(handle.at(1)).dy - tester.getCenter(handle.at(0)).dy;
    for (var i = 0; i < 10; i++) {
      await gesture.moveBy(Offset(0, -rowHeight * 2.2 / 10));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await gesture.up();
    await tester.pumpAndSettle();

    expect(listed(tester), ['c.pdf', 'a.pdf', 'b.pdf']);
  });

  testWidgets('removes a PDF; Back asks first and deletes the copies', (
    tester,
  ) async {
    await pumpCombine(tester);
    await add(tester, download('a.pdf'));
    await add(tester, download('b.pdf'));
    expect(copies().listSync(), hasLength(2));

    await tester.tap(find.byTooltip('Remove a.pdf'));
    await tester.pumpAndSettle();
    expect(listed(tester), ['b.pdf']);
    expect(enabled(tester, 'Combine'), isFalse);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Discard this list?'), findsOneWidget);
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(closed, isTrue);
    // dispose deletes them without waiting.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    expect(copies().listSync(), isEmpty);
    expect(pdf.combined, isEmpty);
  });

  testWidgets('Back with nothing added just goes back', (tester) async {
    await pumpCombine(tester);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(closed, isTrue);
  });

  testWidgets('a PDF that won\'t open isn\'t added', (tester) async {
    await pumpCombine(tester);
    pdf.damaged = true;
    await add(tester, download('broken.pdf'));

    expect(find.text("Couldn't open that PDF."), findsOneWidget);
    expect(listed(tester), isEmpty);
  });

  testWidgets('cancelling the password adds nothing', (tester) async {
    pdf = FakePdfService(password: 'secret');
    await pumpCombine(tester);

    source.pickedFile = download('locked.pdf');
    await tester.tap(button('Add PDF'));
    await pumpUntilFound(tester, find.text('Password needed'));
    await tester.tap(find.text('Cancel'));
    await tester.pump();
    await pumpUntil(tester, () => enabled(tester, 'Add PDF'));
    await tester.pumpAndSettle();

    expect(listed(tester), isEmpty);
    expect(find.text("Couldn't open that PDF."), findsNothing);
  });

  testWidgets('a failed combine says so and keeps the list', (tester) async {
    await pumpCombine(tester);
    await add(tester, download('a.pdf'));
    await add(tester, download('b.pdf'));
    pdf.arrangeError = const FileSystemException('write');

    await tester.tap(button('Combine'));
    await pumpUntilFound(tester, find.text("Couldn't combine the PDFs."));

    expect(listed(tester), ['a.pdf', 'b.pdf']);
    expect(enabled(tester, 'Combine'), isTrue);
    expect(source.documents, isEmpty);
  });
}
