import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pagewick/core/platform/document_source.dart';
import 'package:pagewick/features/library/folder_browser.dart';
import 'package:pagewick/features/library/folder_listing.dart';
import 'package:pagewick/features/library/folders_tab.dart';
import 'package:pagewick/features/library/pdf_grid.dart';
import 'package:pagewick/features/library/pdf_selection.dart';
import 'package:pagewick/features/opening/open_document_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers.dart';

const _root = '/storage/emulated/0';
const _download = '$_root/Download';
const _bills = '$_download/Bills';

void main() {
  final year = DateTime.now().year;
  DateTime day(int month, int day) => DateTime(year, month, day);

  PdfFileInfo pdf(String path, DateTime modified) => PdfFileInfo(
    path: '$_root/$path',
    name: path.split('/').last,
    sizeBytes: 2048,
    modified: modified,
  );
  FolderEntry folder(String path) =>
      FolderEntry(path: path, isDirectory: true, modified: day(1, 1));
  FolderEntry file(PdfFileInfo pdf) => FolderEntry(
    path: pdf.path,
    isDirectory: false,
    modified: pdf.modified,
    sizeBytes: pdf.sizeBytes,
  );

  final a = pdf('Download/a.pdf', day(1, 2));
  final z = pdf('Download/z.pdf', day(1, 5));
  final b = pdf('Download/Bills/b.pdf', day(2, 1));
  final book = pdf('book.pdf', day(1, 1));
  final folders = {
    _root: [folder(_download), file(book)],
    _download: [folder(_bills), folder('$_download/Empty'), file(a), file(z)],
    _bills: [file(b)],
  };

  late FakeDocumentSource source;
  late FakePdfMover mover;

  Future<SharedPreferences> open(
    WidgetTester tester, {
    Map<String, Object> prefs = const {},
    List<StorageRoot>? roots,
  }) async {
    source = FakeDocumentSource()..pdfsOnDevice = [a, z, b, book];
    if (roots != null) source.roots = roots;
    // A copy each time: moving and deleting change it.
    final tree = {
      for (final entry in folders.entries) entry.key: [...entry.value],
    };
    mover = FakePdfMover(source, folders: tree);
    source.onTrashed = (paths) {
      for (final folder in tree.keys) {
        tree[folder] = [
          for (final entry in tree[folder]!)
            if (!paths.contains(entry.path)) entry,
        ];
      }
    };
    return pumpApp(
      tester,
      source: source,
      folders: tree,
      mover: mover,
      prefsValues: {'onboardingDone': true, ...prefs},
    );
  }

  Future<void> openDownload(WidgetTester tester) async {
    await tester.tap(find.text('Download'));
    await tester.pumpAndSettle();
  }

  /// The folder's name, large above the path.
  String title(WidgetTester tester) => tester
      .widget<Text>(
        find.byWidgetPredicate((w) => w is Text && w.style?.fontSize == 34),
      )
      .data!;

  testWidgets('shows the path, then subfolders, then PDFs, under headings', (
    tester,
  ) async {
    await open(tester);
    await openDownload(tester);

    expect(find.byType(FolderBrowserScreen), findsOneWidget);
    expect(title(tester), 'Download');
    // Storage is a button back to the top; Download is where we are.
    expect(find.widgetWithText(TextButton, 'Storage'), findsOneWidget);
    expect(find.widgetWithText(TextButton, 'Download'), findsNothing);

    double top(String text) => tester.getTopLeft(find.text(text).last).dy;
    expect(top('Folders'), lessThan(top('Bills')));
    expect(top('Bills'), lessThan(top('2 PDFs')));
    expect(top('2 PDFs'), lessThan(top('a.pdf')));
    // A subfolder without PDFs is still there, and opens.
    expect(find.text('No PDFs'), findsOneWidget);
    expect(
      find.text('1 PDF, newest ${DateFormat.MMMd('en').format(day(2, 1))}'),
      findsOneWidget,
    );
    // Rows leave out the folder: it's the same for all.
    expect(find.textContaining('Download, '), findsNothing);
  });

  testWidgets('goes into a subfolder and back, by the path or Back', (
    tester,
  ) async {
    await open(tester);
    await openDownload(tester);

    await tester.tap(find.text('Bills'));
    await tester.pumpAndSettle();
    expect(title(tester), 'Bills');
    expect(find.text('b.pdf'), findsOneWidget);
    expect(find.widgetWithText(TextButton, 'Download'), findsOneWidget);

    // The path goes back to Download.
    await tester.tap(find.widgetWithText(TextButton, 'Download'));
    await tester.pumpAndSettle();
    expect(title(tester), 'Download');

    // Back goes up one folder, then leaves at the folder it opened on.
    await tester.tap(find.text('Bills'));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(title(tester), 'Download');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(FolderBrowserScreen), findsNothing);
    expect(find.text('Storage'), findsOneWidget); // the Folders tab
  });

  testWidgets('the path reaches above the folder it opened on', (tester) async {
    await open(tester);
    await openDownload(tester);

    await tester.tap(find.widgetWithText(TextButton, 'Storage'));
    await tester.pumpAndSettle();
    expect(title(tester), 'Storage');
    expect(find.text('book.pdf'), findsOneWidget);

    // Above where it opened, Back leaves.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(FolderBrowserScreen), findsNothing);
  });

  testWidgets('sorts by name or date modified', (tester) async {
    await open(tester, prefs: {'folderSort': 'date'});
    await openDownload(tester);

    // Newest first: z (Jan 5), then a (Jan 2).
    expect(
      tester.getTopLeft(find.text('z.pdf')).dy,
      lessThan(tester.getTopLeft(find.text('a.pdf')).dy),
    );

    await tester.tap(find.byTooltip('Sort'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Name'));
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.text('a.pdf')).dy,
      lessThan(tester.getTopLeft(find.text('z.pdf')).dy),
    );
  });

  testWidgets('shows a grid with All PDFs, one choice for both', (
    tester,
  ) async {
    final prefs = await open(tester);
    await openDownload(tester);
    expect(find.byType(PdfGridCard), findsNothing);

    await tester.tap(find.byTooltip('Show as grid'));
    await tester.pumpAndSettle();
    expect(find.byType(PdfGridCard), findsNWidgets(2));
    expect(prefs.getBool('allPdfsGrid'), isTrue);
    // Folders stay rows.
    expect(find.text('Bills'), findsOneWidget);
  });

  testWidgets('a subfolder can be pinned from inside', (tester) async {
    final prefs = await open(tester);
    await openDownload(tester);

    // An empty folder has no pin.
    await tester.tap(find.text('Empty'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Pin Empty'), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    await tester.tap(find.text('Bills'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Pin Bills'));
    await tester.pumpAndSettle();
    expect(prefs.getStringList('pinnedFolders'), [_bills]);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Pinned'), findsOneWidget);
    expect(find.textContaining(', in Download'), findsOneWidget);
  });

  testWidgets('a pinned subfolder opens on itself; Back leaves', (
    tester,
  ) async {
    await open(
      tester,
      prefs: {
        'pinnedFolders': [_bills],
      },
    );

    await tester.tap(find.text('Bills'));
    await tester.pumpAndSettle();
    expect(title(tester), 'Bills');
    expect(find.widgetWithText(TextButton, 'Download'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(FolderBrowserScreen), findsNothing);
  });

  testWidgets('a PDF opens; holding one selects it, and Back stops', (
    tester,
  ) async {
    await open(tester);
    await openDownload(tester);

    await tester.longPress(find.text('a.pdf'));
    await tester.pumpAndSettle();
    expect(find.byType(SelectionBar), findsOneWidget);
    expect(find.text('1 selected'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(SelectionBar), findsNothing);
    expect(find.byType(FolderBrowserScreen), findsOneWidget);

    await tester.tap(find.text('a.pdf'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(OpenDocumentScreen), findsOneWidget);
  });

  testWidgets('moving its last PDF away closes a folder to its parent', (
    tester,
  ) async {
    await open(tester);
    await openDownload(tester);
    await tester.tap(find.text('Bills'));
    await tester.pumpAndSettle();

    await tester.longPress(find.text('b.pdf'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Move'));
    await tester.pumpAndSettle();
    // Open down to where it is: Bills greyed among Download's folders.
    expect(find.text('Already here'), findsOneWidget);
    expect(find.text('Empty'), findsOneWidget);
    await tester.tap(find.text('Storage'));
    await tester.pumpAndSettle();

    final (paths, folder) = mover.requests.single;
    expect(paths, [b.path]);
    expect(folder, _root);
    expect(find.text('Moved 1 PDF to Storage'), findsOneWidget);
    expect(title(tester), 'Download');
    expect(find.byType(FolderBrowserScreen), findsOneWidget);
  });

  testWidgets('a folder still holding something stays open', (tester) async {
    await open(tester);
    await openDownload(tester);
    await tester.longPress(find.text('a.pdf'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Move'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Storage'));
    await tester.pumpAndSettle();

    expect(title(tester), 'Download');
    expect(find.text('a.pdf'), findsNothing);
    expect(find.text('z.pdf'), findsOneWidget);
  });

  testWidgets('deleting the last PDF of the folder opened goes back to '
      'Folders', (tester) async {
    await open(
      tester,
      prefs: {
        'pinnedFolders': [_bills],
      },
    );
    await tester.tap(find.text('Bills'));
    await tester.pumpAndSettle();
    await tester.longPress(find.text('b.pdf'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Delete').last);
    await tester.pumpAndSettle();

    expect(source.trashRequests, [
      [b.path],
    ]);
    expect(find.byType(FolderBrowserScreen), findsNothing);
    expect(find.byType(FoldersTab), findsOneWidget);
  });

  testWidgets('an empty folder says so', (tester) async {
    await open(tester);
    await openDownload(tester);

    await tester.tap(find.text('Empty'));
    await tester.pumpAndSettle();
    expect(find.text('No PDFs or folders here'), findsOneWidget);
  });

  testWidgets('with an SD card, the path starts with a choice of storage', (
    tester,
  ) async {
    await open(
      tester,
      roots: const [
        StorageRoot(_root, StorageKind.internal),
        StorageRoot('/storage/1234-ABCD', StorageKind.sdCard),
      ],
    );
    await openDownload(tester);

    await tester.tap(find.byTooltip('Choose storage'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('SD card').last);
    await tester.pumpAndSettle();
    expect(title(tester), 'SD card');
  });
}
