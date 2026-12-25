import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pagewick/core/pdf/pdf_service.dart';
import 'package:pagewick/core/platform/document_source.dart';
import 'package:pagewick/core/storage/database.dart';
import 'package:pagewick/core/storage/tables.dart';
import 'package:pagewick/features/library/library_repository.dart';
import 'package:pagewick/features/library/pdf_grid.dart';
import 'package:pagewick/features/library/pdf_thumbnails.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers.dart';

const _folder = '/storage/emulated/0/Download';

PdfFileInfo _file(
  String name, {
  int day = 1,
  int size = 2048,
  String folder = _folder,
}) => PdfFileInfo(
  path: '$folder/$name',
  name: name,
  sizeBytes: size,
  modified: DateTime(2026, 11, day),
);

Document _row(
  String name, {
  int size = 2048,
  int? pages = 212,
  int lastPage = 48,
  bool favourite = false,
}) => Document(
  hash: 'h-$name',
  path: '$_folder/$name',
  sourceKind: SourceKind.path,
  displayName: name,
  sizeBytes: size,
  mtime: DateTime(2026, 11),
  pageCount: pages,
  isEncrypted: false,
  lastOpenedAt: pages == null ? null : DateTime(2026, 12, 1),
  lastPage: lastPage,
  isFavorite: favourite,
);

/// Draws a picture for every file it opens, and can hold the first one
/// back to see what's asked for meanwhile.
class _DrawingPdf extends FakePdfService {
  _DrawingPdf({super.password});

  final opened = <String>[];
  Completer<void>? gate;

  @override
  Future<OpenedPdf> open(String path, PdfPasswordProvider askPassword) async {
    opened.add(path);
    final waitFor = gate;
    if (waitFor != null) await waitFor.future;
    return super.open(path, askPassword);
  }

  @override
  Future<Uint8List?> renderThumbnailPng(
    PdfDocument document, {
    int width = 160,
  }) async => Uint8List.fromList([137, 80, 78, 71]);
}

void main() {
  group('first pages of PDFs never opened', () {
    late Directory storage;
    setUp(() => storage = Directory.systemTemp.createTempSync('pw_thumbs'));
    tearDown(() => storage.deleteSync(recursive: true));

    test('drawn once, then found on disk', () async {
      final pdf = _DrawingPdf();
      final first = PdfThumbnails(appStorage: storage, pdf: pdf);
      final path = await first.request(_file('a.pdf'));
      expect(path, isNotNull);
      expect(File(path!).existsSync(), isTrue);
      expect(first.known(_file('a.pdf')), path);

      // Another launch: kept from last time.
      final again = PdfThumbnails(appStorage: storage, pdf: pdf);
      expect(await again.request(_file('a.pdf')), path);
      expect(pdf.opened, hasLength(1));

      // Changed since: drawn again.
      expect(await again.request(_file('a.pdf', size: 9)), isNot(path));
      expect(pdf.opened, hasLength(2));
    });

    test('the rows asked for last are drawn first', () async {
      final pdf = _DrawingPdf()..gate = Completer();
      final thumbnails = PdfThumbnails(appStorage: storage, pdf: pdf);
      final all = [
        for (final name in ['a.pdf', 'b.pdf', 'c.pdf'])
          thumbnails.request(_file(name)),
      ];
      await Future<void>.delayed(Duration.zero);
      pdf.gate!.complete();
      await Future.wait(all);
      expect(pdf.opened, [
        '$_folder/a.pdf',
        '$_folder/c.pdf',
        '$_folder/b.pdf',
      ]);
    });

    test('a row scrolled away before its turn is not drawn', () async {
      final pdf = _DrawingPdf()..gate = Completer();
      final thumbnails = PdfThumbnails(appStorage: storage, pdf: pdf);
      final a = thumbnails.request(_file('a.pdf'));
      final b = thumbnails.request(_file('b.pdf'));
      await Future<void>.delayed(Duration.zero);
      thumbnails.cancel(_file('b.pdf'));
      expect(await b, isNull);
      pdf.gate!.complete();
      await a;
      expect(pdf.opened, ['$_folder/a.pdf']);
    });

    test('a locked PDF keeps the icon and is not tried again', () async {
      final pdf = _DrawingPdf(password: 'secret');
      final thumbnails = PdfThumbnails(appStorage: storage, pdf: pdf);
      expect(await thumbnails.request(_file('locked.pdf')), isNull);
      final again = PdfThumbnails(appStorage: storage, pdf: pdf);
      expect(await again.request(_file('locked.pdf')), isNull);
      expect(pdf.opened, hasLength(1));
    });

    test('pictures of PDFs that are gone are deleted', () async {
      final thumbnails = PdfThumbnails(appStorage: storage, pdf: _DrawingPdf());
      final kept = await thumbnails.request(_file('kept.pdf'));
      final gone = await thumbnails.request(_file('gone.pdf'));
      await thumbnails.prune([_file('kept.pdf')]);
      expect(File(kept!).existsSync(), isTrue);
      expect(File(gone!).existsSync(), isFalse);
    });
  });

  group('All PDFs', () {
    Future<SharedPreferences> open(
      WidgetTester tester, {
      required List<PdfFileInfo> files,
      List<Document> library = const [],
      Map<String, Object> prefs = const {},
      AppDatabase? db,
      Future<String> Function(String path)? hashFile,
    }) async {
      final prefsOut = await pumpApp(
        tester,
        source: FakeDocumentSource()..pdfsOnDevice = files,
        startOnFolders: false,
        recent: library,
        db: db,
        hashFile: hashFile,
        prefsValues: {'onboardingDone': true, ...prefs},
      );
      await tester.tap(find.byTooltip('All PDFs'));
      await tester.pumpAndSettle();
      return prefsOut;
    }

    testWidgets('an opened PDF shows how far it has been read', (tester) async {
      await open(
        tester,
        files: [_file('Novel.pdf', day: 2), _file('Menu.pdf')],
        library: [_row('Novel.pdf', favourite: true)],
      );
      expect(find.text('Page 48 of 212'), findsOneWidget);
      // One star filled, for the favourite.
      expect(find.byTooltip('Remove from favourites'), findsOneWidget);
      expect(find.byTooltip('Add to favourites'), findsOneWidget);
    });

    testWidgets('TalkBack hears the page in words, not the bar', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await open(
        tester,
        files: [_file('Novel.pdf')],
        library: [_row('Novel.pdf')],
      );
      // The row says it; the bar isn't a stop of its own ("23").
      expect(find.bySemanticsLabel(RegExp('Page 48 of 212')), findsOneWidget);
      final bars = find.byType(LinearProgressIndicator);
      expect(bars, findsOneWidget);
      expect(
        tester.getSemantics(bars).value,
        isNot('23'),
        reason: 'the bar is left out of what TalkBack reads',
      );
      semantics.dispose();
    });

    testWidgets('a file changed since it was opened starts afresh', (
      tester,
    ) async {
      await open(
        tester,
        files: [_file('Novel.pdf', size: 4096)],
        library: [_row('Novel.pdf')],
      );
      expect(find.textContaining('Page 48'), findsNothing);
    });

    testWidgets('a PDF starred before it is opened has no progress line', (
      tester,
    ) async {
      await open(
        tester,
        files: [_file('Novel.pdf')],
        library: [_row('Novel.pdf', pages: null, favourite: true)],
      );
      expect(find.textContaining('Page '), findsNothing);
      expect(find.byTooltip('Remove from favourites'), findsOneWidget);
    });

    testWidgets('starring a PDF never opened makes it a favourite', (
      tester,
    ) async {
      final db = AppDatabase(NativeDatabase.memory());
      await open(tester, files: [_file('Menu.pdf')], db: db);
      await tester.tap(find.byTooltip('Add to favourites'));
      final hash = 'hash-of-$_folder/Menu.pdf';
      Document? row;
      for (var i = 0; i < 50 && row == null; i++) {
        await tester.runAsync(() async {
          row = await LibraryRepository(db).findByHash(hash);
        });
        await tester.pump();
      }
      expect(row?.isFavorite, isTrue);
      expect(row?.path, '$_folder/Menu.pdf');
      // Not opened, so not in Recent.
      expect(row?.lastOpenedAt, isNull);
      expect(row?.pageCount, isNull);
    });

    testWidgets('starring a PDF that is back from the trash points its row at '
        'it again', (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      final repository = LibraryRepository(db);
      final path = '$_folder/Menu.pdf';
      final hash = 'hash-of-$path';
      late Document gone;
      await tester.runAsync(() async {
        await repository.recordOpened(
          hash: hash,
          path: path,
          sourceKind: SourceKind.path,
          displayName: 'Menu.pdf',
          sizeBytes: 2048,
          mtime: DateTime(2026, 11),
          pageCount: 2,
          hasTextLayer: true,
          isEncrypted: false,
          openedAt: DateTime(2026, 12),
        );
        await repository.putAway(path);
        gone = (await repository.findByHash(hash))!;
      });
      expect(gone.path, isNot(path));
      await open(tester, files: [_file('Menu.pdf')], library: [gone], db: db);
      await tester.tap(find.byTooltip('Add to favourites'));
      Document? row;
      for (var i = 0; i < 50 && row?.isFavorite != true; i++) {
        await tester.runAsync(() async {
          row = await repository.findByHash(hash);
        });
        await tester.pump();
      }
      expect(row?.isFavorite, isTrue);
      expect(row?.path, path);
      expect(row?.pageCount, 2);
    });

    for (final grid in [false, true]) {
      testWidgets('a few PDFs can be pulled to refresh, as a '
          '${grid ? 'grid' : 'list'}', (tester) async {
        final source = FakeDocumentSource()..pdfsOnDevice = [_file('Menu.pdf')];
        await pumpApp(
          tester,
          source: source,
          startOnFolders: false,
          prefsValues: {'onboardingDone': true},
        );
        await tester.tap(find.byTooltip('All PDFs'));
        await tester.pumpAndSettle();
        if (grid) {
          await tester.tap(find.byTooltip('Show as grid'));
          await tester.pumpAndSettle();
        }
        source.pdfsOnDevice = [_file('Menu.pdf'), _file('Novel.pdf')];
        final first = grid ? find.byType(PdfGridCard) : find.text('Menu.pdf');
        await tester.fling(first, const Offset(0, 400), 1000);
        await tester.pumpAndSettle();
        expect(find.textContaining('Novel'), findsOneWidget);
      });
    }

    testWidgets('the star is kept when its row goes while the file is read', (
      tester,
    ) async {
      final db = AppDatabase(NativeDatabase.memory());
      final hash = Completer<String>();
      await open(
        tester,
        files: [_file('Menu.pdf')],
        db: db,
        hashFile: (_) => hash.future,
      );
      await tester.tap(find.byTooltip('Add to favourites'));
      await tester.pump();
      // Nothing matches, so the row is gone before the file has been read.
      await tester.enterText(find.byType(TextField), 'zzz');
      await tester.pumpAndSettle();
      expect(find.text('Menu.pdf'), findsNothing);
      hash.complete('menu');
      Document? row;
      for (var i = 0; i < 50 && row == null; i++) {
        await tester.runAsync(() async {
          row = await LibraryRepository(db).findByHash('menu');
        });
        await tester.pump();
      }
      expect(row?.isFavorite, isTrue);
    });

    testWidgets('sort and search are remembered', (tester) async {
      await open(
        tester,
        files: [
          _file('Notes b.pdf', day: 1),
          _file('Novel.pdf', day: 3),
          _file('Notes a.pdf', day: 2),
          _file('Menu.pdf', day: 4),
        ],
        prefs: {'allPdfsSort': 'name', 'allPdfsSearch': 'no'},
      );
      expect(find.text('Menu.pdf'), findsNothing);
      final names = ['Notes a.pdf', 'Notes b.pdf', 'Novel.pdf'];
      final tops = [for (final n in names) tester.getTopLeft(find.text(n)).dy];
      expect(tops, orderedEquals([...tops]..sort()));
    });

    group('chips', () {
      const books = '/storage/emulated/0/Books';
      final files = [
        _file('Novel.pdf', day: 3),
        _file('Menu.pdf', day: 2),
        _file('Atlas.pdf', day: 1, folder: books),
      ];
      final library = [_row('Novel.pdf', favourite: true)];

      List<String> listed(WidgetTester tester) => [
        for (final name in ['Novel.pdf', 'Menu.pdf', 'Atlas.pdf'])
          if (find.text(name).evaluate().isNotEmpty) name,
      ];

      Future<void> chip(WidgetTester tester, String label) async {
        await tester.tap(find.widgetWithText(ChoiceChip, label));
        await tester.pumpAndSettle();
      }

      testWidgets('All, Favourites, Not opened yet, then folders', (
        tester,
      ) async {
        await open(tester, files: files, library: library);
        final labels = [
          for (final c in tester.widgetList<ChoiceChip>(
            find.byType(ChoiceChip),
          ))
            ((c.label as Text).data!),
        ];
        // Download holds two PDFs, Books one.
        expect(labels, [
          'All',
          'Favourites',
          'Not opened yet',
          'Download',
          'Books',
        ]);
        expect(
          tester
              .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'All'))
              .selected,
          isTrue,
        );
      });

      testWidgets('each chip shows its PDFs, and is remembered', (
        tester,
      ) async {
        final prefs = await open(tester, files: files, library: library);
        await chip(tester, 'Favourites');
        expect(listed(tester), ['Novel.pdf']);
        await chip(tester, 'Not opened yet');
        expect(listed(tester), ['Menu.pdf', 'Atlas.pdf']);
        await chip(tester, 'Books');
        expect(listed(tester), ['Atlas.pdf']);
        expect(prefs.getString('allPdfsShow'), 'folder:$books');
      });

      testWidgets('search and a chip work together', (tester) async {
        await open(
          tester,
          files: files,
          library: library,
          prefs: {'allPdfsShow': 'notOpened'},
        );
        await tester.enterText(find.byType(TextField), 'at');
        await tester.pumpAndSettle();
        expect(listed(tester), ['Atlas.pdf']);
      });

      testWidgets('empty Favourites says how to add one', (tester) async {
        await open(tester, files: [_file('Menu.pdf')]);
        await chip(tester, 'Favourites');
        expect(
          find.text('No favourites yet. Tap the star next to a PDF to add it.'),
          findsOneWidget,
        );
      });

      testWidgets('with every PDF opened, Not opened yet says so', (
        tester,
      ) async {
        await open(
          tester,
          files: [_file('Novel.pdf')],
          library: [_row('Novel.pdf')],
        );
        await chip(tester, 'Not opened yet');
        expect(
          find.text("You've opened every PDF on this phone."),
          findsOneWidget,
        );
        await tester.enterText(find.byType(TextField), 'moss');
        await tester.pumpAndSettle();
        expect(find.text('No PDFs match "moss".'), findsOneWidget);
      });

      testWidgets('a remembered folder that has no PDFs now shows All', (
        tester,
      ) async {
        await open(
          tester,
          files: [_file('Menu.pdf')],
          prefs: {'allPdfsShow': 'folder:/storage/emulated/0/Gone'},
        );
        expect(find.text('Menu.pdf'), findsOneWidget);
        expect(
          tester
              .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'All'))
              .selected,
          isTrue,
        );
      });
    });

    group('headings and the letter rail', () {
      const rail = ValueKey('letterRail');
      // The list, not the row of chips.
      final listed = find.byWidgetPredicate(
        (w) => w is ListView && w.scrollDirection == Axis.vertical,
      );

      /// The heading [text] in the list (the rail has letters too).
      Finder heading(String text) =>
          find.descendant(of: listed, matching: find.text(text));

      /// Three PDFs for each letter, enough to scroll a long way.
      final alphabet = [
        for (final letter in 'ABCDEFGHIJKLMNOPQRSTUVWXYZ'.split(''))
          for (final n in [1, 2, 3]) _file('$letter$n.pdf'),
      ];

      /// Touches the rail at the place of letter [index] out of [count].
      Offset railAt(WidgetTester tester, int index, int count) {
        final letters = tester.getRect(
          find.descendant(
            of: find.byKey(rail),
            matching: find.byType(Listener),
          ),
        );
        return Offset(
          letters.center.dx,
          letters.top + letters.height * (index + 0.5) / count,
        );
      }

      testWidgets('by size: biggest first, under its heading', (tester) async {
        const mb = 1024 * 1024;
        await open(
          tester,
          files: [
            _file('Small.pdf', size: 2048),
            _file('Big.pdf', size: 20 * mb),
          ],
          prefs: {'allPdfsSort': 'size'},
        );
        final tops = [
          for (final text in [
            'Over 10 MB',
            'Big.pdf',
            'Under 1 MB',
            'Small.pdf',
          ])
            tester.getTopLeft(find.text(text)).dy,
        ];
        expect(tops, orderedEquals([...tops]..sort()));
        // No PDF between 1 and 10 MB, so no heading for them.
        expect(find.text('1 to 10 MB'), findsNothing);
        expect(find.byKey(rail), findsNothing);
      });

      testWidgets('by date: no letter rail', (tester) async {
        await open(tester, files: alphabet);
        expect(find.byKey(rail), findsNothing);
      });

      testWidgets('by name: a heading per letter, and the rail jumps', (
        tester,
      ) async {
        await open(
          tester,
          files: alphabet,
          // An opened PDF, so rows of both heights are above the jump.
          library: [_row('B2.pdf')],
          prefs: {'allPdfsSort': 'name'},
        );
        expect(heading('A'), findsOneWidget);
        expect(find.byKey(rail), findsOneWidget);
        expect(heading('T'), findsNothing);

        await tester.tapAt(railAt(tester, 19, 26));
        await tester.pumpAndSettle();
        // T's heading at the top of the list, its words below its gap.
        final listTop = tester.getTopLeft(listed).dy;
        expect(tester.getTopLeft(heading('T')).dy, closeTo(listTop + 16, 1));
        expect(find.text('T1.pdf'), findsOneWidget);
        expect(heading('A'), findsNothing);
      });

      testWidgets('sliding along the rail follows the finger', (tester) async {
        await open(tester, files: alphabet, prefs: {'allPdfsSort': 'name'});
        final start = railAt(tester, 0, 26);
        final gesture = await tester.startGesture(start);
        await tester.pump();
        await gesture.moveTo(railAt(tester, 12, 26));
        await tester.pump();
        expect(
          tester.getTopLeft(heading('M')).dy,
          closeTo(tester.getTopLeft(listed).dy + 16, 1),
        );
        // To the end: the list stops at its end, with Z showing.
        await gesture.moveTo(railAt(tester, 25, 26));
        await gesture.up();
        await tester.pumpAndSettle();
        expect(find.text('Z3.pdf').hitTestable(), findsOneWidget);
      });

      testWidgets('rows and headings fit at 200% text', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await open(
          tester,
          files: alphabet.take(9).toList(),
          library: [_row('A1.pdf', favourite: true)],
          prefs: {'allPdfsSort': 'name'},
        );
        expect(tester.takeException(), isNull);
        expect(find.text('Page 48 of 212'), findsOneWidget);
      });
    });

    group('grid', () {
      final cards = find.byType(PdfGridCard);
      final alphabet = [
        for (final letter in 'ABCDEFGHIJKLMNOPQRSTUVWXYZ'.split(''))
          for (final n in [1, 2, 3]) _file('$letter$n.pdf'),
      ];

      testWidgets('first pages three across, and the choice is remembered', (
        tester,
      ) async {
        // A phone's width (on wider screens more fit).
        tester.view.devicePixelRatio = 2.625;
        tester.view.physicalSize = const Size(1080, 2400);
        addTearDown(tester.view.reset);
        final prefs = await open(
          tester,
          files: [
            for (final n in [1, 2, 3, 4]) _file('Book $n.pdf', day: n),
          ],
        );
        expect(cards, findsNothing);
        await tester.tap(find.byTooltip('Show as grid'));
        await tester.pumpAndSettle();
        expect(cards, findsNWidgets(4));
        final tops = [
          for (final n in [4, 3, 2, 1])
            tester
                .getTopLeft(
                  find.byWidgetPredicate(
                    (w) => w is PdfGridCard && w.pdf.name == 'Book $n.pdf',
                  ),
                )
                .dy,
        ];
        // Newest first: three in the first row, the fourth below.
        expect(tops[1], tops[0]);
        expect(tops[2], tops[0]);
        expect(tops[3], greaterThan(tops[0]));
        expect(prefs.getBool('allPdfsGrid'), isTrue);
        expect(find.byTooltip('Show as list'), findsOneWidget);
      });

      testWidgets('a card says if it is a favourite and how far it was read', (
        tester,
      ) async {
        final semantics = tester.ensureSemantics();
        await open(
          tester,
          files: [_file('Novel.pdf', day: 2), _file('Menu.pdf')],
          library: [_row('Novel.pdf', favourite: true)],
          prefs: {'allPdfsGrid': true},
        );
        expect(
          find.bySemanticsLabel('Novel.pdf, Favourite, Page 48 of 212, 2.0 KB'),
          findsOneWidget,
        );
        expect(find.bySemanticsLabel('Menu.pdf, 2.0 KB'), findsOneWidget);
        // Cards leave ".pdf" off.
        expect(find.text('Novel'), findsOneWidget);
        semantics.dispose();
      });

      testWidgets('by size, the headings stay', (tester) async {
        await open(
          tester,
          files: [
            _file('Small.pdf'),
            _file('Big.pdf', size: 20 << 20),
          ],
          prefs: {'allPdfsGrid': true, 'allPdfsSort': 'size'},
        );
        expect(find.text('Over 10 MB'), findsOneWidget);
        expect(find.text('Under 1 MB'), findsOneWidget);
        expect(cards, findsNWidgets(2));
      });

      testWidgets('by name, no letter headings; the rail finds the letter', (
        tester,
      ) async {
        await open(
          tester,
          files: alphabet,
          prefs: {'allPdfsGrid': true, 'allPdfsSort': 'name'},
        );
        const rail = ValueKey('letterRail');
        // The only "A" is the rail's.
        expect(
          find.descendant(of: find.byKey(rail), matching: find.text('A')),
          findsOneWidget,
        );
        expect(find.text('A'), findsOneWidget);
        final letters = tester.getRect(
          find.descendant(
            of: find.byKey(rail),
            matching: find.byType(Listener),
          ),
        );
        await tester.tapAt(
          Offset(letters.center.dx, letters.top + letters.height * 19.5 / 26),
        );
        await tester.pumpAndSettle();
        final grid = tester.getTopLeft(find.byType(CustomScrollView));
        expect(tester.getTopLeft(find.text('T1')).dy, greaterThan(grid.dy));
        // T1 starts its row, at the top (below the grid's own 8).
        final t1 = find.byWidgetPredicate(
          (w) => w is PdfGridCard && w.pdf.name == 'T1.pdf',
        );
        expect(tester.getTopLeft(t1).dy, closeTo(grid.dy + 8, 1));
      });

      testWidgets('cards fit at 200% text', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await open(
          tester,
          files: [
            _file('A field guide to the birds of the eastern seaboard.pdf'),
            _file('Thermodynamics lecture notes.pdf'),
            _file('Novel.pdf'),
          ],
          library: [_row('Novel.pdf', favourite: true)],
          prefs: {'allPdfsGrid': true},
        );
        expect(tester.takeException(), isNull);
        expect(cards, findsNWidgets(3));
      });
    });

    testWidgets('a new sort and search are saved', (tester) async {
      final prefs = await open(tester, files: [_file('Menu.pdf')]);
      await tester.enterText(find.byType(TextField), 'men');
      await tester.tap(find.byTooltip('Sort'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Name'));
      await tester.pumpAndSettle();
      expect(prefs.getString('allPdfsSearch'), 'men');
      expect(prefs.getString('allPdfsSort'), 'name');
    });
  });
}
