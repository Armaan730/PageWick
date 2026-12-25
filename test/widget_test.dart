import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pagewick/features/library/folder_browser.dart';
import 'package:pagewick/core/platform/document_source.dart';
import 'package:pagewick/core/storage/database.dart';
import 'package:pagewick/core/storage/tables.dart';
import 'package:pagewick/features/library/library_repository.dart';
import 'package:pagewick/features/opening/open_document_screen.dart';

import 'helpers.dart';

ThemeMode currentThemeMode(WidgetTester tester) =>
    tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode!;

void main() {
  group('opening', openingTests);
  group('recent', recentTests);
  group('all pdfs', allPdfsTests);

  group('theme', () {
    testWidgets('choosing Dark in settings applies and saves it', (
      tester,
    ) async {
      final prefs = await pumpApp(tester);
      expect(currentThemeMode(tester), ThemeMode.system);

      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Theme'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dark'));
      await tester.pumpAndSettle();

      expect(currentThemeMode(tester), ThemeMode.dark);
      expect(prefs.getString('themeMode'), 'dark');
    });

    testWidgets('keep-screen-on is on by default and can be turned off', (
      tester,
    ) async {
      final prefs = await pumpApp(tester);
      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();

      final toggle = find.widgetWithText(SwitchListTile, 'Keep the screen on');
      await tester.scrollUntilVisible(toggle, 100);
      await tester.ensureVisible(toggle);
      await tester.pumpAndSettle();
      expect(tester.widget<SwitchListTile>(toggle).value, isTrue);

      await tester.tap(toggle);
      await tester.pumpAndSettle();

      expect(tester.widget<SwitchListTile>(toggle).value, isFalse);
      expect(prefs.getBool('keepScreenOn'), isFalse);
    });

    testWidgets('a saved theme is used on the next launch', (tester) async {
      await pumpApp(
        tester,
        prefsValues: {'onboardingDone': true, 'themeMode': 'light'},
      );

      expect(currentThemeMode(tester), ThemeMode.light);
    });
  });

  group('onboarding', () {
    testWidgets('first launch without access asks for it', (tester) async {
      await pumpApp(
        tester,
        source: FakeDocumentSource(access: false),
        prefsValues: {},
      );

      expect(find.text('Let PageWick find your PDFs'), findsOneWidget);
    });

    testWidgets('"Not now" goes home and explains the missing access', (
      tester,
    ) async {
      final prefs = await pumpApp(
        tester,
        source: FakeDocumentSource(access: false),
        prefsValues: {},
      );

      await tester.tap(find.text('Not now'));
      await tester.pumpAndSettle();
      await openFoldersTab(tester);

      expect(find.text("PageWick can't see your folders"), findsOneWidget);
      expect(prefs.getBool('onboardingDone'), isTrue);
    });

    testWidgets('"Allow access" goes home and lists the folder', (
      tester,
    ) async {
      final source = FakeDocumentSource(access: false);
      await pumpApp(tester, source: source, prefsValues: {});

      await tester.tap(find.text('Allow access'));
      await tester.pumpAndSettle();
      await openFoldersTab(tester);

      expect(source.requests, 1);
      expect(find.text('book.pdf'), findsOneWidget);
    });

    testWidgets('is skipped when access was already granted', (tester) async {
      await pumpApp(tester, prefsValues: {});

      expect(find.text('Let PageWick find your PDFs'), findsNothing);
      expect(find.text('book.pdf'), findsOneWidget);
    });
  });

  group('folder browser', () {
    testWidgets('lists folders first, then PDFs with size and date', (
      tester,
    ) async {
      await pumpApp(tester);

      expect(
        tester.getTopLeft(find.text('Download')).dy,
        lessThan(tester.getTopLeft(find.text('book.pdf')).dy),
      );
      expect(find.text('1.5 KB, Nov 30, 2026'), findsOneWidget);
    });

    testWidgets('opens a folder on its own screen', (tester) async {
      await pumpApp(tester);

      await tester.tap(find.text('Download'));
      await tester.pumpAndSettle();

      expect(find.byType(FolderBrowserScreen), findsOneWidget);
    });

    testWidgets('"Allow access" on the no-access view requests it', (
      tester,
    ) async {
      final source = FakeDocumentSource(access: false);
      await pumpApp(tester, source: source);

      await tester.tap(find.text('Allow access'));
      await tester.pumpAndSettle();

      expect(source.requests, 1);
      expect(find.text('book.pdf'), findsOneWidget);
    });
  });
}

void openingTests() {
  testWidgets('a shared file that is not a PDF shows a clear error', (
    tester,
  ) async {
    final dir = Directory.systemTemp.createTempSync('pagewick_test');
    final text = File('${dir.path}/notes.pdf')..writeAsStringSync('hello');
    final source = FakeDocumentSource(resolvedPath: text.path);
    await pumpApp(tester, source: source);

    source.incoming.add(const IncomingFile(uri: 'content://files/1'));
    await pumpUntilFound(tester, find.text("This file isn't a PDF."));

    expect(find.text("Can't open this file"), findsOneWidget);
  });

  testWidgets('no space for a shared file is explained', (tester) async {
    await pumpApp(
      tester,
      source: FakeDocumentSource(
        initialFile: const IncomingFile(uri: 'content://gmail/1'),
        importError: const DocumentAccessException(
          DocumentAccessFailure.noSpace,
        ),
      ),
    );
    await pumpUntilFound(
      tester,
      find.textContaining("isn't enough free space"),
    );

    expect(find.textContaining("isn't enough free space"), findsOneWidget);
  });

  testWidgets('a wrong password asks again; Cancel goes back', (tester) async {
    final source = FakeDocumentSource(resolvedPath: tempPdf('locked.pdf').path);
    await pumpApp(
      tester,
      source: source,
      pdf: FakePdfService(password: 'xpdf123'),
    );

    source.incoming.add(
      const IncomingFile(uri: 'content://files/2', displayName: 'locked.pdf'),
    );
    await pumpUntilFound(tester, find.text('Password needed'));
    expect(
      find.text('"locked.pdf" is protected with a password.'),
      findsOneWidget,
    );

    await tester.enterText(find.byType(TextField), 'wrong');
    await tester.tap(find.text('Open'));
    await pumpUntilFound(
      tester,
      find.text("That password isn't right. Try again."),
    );

    await tester.tap(find.text('Cancel'));
    await pumpUntilGone(tester, find.text('Password needed'));
    await pumpUntilGone(tester, find.widgetWithText(AppBar, 'locked.pdf'));
    expect(find.text('Password needed'), findsNothing);
    expect(find.text('book.pdf'), findsOneWidget); // back on the home screen
  });

  testWidgets('a start-up file is taken only once', (tester) async {
    final source = FakeDocumentSource(
      initialFile: const IncomingFile(uri: 'content://gmail/1'),
      importError: const DocumentAccessException(DocumentAccessFailure.io),
    );
    await pumpApp(tester, source: source);

    expect(await source.takeInitialFile(), isNull);
  });
}

void recentTests() {
  Document doc({
    required String name,
    int lastPage = 1,
    int pages = 240,
    bool favourite = false,
  }) => Document(
    hash: name,
    path: '/missing/$name',
    sourceKind: SourceKind.path,
    displayName: name,
    sizeBytes: 1,
    mtime: DateTime(2026),
    pageCount: pages,
    isEncrypted: false,
    lastOpenedAt: DateTime(2026, 12, 1),
    lastPage: lastPage,
    isFavorite: favourite,
  );

  /// The full Recent list, behind See all on Home.
  Future<void> seeAllRecent(WidgetTester tester) async {
    await tester.tap(find.bySemanticsLabel('See all recent PDFs'));
    await tester.pumpAndSettle();
  }

  testWidgets('a missing file says so; Remove takes it off the list', (
    tester,
  ) async {
    final gone = doc(name: 'Gone.pdf');
    await pumpApp(
      tester,
      startOnFolders: false,
      recent: [gone],
      missingPaths: {gone.path},
    );
    await seeAllRecent(tester);

    expect(find.textContaining('File not found'), findsOneWidget);
    await tester.tap(find.text('Gone.pdf'));
    await tester.pumpAndSettle();
    expect(find.textContaining('is no longer at'), findsOneWidget);

    await tester.tap(find.text('Remove from Recent'));
    await tester.pumpAndSettle();
    expect(find.text('Gone.pdf'), findsNothing);
    expect(find.text('Removed from Recent'), findsOneWidget);
  });

  for (final (what, opened, label) in [
    ('in Recent', true, 'Remove from Recent and Favourites'),
    ('only in Favourites', false, 'Remove from Favourites'),
  ]) {
    testWidgets('a missing favourite $what: Remove takes it off both lists', (
      tester,
    ) async {
      final db = AppDatabase(NativeDatabase.memory());
      final gone = doc(name: 'Gone.pdf').copyWith(
        isFavorite: true,
        lastOpenedAt: opened ? Value(DateTime(2026, 12, 1)) : const Value(null),
      );
      await db.into(db.documents).insert(gone);
      await pumpApp(
        tester,
        db: db,
        startOnFolders: false,
        recent: [gone],
        missingPaths: {gone.path},
      );

      // Its card in Favourites on Home.
      await tester.tap(find.text('Favourites'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Gone').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();

      final row = (await LibraryRepository(db).findByHash(gone.hash))!;
      expect(row.isFavorite, isFalse);
      expect(row.lastOpenedAt, isNull);
    });
  }

  testWidgets('swiping an entry away removes it, and Undo brings it back', (
    tester,
  ) async {
    final db = AppDatabase(NativeDatabase.memory());
    final novel = doc(name: 'Novel.pdf');
    await db.into(db.documents).insert(novel);
    await pumpApp(tester, db: db, startOnFolders: false, recent: [novel]);
    await seeAllRecent(tester);

    await tester.drag(find.text('Novel.pdf'), const Offset(-600, 0));
    await tester.pumpAndSettle();
    expect(find.text('Novel.pdf'), findsNothing);
    expect(
      (await LibraryRepository(db).findByHash('Novel.pdf'))!.lastOpenedAt,
      isNull,
    );

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Novel.pdf'), findsOneWidget);
  });

  testWidgets('Locate re-links a moved file when it is the same file', (
    tester,
  ) async {
    final db = AppDatabase(NativeDatabase.memory());
    final moved = doc(name: 'Moved.pdf');
    await db.into(db.documents).insert(moved);
    await pumpApp(
      tester,
      db: db,
      startOnFolders: false,
      recent: [moved],
      missingPaths: {moved.path},
      // book.pdf in the folder browser is the same file, moved.
      hashFile: (path) async =>
          path.endsWith('book.pdf') ? moved.hash : 'something else',
    );
    await seeAllRecent(tester);

    await tester.tap(find.text('Moved.pdf'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Locate…'));
    await tester.pumpAndSettle();
    expect(find.text('Find "Moved.pdf"'), findsOneWidget);

    await tester.tap(find.text('book.pdf'));
    await tester.pump();
    await pumpUntil(
      tester,
      () => find.text('Find "Moved.pdf"').evaluate().isEmpty,
    );

    final row = (await LibraryRepository(db).findByHash(moved.hash))!;
    expect(row.path, '/storage/emulated/0/book.pdf');
  });

  testWidgets('Locate refuses a different file', (tester) async {
    final moved = doc(name: 'Moved.pdf');
    await pumpApp(
      tester,
      startOnFolders: false,
      recent: [moved],
      missingPaths: {moved.path},
      hashFile: (path) async => 'a different hash',
    );
    await seeAllRecent(tester);

    await tester.tap(find.text('Moved.pdf'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Locate…'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('book.pdf'));
    await tester.pumpAndSettle();

    expect(find.textContaining("That's a different file"), findsOneWidget);
  });

  testWidgets('Recent shows each document with its progress', (tester) async {
    await pumpApp(
      tester,
      startOnFolders: false,
      recent: [doc(name: 'Novel.pdf', lastPage: 12)],
    );
    await seeAllRecent(tester);

    expect(find.text('Novel.pdf'), findsOneWidget);
    expect(find.textContaining('Page 12 of 240'), findsOneWidget);
  });

  testWidgets('without favourites there are no section headings', (
    tester,
  ) async {
    await pumpApp(tester, startOnFolders: false, recent: [doc(name: 'A.pdf')]);
    await seeAllRecent(tester);

    expect(find.text('Favourites'), findsNothing);
    expect(find.text('Recently opened'), findsNothing);
    expect(find.byTooltip('Add to favourites'), findsOneWidget);
  });

  testWidgets('favourites come first, under their own heading', (tester) async {
    await pumpApp(
      tester,
      startOnFolders: false,
      recent: [
        doc(name: 'Cookbook.pdf', favourite: true),
        doc(name: 'Novel.pdf'),
      ],
    );
    await seeAllRecent(tester);

    final order = [
      'Favourites',
      'Cookbook.pdf',
      'Recently opened',
      'Novel.pdf',
    ].map((text) => tester.getTopLeft(find.text(text)).dy).toList();
    expect(order, [...order]..sort());
    expect(find.byTooltip('Remove from favourites'), findsOneWidget);
    // Favourites are unstarred, not swiped away.
    expect(
      find.ancestor(
        of: find.text('Cookbook.pdf'),
        matching: find.byType(Dismissible),
      ),
      findsNothing,
    );
  });

  testWidgets('the star saves a document as a favourite', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    final novel = doc(name: 'Novel.pdf');
    await db.into(db.documents).insert(novel);
    await pumpApp(tester, db: db, startOnFolders: false, recent: [novel]);
    await seeAllRecent(tester);

    await tester.tap(find.byTooltip('Add to favourites'));
    await pumpUntil(tester, () => false, attempts: 5);

    final row = await tester.runAsync(
      () => LibraryRepository(db).findByHash(novel.hash),
    );
    expect(row!.isFavorite, isTrue);
  });

  testWidgets('an empty Recent tab offers to browse folders', (tester) async {
    await pumpApp(tester, startOnFolders: false);

    expect(find.text('PDFs you open will appear here.'), findsOneWidget);
    await tester.tap(find.text('Browse folders'));
    await tester.pumpAndSettle();

    expect(find.text('book.pdf'), findsOneWidget); // the Folders tab
  });

  testWidgets('a cold start after a kill reopens the last document once', (
    tester,
  ) async {
    final db = AppDatabase(NativeDatabase.memory());
    final library = LibraryRepository(db);
    final missing = doc(name: 'Gone.pdf');
    await db.into(db.documents).insert(missing);
    await library.setReading(missing.hash);

    await pumpApp(tester, db: db, settle: false);
    await pumpUntilFound(tester, find.text("Can't open this file"));

    // It tried to reopen Gone.pdf, which no longer exists ...
    expect(find.textContaining("isn't there any more"), findsOneWidget);
    // ... and cleared the flag, so the next start won't try again.
    expect((await library.appState()).wasReading, isFalse);
  });

  testWidgets('a PDF opened from another app after a kill comes alone', (
    tester,
  ) async {
    final db = AppDatabase(NativeDatabase.memory());
    final library = LibraryRepository(db);
    final reading = doc(name: 'Novel.pdf');
    await db.into(db.documents).insert(reading);
    await library.setReading(reading.hash);

    await pumpApp(tester, db: db, source: _FileWaiting(), settle: false);
    await pumpUntilFound(tester, find.text("Can't open this file"));
    await pumpUntil(tester, () => false, attempts: 5);

    // The fake file can't be opened, but it's the one on screen.
    expect(find.text('Invoice.pdf'), findsOneWidget);
    expect(
      find.byType(OpenDocumentScreen, skipOffstage: false),
      findsOneWidget,
    );
    expect((await library.appState()).wasReading, isFalse);
  });
}

/// Android starts PageWick without a start-up file, and sends the PDF as soon
/// as PageWick listens for files.
class _FileWaiting extends FakeDocumentSource {
  @override
  Stream<IncomingFile> get incomingFiles => Stream.value(
    const IncomingFile(uri: 'content://mail/1', displayName: 'Invoice.pdf'),
  );
}

void allPdfsTests() {
  Future<void> openAllPdfs(
    WidgetTester tester,
    FakeDocumentSource source,
  ) async {
    await pumpApp(tester, source: source, startOnFolders: false);
    await tester.tap(find.byTooltip('All PDFs'));
    await tester.pumpAndSettle();
  }

  PdfFileInfo info(String name, int day) => PdfFileInfo(
    path: '/storage/emulated/0/Download/$name',
    name: name,
    sizeBytes: 2048,
    modified: DateTime(2026, 11, day),
  );

  testWidgets('lists every PDF, newest first, with its folder', (tester) async {
    final source = FakeDocumentSource()
      ..pdfsOnDevice = [info('old.pdf', 1), info('new.pdf', 20)];
    await openAllPdfs(tester, source);

    expect(
      tester.getTopLeft(find.text('new.pdf')).dy,
      lessThan(tester.getTopLeft(find.text('old.pdf')).dy),
    );
    expect(find.textContaining('Download, 2.0 KB'), findsNWidgets(2));
  });

  testWidgets('the search box filters by name', (tester) async {
    final source = FakeDocumentSource()
      ..pdfsOnDevice = [info('Invoice.pdf', 1), info('Novel.pdf', 2)];
    await openAllPdfs(tester, source);

    await tester.enterText(find.byType(TextField), 'nov');
    await tester.pumpAndSettle();

    expect(find.text('Novel.pdf'), findsOneWidget);
    expect(find.text('Invoice.pdf'), findsNothing);
  });

  testWidgets('without All files access it explains, like Folders', (
    tester,
  ) async {
    await openAllPdfs(tester, FakeDocumentSource(access: false));

    expect(find.text("PageWick can't see your folders"), findsOneWidget);
  });
}
