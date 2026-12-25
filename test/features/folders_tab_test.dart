import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:pagewick/features/library/library_dock.dart';
import 'package:pagewick/core/platform/document_source.dart';
import 'package:pagewick/features/library/folder_browser.dart';
import 'package:pagewick/features/library/folder_listing.dart';
import 'package:pagewick/features/library/folder_overview.dart';
import 'package:pagewick/features/library/pdf_selection.dart';
import 'package:pagewick/features/opening/open_document_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers.dart';

const _root = '/storage/emulated/0';

PdfFileInfo _file(String path, DateTime modified) => PdfFileInfo(
  path: '$_root/$path',
  name: path.split('/').last,
  sizeBytes: 2048,
  modified: modified,
);

void main() {
  final year = DateTime.now().year;
  DateTime day(int month, int day) => DateTime(year, month, day);

  group('FolderOverview', () {
    test('counts each top folder with its subfolders, newest first', () {
      final overview = FolderOverview.of([
        _file('Download/a.pdf', day(1, 2)),
        _file('Download/Bills/b.pdf', day(3, 4)),
        _file('Documents/c.pdf', day(2, 1)),
        _file('loose.pdf', day(1, 1)),
      ], _root);

      final byName = {for (final f in overview.folders) f.name: f};
      expect(byName.keys, unorderedEquals(['Download', 'Documents']));
      expect(byName['Download']!.path, '$_root/Download');
      expect(byName['Download']!.pdfs.map((p) => p.name), ['b.pdf', 'a.pdf']);
      expect(byName['Download']!.newest, day(3, 4));
      expect(overview.loose.map((p) => p.name), ['loose.pdf']);
    });

    test('leaves out hidden folders and PDFs on other storage', () {
      final overview = FolderOverview.of([
        _file('.secret/a.pdf', day(1, 1)),
        PdfFileInfo(
          path: '/storage/1234-ABCD/Books/b.pdf',
          name: 'b.pdf',
          sizeBytes: 1,
          modified: day(1, 1),
        ),
      ], _root);

      expect(overview.folders, isEmpty);
      expect(overview.loose, isEmpty);
    });

    test('sorts by name, or by newest PDF with empty folders last', () {
      final folders = [
        PdfFolder(path: '$_root/Music'),
        PdfFolder(
          path: '$_root/books',
          pdfs: [_file('books/a.pdf', day(1, 1))],
        ),
        PdfFolder(
          path: '$_root/Download',
          pdfs: [_file('Download/a.pdf', day(5, 1))],
        ),
      ];

      expect(sortFolders(folders, FolderSort.name).map((f) => f.name), [
        'books',
        'Download',
        'Music',
      ]);
      expect(sortFolders(folders, FolderSort.date).map((f) => f.name), [
        'Download',
        'books',
        'Music',
      ]);
    });
  });

  group('the Folders tab', () {
    String short(DateTime date) => DateFormat.MMMd('en').format(date);

    Future<SharedPreferences> open(
      WidgetTester tester,
      List<PdfFileInfo> pdfs, {
      Map<String, Object> prefs = const {},
      List<StorageRoot>? roots,
    }) async {
      final source = FakeDocumentSource()..pdfsOnDevice = pdfs;
      if (roots != null) source.roots = roots;
      return pumpApp(
        tester,
        source: source,
        prefsValues: {'onboardingDone': true, ...prefs},
      );
    }

    /// Opens [folder], pins it from its own screen and comes back.
    Future<void> pin(WidgetTester tester, String folder) async {
      await tester.tap(find.text(folder));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Pin $folder'));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    }

    testWidgets('lists the folders that hold PDFs, with count and newest', (
      tester,
    ) async {
      await open(tester, [
        _file('Download/a.pdf', day(1, 2)),
        _file('Download/Bills/b.pdf', day(3, 4)),
        _file('Documents/c.pdf', day(2, 1)),
      ]);

      expect(find.text('Download'), findsOneWidget);
      expect(find.text('2 PDFs, newest ${short(day(3, 4))}'), findsOneWidget);
      expect(find.text('1 PDF, newest ${short(day(2, 1))}'), findsOneWidget);
      // Sorted by name: Documents, then Download.
      expect(
        tester.getTopLeft(find.text('Documents')).dy,
        lessThan(tester.getTopLeft(find.text('Download')).dy),
      );
    });

    testWidgets('sorted by date modified, the newest PDF comes first, and '
        'the choice is remembered', (tester) async {
      final prefs = await open(tester, [
        _file('Download/a.pdf', day(3, 4)),
        _file('Documents/c.pdf', day(2, 1)),
      ]);

      await tester.tap(find.byTooltip('Sort'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Date modified'));
      await tester.pumpAndSettle();

      expect(
        tester.getTopLeft(find.text('Download')).dy,
        lessThan(tester.getTopLeft(find.text('Documents')).dy),
      );
      expect(prefs.getString('folderSort'), 'date');
    });

    testWidgets('a remembered sort is used', (tester) async {
      await open(
        tester,
        [
          _file('Download/a.pdf', day(3, 4)),
          _file('Documents/c.pdf', day(2, 1)),
        ],
        prefs: {'folderSort': 'date'},
      );

      expect(
        tester.getTopLeft(find.text('Download')).dy,
        lessThan(tester.getTopLeft(find.text('Documents')).dy),
      );
    });

    testWidgets('a folder opens on its own screen', (tester) async {
      await open(tester, [_file('Download/a.pdf', day(1, 2))]);

      await tester.tap(find.text('Download'));
      await tester.pumpAndSettle();
      expect(find.byType(FolderBrowserScreen), findsOneWidget);
      expect(find.byTooltip('Pin Download'), findsOneWidget);
    });

    testWidgets('PDFs outside any folder come last, under PDFs', (
      tester,
    ) async {
      await open(tester, [
        _file('Download/a.pdf', day(1, 2)),
        _file('loose.pdf', day(1, 3)),
      ]);

      expect(find.text('PDFs'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Download')).dy,
        lessThan(tester.getTopLeft(find.text('loose.pdf')).dy),
      );
      // No folder name: it's the same for all of them.
      expect(find.textContaining('2.0 KB'), findsOneWidget);
      expect(find.textContaining('0, 2.0 KB'), findsNothing);

      await tester.tap(find.text('loose.pdf'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(OpenDocumentScreen), findsOneWidget);
    });

    testWidgets('holding a PDF there selects it, with the selection bar', (
      tester,
    ) async {
      await open(tester, [_file('loose.pdf', day(1, 3))]);

      await tester.longPress(find.text('loose.pdf'));
      await tester.pumpAndSettle();
      expect(find.byType(SelectionBar), findsOneWidget);
      expect(find.text('1 selected'), findsOneWidget);

      await tester.tap(find.byTooltip('Stop selecting'));
      await tester.pumpAndSettle();
      expect(find.byType(SelectionBar), findsNothing);
      expect(find.byType(LibraryDock), findsOneWidget);
    });

    testWidgets('a pinned folder moves up under Pinned, and is remembered', (
      tester,
    ) async {
      final prefs = await open(tester, [
        _file('Documents/c.pdf', day(2, 1)),
        _file('Download/a.pdf', day(1, 2)),
      ]);
      expect(find.text('Pinned'), findsNothing);

      await pin(tester, 'Download');

      expect(find.text('Pinned'), findsOneWidget);
      expect(find.text('All folders'), findsOneWidget);
      double top(String text) => tester.getTopLeft(find.text(text)).dy;
      expect(top('Pinned'), lessThan(top('Download')));
      expect(top('Download'), lessThan(top('All folders')));
      expect(top('All folders'), lessThan(top('Documents')));
      // Listed once, with its pin on.
      expect(find.text('Download'), findsOneWidget);
      expect(find.byTooltip('Unpin Download'), findsOneWidget);
      expect(prefs.getStringList('pinnedFolders'), ['$_root/Download']);

      await tester.tap(find.byTooltip('Unpin Download'));
      await tester.pumpAndSettle();
      expect(find.text('Pinned'), findsNothing);
      expect(find.text('All folders'), findsNothing);
      expect(prefs.getStringList('pinnedFolders'), isEmpty);
    });

    testWidgets('a pinned subfolder says where it is', (tester) async {
      await open(
        tester,
        [
          _file('Download/Bills/b.pdf', day(3, 4)),
          _file('Download/Bills/c.pdf', day(1, 4)),
        ],
        prefs: {
          'pinnedFolders': ['$_root/Download/Bills'],
        },
      );

      expect(find.text('Bills'), findsOneWidget);
      expect(
        find.text('2 PDFs, newest ${short(day(3, 4))}, in Download'),
        findsOneWidget,
      );
      // Its top folder is still listed with all of them.
      expect(find.text('Download'), findsOneWidget);
    });

    testWidgets('a pinned folder without PDFs is left out but stays pinned', (
      tester,
    ) async {
      final prefs = await open(
        tester,
        [_file('Documents/c.pdf', day(2, 1))],
        prefs: {
          'pinnedFolders': ['$_root/Download'],
        },
      );

      expect(find.text('Pinned'), findsNothing);
      expect(find.text('Download'), findsNothing);
      expect(prefs.getStringList('pinnedFolders'), ['$_root/Download']);
    });

    testWidgets('Storage comes last and opens on every folder', (tester) async {
      await open(tester, [
        _file('Download/a.pdf', day(1, 2)),
        _file('loose.pdf', day(1, 3)),
      ]);

      double top(String text) => tester.getTopLeft(find.text(text)).dy;
      expect(find.text('Storage'), findsOneWidget);
      expect(find.text('2 PDFs, newest ${short(day(1, 3))}'), findsOneWidget);
      expect(top('Download'), lessThan(top('Storage')));
      expect(top('Storage'), lessThan(top('loose.pdf')));
      expect(find.byTooltip('Pin Storage'), findsNothing);

      await tester.tap(find.text('Storage'));
      await tester.pumpAndSettle();
      // Inside the phone's storage, with every folder in it.
      expect(find.byType(FolderBrowserScreen), findsOneWidget);
      expect(find.text('Download'), findsWidgets);
    });

    testWidgets('an SD card comes after Storage and opens without PDFs', (
      tester,
    ) async {
      await open(
        tester,
        [_file('Download/a.pdf', day(1, 2))],
        roots: const [
          StorageRoot(_root, StorageKind.internal),
          StorageRoot('/storage/1234-ABCD', StorageKind.sdCard),
        ],
      );

      double top(String text) => tester.getTopLeft(find.text(text)).dy;
      expect(top('Storage'), lessThan(top('SD card')));

      await pin(tester, 'Download');
      expect(top('Download'), lessThan(top('All folders')));
      expect(top('All folders'), lessThan(top('Storage')));

      await tester.tap(find.text('SD card'));
      await tester.pumpAndSettle();
      expect(find.byType(FolderBrowserScreen), findsOneWidget);
    });
  });
}
