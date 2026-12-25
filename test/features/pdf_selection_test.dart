import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pagewick/features/library/library_dock.dart';
import 'package:pagewick/core/platform/document_source.dart';
import 'package:pagewick/core/storage/database.dart';
import 'package:pagewick/core/storage/tables.dart';
import 'package:pagewick/features/combine/combine_screen.dart';
import 'package:pagewick/features/library/folder_listing.dart';
import 'package:pagewick/features/library/library_repository.dart';
import 'package:pagewick/features/library/move_to_screen.dart';
import 'package:pagewick/features/library/pdf_grid.dart';
import 'package:pagewick/features/library/pdf_selection.dart';
import 'package:pagewick/features/opening/open_document_screen.dart';

import '../helpers.dart';

const _folder = '/storage/emulated/0/Download';

PdfFileInfo _file(String name, {int day = 1}) => PdfFileInfo(
  path: '$_folder/$name',
  name: name,
  sizeBytes: 2048,
  modified: DateTime(2026, 11, day),
);

Document _row(String name, {bool favourite = false}) => Document(
  hash: 'h-$name',
  path: '$_folder/$name',
  sourceKind: SourceKind.path,
  displayName: name,
  sizeBytes: 2048,
  mtime: DateTime(2026, 11),
  pageCount: 212,
  isEncrypted: false,
  lastOpenedAt: DateTime(2026, 12, 1),
  lastPage: 48,
  isFavorite: favourite,
);

void main() {
  // Newest first: Atlas, Menu, Novel.
  final files = [
    _file('Novel.pdf', day: 1),
    _file('Menu.pdf', day: 2),
    _file('Atlas.pdf', day: 3),
  ];

  late FakePdfMover mover;

  Future<FakeDocumentSource> open(
    WidgetTester tester, {
    List<Document> library = const [],
    AppDatabase? db,
    Map<String, Object> prefs = const {},
    List<({String path, String name})>? shared,
  }) async {
    final source = FakeDocumentSource()..pdfsOnDevice = files;
    // Storage holds Download (these PDFs) and an empty Documents.
    final folders = <String, List<FolderEntry>>{
      '/storage/emulated/0': [
        for (final name in ['Download', 'Documents'])
          FolderEntry(
            path: '/storage/emulated/0/$name',
            isDirectory: true,
            modified: DateTime(2026),
          ),
      ],
    };
    mover = FakePdfMover(source, folders: folders);
    await pumpApp(
      tester,
      source: source,
      folders: folders,
      mover: mover,
      startOnFolders: false,
      recent: library,
      db: db,
      prefsValues: {'onboardingDone': true, ...prefs},
      overrides: [
        shareFilesProvider.overrideWithValue((files) async {
          shared?.addAll(files);
        }),
      ],
    );
    await tester.tap(find.byTooltip('All PDFs'));
    await tester.pumpAndSettle();
    return source;
  }

  Future<void> hold(WidgetTester tester, String name) async {
    await tester.longPress(find.text(name));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String name) async {
    await tester.tap(find.text(name));
    await tester.pumpAndSettle();
  }

  final stopSelecting = find.byTooltip('Stop selecting');

  testWidgets(
    'holding a PDF starts selecting: the bar takes the tabs\' place',
    (tester) async {
      await open(tester, library: [_row('Novel.pdf', favourite: true)]);
      expect(find.byTooltip('Add to favourites'), findsNWidgets(2));
      await hold(tester, 'Menu.pdf');

      expect(find.text('1 selected'), findsOneWidget);
      expect(stopSelecting, findsOneWidget);
      // The tabs are gone, and so are the stars.
      expect(find.byType(LibraryDock), findsNothing);
      expect(find.byTooltip('Add to favourites'), findsNothing);
      expect(find.byTooltip('Remove from favourites'), findsNothing);
      expect(find.byIcon(Icons.check), findsOneWidget);
    },
  );

  testWidgets('a tap adds or removes; unselecting the last one ends it', (
    tester,
  ) async {
    await open(tester);
    await hold(tester, 'Menu.pdf');
    await tap(tester, 'Atlas.pdf');
    expect(find.text('2 selected'), findsOneWidget);
    await tap(tester, 'Menu.pdf');
    expect(find.text('1 selected'), findsOneWidget);
    await tap(tester, 'Atlas.pdf');
    expect(stopSelecting, findsNothing);
    expect(find.byType(LibraryDock), findsOneWidget);
    // Not selecting any more: a tap opens the PDF again.
    await tester.tap(find.text('Menu.pdf'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(OpenDocumentScreen), findsOneWidget);
  });

  testWidgets('Stop selecting and Back end it', (tester) async {
    await open(tester);
    await hold(tester, 'Menu.pdf');
    await tester.tap(stopSelecting);
    await tester.pumpAndSettle();
    expect(stopSelecting, findsNothing);

    await hold(tester, 'Menu.pdf');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(stopSelecting, findsNothing);
    // Still in the app, on All PDFs.
    expect(find.text('Menu.pdf'), findsOneWidget);
  });

  testWidgets('Combine waits for two, then takes them in the order picked', (
    tester,
  ) async {
    await open(tester);
    await hold(tester, 'Novel.pdf');
    await tester.tap(find.text('Combine'));
    await tester.pumpAndSettle();
    expect(find.text('Select at least 2 PDFs to combine'), findsOneWidget);
    expect(find.byType(CombineScreen), findsNothing);

    await tap(tester, 'Atlas.pdf');
    await tester.tap(find.text('Combine'));
    await tester.pumpAndSettle();
    final combine = tester.widget<CombineScreen>(find.byType(CombineScreen));
    expect(combine.paths, ['$_folder/Novel.pdf', '$_folder/Atlas.pdf']);
    // Both are read and listed.
    expect(find.text('Novel.pdf'), findsOneWidget);
    expect(find.text('Atlas.pdf'), findsOneWidget);
  });

  testWidgets('Share hands every selected PDF over, under its name', (
    tester,
  ) async {
    final shared = <({String path, String name})>[];
    await open(tester, shared: shared);
    await hold(tester, 'Menu.pdf');
    await tap(tester, 'Novel.pdf');
    await tester.tap(find.text('Share'));
    await tester.pumpAndSettle();
    expect(shared, [
      (path: '$_folder/Menu.pdf', name: 'Menu.pdf'),
      (path: '$_folder/Novel.pdf', name: 'Novel.pdf'),
    ]);
    expect(stopSelecting, findsNothing);
  });

  group('Delete', () {
    testWidgets('moves them to the trash and off Recent and Favourites', (
      tester,
    ) async {
      final db = AppDatabase(NativeDatabase.memory());
      final repository = LibraryRepository(db);
      await tester.runAsync(() async {
        await db.into(db.documents).insert(_row('Novel.pdf', favourite: true));
      });
      final source = await open(
        tester,
        db: db,
        library: [_row('Novel.pdf', favourite: true)],
      );
      await hold(tester, 'Novel.pdf');
      await tap(tester, 'Menu.pdf');
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      // PageWick asks first: Android's own trash request won't take PDFs.
      expect(find.text('Delete 2 PDFs?'), findsOneWidget);
      expect(source.trashRequests, isEmpty);
      await tester.tap(find.widgetWithText(TextButton, 'Delete').last);
      await tester.pumpAndSettle();

      expect(source.trashRequests, [
        ['$_folder/Novel.pdf', '$_folder/Menu.pdf'],
      ]);
      expect(find.text('2 PDFs moved to the trash'), findsOneWidget);
      expect(stopSelecting, findsNothing);
      expect(find.text('Menu.pdf'), findsNothing);
      expect(find.text('Atlas.pdf'), findsOneWidget);
      Document? row;
      await tester.runAsync(() async {
        row = await repository.findByHash('h-Novel.pdf');
      });
      // Off Recent and Favourites, but its place in the book is kept.
      expect(row?.lastOpenedAt, isNull);
      expect(row?.isFavorite, isFalse);
      expect(row?.lastPage, 48);
    });
  });

  testWidgets('Back while the files go to the trash: it still says so, and '
      'the list is read again', (tester) async {
    final source = await open(tester);
    source.trashGate = Completer();
    await hold(tester, 'Menu.pdf');
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Delete').last);
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(SelectionBar), findsNothing);

    source.trashGate!.complete();
    await tester.pumpAndSettle();
    expect(find.text('1 PDF moved to the trash'), findsOneWidget);
    expect(find.text('Menu.pdf'), findsNothing);
  });

  testWidgets('says how many went when some stay', (tester) async {
    final source = await open(tester);
    source.trashRefuses = {'$_folder/Novel.pdf'};
    await hold(tester, 'Menu.pdf');
    await tester.tap(find.text('Novel.pdf'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Delete').last);
    await tester.pumpAndSettle();
    expect(
      find.text(
        "Moved 1 of 2 PDFs to the trash. The others couldn't be moved.",
      ),
      findsOneWidget,
    );
    expect(find.text('Novel.pdf'), findsOneWidget);
    expect(find.text('Menu.pdf'), findsNothing);
  });

  testWidgets('Cancel keeps the files and the selection', (tester) async {
    final source = await open(tester);
    await hold(tester, 'Menu.pdf');
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Delete 1 PDF?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(source.trashRequests, isEmpty);
    expect(find.text('1 selected'), findsOneWidget);
  });

  testWidgets('if Android refuses, it says so and keeps the selection', (
    tester,
  ) async {
    final source = await open(tester);
    source.allowTrash = false;
    await hold(tester, 'Menu.pdf');
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Delete').last);
    await tester.pumpAndSettle();
    expect(source.trashRequests, hasLength(1));
    expect(find.text("Couldn't move the PDFs to the trash."), findsOneWidget);
    expect(find.text('1 selected'), findsOneWidget);
    expect(find.text('Menu.pdf'), findsOneWidget);
  });

  group('Move', () {
    testWidgets('moves them to the folder chosen, with Undo', (tester) async {
      await open(tester);
      await hold(tester, 'Novel.pdf');
      await tap(tester, 'Menu.pdf');
      await tester.tap(find.text('Move'));
      await tester.pumpAndSettle();

      expect(find.byType(MoveToScreen), findsOneWidget);
      expect(find.text('Move 2 PDFs to'), findsOneWidget);
      // Every folder under the phone's storage; theirs is greyed.
      expect(find.text('Storage'), findsOneWidget);
      expect(find.text('Already here'), findsOneWidget);
      await tester.tap(find.text('Download'));
      await tester.pumpAndSettle();
      expect(find.byType(MoveToScreen), findsOneWidget);
      expect(mover.requests, isEmpty);

      await tester.tap(find.text('Documents'));
      await tester.pumpAndSettle();
      final (paths, folder) = mover.requests.single;
      expect(paths, ['$_folder/Novel.pdf', '$_folder/Menu.pdf']);
      expect(folder, '/storage/emulated/0/Documents');
      expect(find.byType(MoveToScreen), findsNothing);
      expect(stopSelecting, findsNothing);
      expect(find.text('Moved 2 PDFs to Documents'), findsOneWidget);
      // All PDFs reads them again, in their new folder.
      expect(find.textContaining('Documents, '), findsNWidgets(2));

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(mover.undone, hasLength(1));
      expect(find.textContaining('Documents, '), findsNothing);
    });

    testWidgets('a slow one shows how far it is, in place of the tools', (
      tester,
    ) async {
      await open(tester);
      mover.gate = Completer();
      await hold(tester, 'Novel.pdf');
      await tap(tester, 'Menu.pdf');
      await tester.tap(find.text('Move'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Documents'));
      // The bar never settles: how long a copy takes isn't known.
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('Moving 1 of 2…'), findsOneWidget);
      expect(find.text('Move'), findsNothing);

      mover.gate!.complete();
      await tester.pumpAndSettle();
      expect(find.text('Moving 1 of 2…'), findsNothing);
      expect(find.text('Moved 2 PDFs to Documents'), findsOneWidget);
    });

    testWidgets('Back from the folders keeps the selection', (tester) async {
      await open(tester);
      await hold(tester, 'Menu.pdf');
      await tester.tap(find.text('Move'));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.byType(MoveToScreen), findsNothing);
      expect(find.text('1 selected'), findsOneWidget);
      expect(mover.requests, isEmpty);
    });

    testWidgets('if they can\'t be moved, it says so', (tester) async {
      await open(tester);
      mover.allow = false;
      await hold(tester, 'Menu.pdf');
      await tester.tap(find.text('Move'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Documents'));
      await tester.pumpAndSettle();

      expect(find.text("Couldn't move the PDFs."), findsOneWidget);
      expect(find.textContaining('Download, '), findsNWidgets(3));
    });
  });

  testWidgets('in the grid, holding a card selects it too', (tester) async {
    await open(tester, prefs: {'allPdfsGrid': true});
    await tester.longPress(
      find.byWidgetPredicate(
        (w) => w is PdfGridCard && w.pdf.name == 'Menu.pdf',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('1 selected'), findsOneWidget);
    expect(find.byIcon(Icons.check), findsOneWidget);
    await tester.tap(
      find.byWidgetPredicate(
        (w) => w is PdfGridCard && w.pdf.name == 'Atlas.pdf',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('2 selected'), findsOneWidget);
  });
}
