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
import 'package:pagewick/core/storage/settings_store.dart';
import 'package:pagewick/core/util/logger.dart';
import 'package:pagewick/features/combine/combine_screen.dart';
import 'package:pagewick/features/library/library_repository.dart';
import 'package:pagewick/features/opening/open_document.dart';
import 'package:pagewick/features/opening/open_document_screen.dart';
import 'package:pagewick/l10n/app_localizations.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers.dart';

void main() {
  late Directory dir;
  late Directory storage;
  late FakePdfService pdf;
  late FakeDocumentSource source;
  late AppDatabase db;
  late SettingsStore settings;
  late bool closed;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    settings = SettingsStore(await SharedPreferences.getInstance());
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

  Future<void> pumpCombine(
    WidgetTester tester, {
    OpenedDocument? first,
    List<String> paths = const [],
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          pdfServiceProvider.overrideWithValue(pdf),
          documentSourceProvider.overrideWithValue(source),
          appStorageDirProvider.overrideWithValue(storage),
          settingsStoreProvider.overrideWithValue(settings),
          libraryRepositoryProvider.overrideWithValue(LibraryRepository(db)),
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
                      builder: (_) => CombineScreen(first: first, paths: paths),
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

  /// Opens Add PDFs and its Browse folders, Android's file picker.
  Future<void> browse(WidgetTester tester, String path) async {
    source.pickedFile = path;
    await tester.tap(find.text('Add PDFs'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Browse folders'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500)); // the sheet closes
  }

  /// Until what was picked has been copied and opened for real.
  Future<void> added(WidgetTester tester) async {
    await pumpUntil(
      tester,
      () => find.byType(CircularProgressIndicator).evaluate().isEmpty,
    );
    await tester.pumpAndSettle();
  }

  Future<void> add(WidgetTester tester, String path) async {
    await browse(tester, path);
    await added(tester);
  }

  /// The names listed, top to bottom.
  List<String> listed(WidgetTester tester) => [
    for (final row in tester.widgetList<CombineRow>(find.byType(CombineRow)))
      row.item.name,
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

    expect(find.text('Become pages 1 to 3'), findsOneWidget);
    expect(find.text('Become pages 4 to 6'), findsOneWidget);

    // Its name can be changed.
    await tester.tap(find.textContaining('Combined 20'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Holiday papers');
    await tester.pump();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('6 pages, in Documents/PageWick'), findsOneWidget);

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
    expect(name, 'Holiday papers.pdf');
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
          FakePdfDocument(pageCount: 3),
          pageCount: 3,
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

    await browse(tester, download('locked.pdf'));
    await pumpUntilFound(tester, find.text('Password needed'));
    await tester.enterText(find.byType(TextField), 'secret');
    await tester.tap(find.text('Open'));
    await added(tester);
    expect(find.text('2 PDFs, 6 pages'), findsOneWidget);

    await tester.tap(button('Combine'));
    await pumpUntilFound(tester, find.byType(OpenDocumentScreen));

    expect(pdf.combined.single, [
      PdfSource(book.path, password: 'secret'),
      PdfSource(p.join(copies().path, '1-locked.pdf'), password: 'secret'),
    ]);
  });

  testWidgets('adds the PDFs ticked, in that order, where they are', (
    tester,
  ) async {
    PdfFileInfo info(String name, int day) => PdfFileInfo(
      path: download(name),
      name: name,
      sizeBytes: 2048,
      modified: DateTime(2026, 12, day),
    );
    final [a, b, c] = [info('a.pdf', 3), info('b.pdf', 2), info('c.pdf', 1)];
    source.pdfsOnDevice = [a, b, c];
    await pumpCombine(tester);
    await tester.tap(find.text('Add PDFs'));
    await tester.pumpAndSettle();
    expect(enabled(tester, 'Add'), isFalse);

    await tester.tap(find.text('c.pdf'));
    await tester.enterText(find.byType(TextField), 'a');
    await tester.pumpAndSettle();
    expect(find.text('b.pdf'), findsNothing);
    await tester.tap(find.text('a.pdf'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add 2 PDFs'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await added(tester);

    expect(listed(tester), ['c.pdf', 'a.pdf']);
    await tester.tap(button('Combine'));
    await pumpUntilFound(tester, find.byType(OpenDocumentScreen));
    expect([for (final s in pdf.combined.single) s.path], [c.path, a.path]);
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

  group('started from PDFs selected in All PDFs, Back', () {
    Future<void> back(WidgetTester tester) async {
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    }

    Future<void> start(WidgetTester tester) async {
      await pumpCombine(tester, paths: [download('a.pdf'), download('b.pdf')]);
      await added(tester);
      expect(listed(tester), ['a.pdf', 'b.pdf']);
    }

    testWidgets('just goes back when nothing was changed', (tester) async {
      await start(tester);
      await back(tester);
      expect(closed, isTrue);
    });

    testWidgets('asks after one is removed', (tester) async {
      await start(tester);
      await tester.tap(find.byTooltip('Remove a.pdf'));
      await tester.pumpAndSettle();
      await back(tester);
      expect(find.text('Discard this list?'), findsOneWidget);
    });

    testWidgets('asks after one is moved', (tester) async {
      await start(tester);
      tester
          .widget<SliverReorderableList>(find.byType(SliverReorderableList))
          .onReorderItem!(0, 1);
      await tester.pumpAndSettle();
      expect(listed(tester), ['b.pdf', 'a.pdf']);
      await back(tester);
      expect(find.text('Discard this list?'), findsOneWidget);
    });

    testWidgets('asks after the new PDF is named', (tester) async {
      await start(tester);
      await tester.tap(find.textContaining('Combined 20'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Holiday papers');
      await tester.pump();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      await back(tester);
      expect(find.text('Discard this list?'), findsOneWidget);
    });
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

    await browse(tester, download('locked.pdf'));
    await pumpUntilFound(tester, find.text('Password needed'));
    await tester.tap(find.text('Cancel'));
    await added(tester);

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
