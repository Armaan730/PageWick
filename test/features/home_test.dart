import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pagewick/core/platform/document_source.dart';
import 'package:pagewick/core/storage/database.dart';
import 'package:pagewick/core/storage/tables.dart';
import 'package:pagewick/features/library/home_cards.dart';
import 'package:pagewick/features/library/library_repository.dart';

import '../helpers.dart';

Document _doc(
  String name, {
  int day = 1,
  int lastPage = 1,
  int pages = 212,
  bool favourite = false,
  bool? hasText,
}) => Document(
  hash: name,
  path: '/storage/emulated/0/Download/$name',
  sourceKind: SourceKind.path,
  displayName: name,
  sizeBytes: 1,
  mtime: DateTime(2026),
  pageCount: pages,
  isEncrypted: false,
  hasTextLayer: hasText,
  lastOpenedAt: DateTime(2026, 12, day),
  lastPage: lastPage,
  isFavorite: favourite,
);

PdfFileInfo _file(String name) => PdfFileInfo(
  path: '/storage/emulated/0/Download/$name',
  name: name,
  sizeBytes: 2048,
  modified: DateTime(2026, 11, 20),
);

/// A phone's screen, at [textScale].
void _phone(WidgetTester tester, {double textScale = 1}) {
  tester.view.devicePixelRatio = 2.625;
  tester.view.physicalSize = const Size(411, 914) * 2.625;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

Future<void> _tapTool(WidgetTester tester, String name) async {
  await tester.ensureVisible(find.text(name));
  await tester.pumpAndSettle();
  await tester.tap(find.text(name));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Home opens first: Continue reading for the newest PDF', (
    tester,
  ) async {
    _phone(tester);
    await pumpApp(
      tester,
      startOnFolders: false,
      recent: [
        _doc('Old notes.pdf', day: 1),
        _doc('Novel.pdf', day: 5, lastPage: 48),
      ],
    );

    expect(find.text('Continue reading'), findsOneWidget);
    expect(find.text('Page 48'), findsOneWidget);
    expect(find.text('of 212'), findsOneWidget);
    expect(
      find.bySemanticsLabel('Continue reading Novel.pdf, page 48 of 212'),
      findsOneWidget,
    );
    // Cards leave ".pdf" off.
    expect(find.text('Old notes'), findsOneWidget);
    expect(find.text('Old notes.pdf'), findsNothing);
    // Home has no New PDF button: Tools has the same.
    expect(find.byTooltip('New PDF'), findsNothing);
    expect(find.text('Scan with camera'), findsNothing); // no Play services
    expect(find.text('Photos to PDF'), findsOneWidget);
  });

  testWidgets('sliding the row narrows Continue reading to a card', (
    tester,
  ) async {
    _phone(tester);
    await pumpApp(
      tester,
      startOnFolders: false,
      recent: [for (var i = 1; i <= 6; i++) _doc('Book $i.pdf', day: i)],
    );
    expect(tester.getSize(find.byType(ContinueCard)).width, 224);

    await tester.drag(find.byType(ContinueCard), const Offset(-150, 0));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(ContinueCard)).width, 88);

    // Let go less than half way back: it settles shrunk; more, open.
    await tester.drag(find.byType(ContinueCard), const Offset(50, 0));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(ContinueCard)).width, 88);
    await tester.drag(find.byType(ContinueCard), const Offset(100, 0));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(ContinueCard)).width, 224);
  });

  testWidgets('at large text Continue reading is an ordinary card', (
    tester,
  ) async {
    _phone(tester, textScale: 1.5);
    await pumpApp(
      tester,
      startOnFolders: false,
      recent: [_doc('Novel.pdf', lastPage: 48)],
    );

    expect(find.byType(ContinueCard), findsNothing);
    expect(find.text('Page 48 of 212'), findsOneWidget);
  });

  testWidgets('a missing file gives Continue reading to the next PDF', (
    tester,
  ) async {
    _phone(tester);
    final gone = _doc('Gone.pdf', day: 5);
    await pumpApp(
      tester,
      startOnFolders: false,
      recent: [gone, _doc('Novel.pdf', day: 4)],
      missingPaths: {gone.path},
    );

    expect(
      find.bySemanticsLabel(RegExp('^Continue reading Novel.pdf')),
      findsOneWidget,
    );
    expect(find.text('File not found'), findsOneWidget);
  });

  testWidgets('holding a card removes it from Recent, with Undo', (
    tester,
  ) async {
    _phone(tester);
    final db = AppDatabase(NativeDatabase.memory());
    final novel = _doc('Novel.pdf', day: 2);
    final old = _doc('Old.pdf');
    await db.into(db.documents).insert(novel);
    await db.into(db.documents).insert(old);
    await pumpApp(tester, db: db, startOnFolders: false, recent: [novel, old]);

    await tester.longPress(find.text('Old'));
    await tester.pumpAndSettle();
    expect(find.text('Add to favourites'), findsOneWidget);
    await tester.tap(find.text('Remove from Recent'));
    await tester.pumpAndSettle();

    expect(find.text('Old'), findsNothing);
    expect(find.text('Removed from Recent'), findsOneWidget);
    expect(
      (await LibraryRepository(db).findByHash('Old.pdf'))!.lastOpenedAt,
      isNull,
    );
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Old'), findsOneWidget);
  });

  testWidgets('a favourite taken out of Recent comes back when opened '
      'again', (tester) async {
    _phone(tester);
    final novel = _doc('Novel.pdf', day: 2);
    final old = _doc('Old.pdf', favourite: true);
    final recent = StreamController<List<Document>>();
    addTearDown(recent.close);
    recent.add([novel, old]);
    await pumpApp(tester, startOnFolders: false, recentStream: recent.stream);
    // In Recent and in Favourites.
    expect(find.text('Old'), findsNWidgets(2));

    await tester.longPress(find.text('Old').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove from Recent'));
    await tester.pumpAndSettle();
    expect(find.text('Old'), findsOneWidget, reason: 'still a favourite');

    // The removal arrives (a favourite stays in the list), then it's opened.
    recent.add([novel, old.copyWith(lastOpenedAt: const Value(null))]);
    await tester.pumpAndSettle();
    expect(find.text('Old'), findsOneWidget);
    recent.add([
      old.copyWith(lastOpenedAt: Value(DateTime(2026, 12, 9))),
      novel,
    ]);
    await tester.pumpAndSettle();
    expect(find.text('Old'), findsNWidgets(2), reason: 'back in Recent');
  });

  testWidgets('Favourites shows only once a PDF is starred', (tester) async {
    _phone(tester);
    await pumpApp(tester, startOnFolders: false, recent: [_doc('Novel.pdf')]);
    expect(find.text('Favourites'), findsNothing);
  });

  testWidgets('a row of short names leaves no empty line under it', (
    tester,
  ) async {
    _phone(tester);
    await pumpApp(
      tester,
      startOnFolders: false,
      recent: [_doc('Cookbook.pdf', favourite: true)],
    );

    // Favourites, below Continue reading.
    final row = find.byType(CustomScrollView).last;
    final card = find.byType(DocumentCard).last;
    expect(
      tester.getSize(row).height - tester.getSize(card).height,
      lessThan(4),
    );
  });

  testWidgets('a long name gets its second line', (tester) async {
    _phone(tester);
    await pumpApp(
      tester,
      startOnFolders: false,
      recent: [
        _doc(
          'A field guide to the birds of the eastern seaboard.pdf',
          favourite: true,
        ),
      ],
    );

    final row = find.byType(CustomScrollView).last;
    final card = find.byType(DocumentCard).last;
    expect(
      tester.getSize(row).height,
      greaterThanOrEqualTo(tester.getSize(card).height),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Favourites lists starred PDFs; See all opens the list', (
    tester,
  ) async {
    _phone(tester);
    await pumpApp(
      tester,
      startOnFolders: false,
      recent: [
        _doc('Novel.pdf', day: 3),
        _doc('Cookbook.pdf', favourite: true),
      ],
    );
    expect(find.text('Favourites'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('See all favourites'));
    await tester.pumpAndSettle();
    expect(find.text('Cookbook.pdf'), findsOneWidget);
    expect(find.text('Novel.pdf'), findsNothing);
  });

  testWidgets('the arrow hides Favourites, and it stays hidden', (
    tester,
  ) async {
    _phone(tester);
    final prefs = await pumpApp(
      tester,
      startOnFolders: false,
      recent: [_doc('Novel.pdf', day: 3), _doc('Cake', favourite: true)],
    );
    expect(find.byType(DocumentCard), findsWidgets);

    // In Recent and in Favourites.
    expect(find.text('Cake'), findsNWidgets(2));
    await tester.tap(find.byTooltip('Hide favourites'));
    await tester.pumpAndSettle();
    expect(find.text('Favourites'), findsOneWidget);
    expect(find.text('Cake'), findsOneWidget);
    expect(prefs.getBool('homeFavouritesFolded'), isTrue);

    await tester.tap(find.byTooltip('Show favourites'));
    await tester.pumpAndSettle();
    expect(find.text('Cake'), findsNWidgets(2));
    expect(prefs.getBool('homeFavouritesFolded'), isFalse);
  });

  testWidgets('Favourites starts hidden if it was hidden before', (
    tester,
  ) async {
    _phone(tester);
    await pumpApp(
      tester,
      startOnFolders: false,
      recent: [_doc('Cake', favourite: true)],
      prefsValues: {'onboardingDone': true, 'homeFavouritesFolded': true},
    );

    expect(find.byTooltip('Show favourites'), findsOneWidget);
    // Only in Recent, as Continue reading.
    expect(find.byType(DocumentCard), findsNothing);
  });

  testWidgets('before the first PDF: a welcome and Browse folders', (
    tester,
  ) async {
    _phone(tester);
    await pumpApp(tester, startOnFolders: false);

    expect(find.text('Welcome to your PDF library'), findsOneWidget);
    expect(find.bySemanticsLabel('See all recent PDFs'), findsNothing);
    await tester.tap(find.text('Browse folders'));
    await tester.pumpAndSettle();
    expect(find.text('book.pdf'), findsOneWidget); // the Folders tab
  });

  testWidgets('after the first PDF it says how many PDFs there are', (
    tester,
  ) async {
    _phone(tester);
    await pumpApp(
      tester,
      startOnFolders: false,
      source: FakeDocumentSource()
        ..pdfsOnDevice = [_file('a.pdf'), _file('b.pdf')],
      recent: [_doc('Novel.pdf')],
    );

    expect(find.text('2 PDFs on this phone'), findsOneWidget);
    await tester.tap(find.text('Folders'));
    await tester.pumpAndSettle();
    expect(find.text('2 PDFs on this phone'), findsNothing);
  });

  testWidgets('Search goes to All PDFs with the search box ready', (
    tester,
  ) async {
    _phone(tester);
    await pumpApp(tester, startOnFolders: false);

    await tester.tap(find.byTooltip('Search'));
    await tester.pumpAndSettle();

    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.focusNode!.hasFocus, isTrue);
    expect(find.byTooltip('New PDF'), findsOneWidget);
  });

  testWidgets('Recognise text lists only scanned PDFs', (tester) async {
    _phone(tester);
    await pumpApp(
      tester,
      startOnFolders: false,
      recent: [
        _doc('Scan 1.pdf', day: 2, hasText: false),
        _doc('Book.pdf', hasText: true),
      ],
    );

    await _tapTool(tester, 'Recognise text');
    expect(find.textContaining('Choose a scanned PDF'), findsOneWidget);
    expect(find.text('Scan 1.pdf'), findsOneWidget);
    expect(find.text('Book.pdf'), findsNothing);
    expect(find.text('Browse folders'), findsOneWidget);
  });

  testWidgets('Recognise text without scanned PDFs offers the scanner', (
    tester,
  ) async {
    _phone(tester);
    await pumpApp(
      tester,
      startOnFolders: false,
      scanner: FakeScanner(available: true),
      recent: [_doc('Book.pdf', hasText: true)],
    );

    await _tapTool(tester, 'Recognise text');
    expect(find.textContaining('No scanned PDFs yet.'), findsOneWidget);
    // In the sheet, as well as on Home's first tool.
    expect(find.text('Scan with camera'), findsNWidgets(2));
  });

  testWidgets('Print asks for a PDF from Recent first', (tester) async {
    _phone(tester);
    await pumpApp(
      tester,
      startOnFolders: false,
      recent: [_doc('Novel.pdf', lastPage: 48)],
    );

    await _tapTool(tester, 'Print');
    expect(find.text('Choose a PDF.'), findsOneWidget);
    expect(find.text('Novel.pdf'), findsOneWidget);
    expect(find.text('Page 48 of 212'), findsOneWidget);

    await tester.tap(find.text('Browse folders').last);
    await tester.pumpAndSettle();
    expect(find.text('book.pdf'), findsOneWidget); // the folder picker
  });
}
