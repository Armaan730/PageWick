import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:pagewick/app/theme/tokens.dart';
import 'package:pagewick/app/windows_icons.dart';
import 'package:pagewick/core/platform/document_source.dart';
import 'package:pagewick/core/storage/database.dart';
import 'package:pagewick/core/storage/settings_store.dart';
import 'package:pagewick/core/storage/tables.dart';
import 'package:pagewick/features/combine/combine_screen.dart';
import 'package:pagewick/features/library/choose_pdf_windows.dart';
import 'package:pagewick/features/library/folder_listing.dart';
import 'package:pagewick/features/library/home_screen.dart';
import 'package:pagewick/features/library/library_window.dart';
import 'package:pagewick/features/library/pdf_details.dart';
import 'package:pagewick/features/library/pdf_grid.dart';
import 'package:pagewick/features/library/pdf_selection.dart';
import 'package:pagewick/features/library/pdf_table.dart';
import 'package:pagewick/features/opening/open_document_screen.dart';
import 'package:pagewick/features/settings/theme_mode_provider.dart';
import 'package:pagewick/features/tabs/pdf_tabs.dart';
import 'package:pagewick/features/tabs/tabs_window.dart';
import 'package:pagewick/l10n/app_localizations_en.dart';

import '../helpers.dart';

/// The library in the Windows app. The folders have Android's kind of path,
/// so that this runs anywhere.
void main() {
  final windows = TargetPlatformVariant.only(TargetPlatform.windows);

  PdfFileInfo pdf(String path, {int size = 2048, int day = 2}) => PdfFileInfo(
    path: path,
    name: path.split('/').last,
    sizeBytes: size,
    modified: DateTime(2026, 1, day),
  );

  Document row(
    String path, {
    int page = 1,
    int? pages = 10,
    bool favourite = false,
  }) => Document(
    hash: path,
    path: path,
    sourceKind: SourceKind.path,
    displayName: path.split('/').last,
    sizeBytes: 2048,
    mtime: DateTime(2026, 1, 2),
    pageCount: pages,
    isEncrypted: false,
    lastOpenedAt: pages == null ? null : DateTime(2026, 1, 3),
    lastPage: page,
    isFavorite: favourite,
  );

  FolderEntry entry(String path, {bool folder = false}) => FolderEntry(
    path: path,
    isDirectory: folder,
    modified: DateTime(2026, 1, 2),
    sizeBytes: folder ? 0 : 2048,
  );

  Future<FakeDocumentSource> open(
    WidgetTester tester, {
    List<StorageRoot> roots = const [
      StorageRoot('/pc/Books', StorageKind.folder),
      StorageRoot('/pc/Downloads', StorageKind.folder),
    ],
    bool onboarded = true,
    Size window = const Size(1120, 640),
    double textScale = 1,
    List<Document> recent = const [],
    List<PdfFileInfo>? pdfs,
    Map<String, Object> prefs = const {},
    List<Override> overrides = const [],
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = window;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final source = FakeDocumentSource(access: roots.isNotEmpty)
      ..roots = roots
      ..pdfsOnDevice =
          pdfs ??
          [
            pdf('/pc/Books/Novels/a.pdf', size: 4096, day: 1),
            pdf('/pc/Books/loose.pdf'),
            pdf('/pc/Downloads/b.pdf', day: 3),
          ];
    await pumpApp(
      tester,
      source: source,
      startOnFolders: false,
      recent: recent,
      folders: {
        '/pc/Books': [
          entry('/pc/Books/Novels', folder: true),
          entry('/pc/Books/loose.pdf'),
        ],
        '/pc/Books/Novels': [entry('/pc/Books/Novels/a.pdf')],
        '/pc/Downloads': [entry('/pc/Downloads/b.pdf')],
      },
      prefsValues: {
        'onboardingDone': onboarded,
        'libraryFolders': [for (final root in roots) root.path],
        ...prefs,
      },
      overrides: overrides,
    );
    await tester.pumpAndSettle();
    return source;
  }

  Finder side(String name) => find.descendant(
    of: find.byWidgetPredicate((w) => '${w.runtimeType}' == '_SideItem'),
    matching: find.text(name),
  );
  Finder inTable(String text) =>
      find.descendant(of: find.byType(PdfTable), matching: find.text(text));
  Finder inDetails(String text) =>
      find.descendant(of: find.byType(PdfDetails), matching: find.text(text));

  Future<void> go(WidgetTester tester, String place) async {
    await tester.tap(side(place));
    await tester.pumpAndSettle();
  }

  /// The names in the table, from the top.
  List<String> listed(WidgetTester tester) {
    final names = [
      for (final name in ['a', 'b', 'loose', 'Novels'])
        if (inTable(name).evaluate().isNotEmpty) name,
    ];
    return names..sort(
      (x, y) => tester
          .getTopLeft(inTable(x).first)
          .dy
          .compareTo(tester.getTopLeft(inTable(y).first).dy),
    );
  }

  List<String> selected(WidgetTester tester) => [
    for (final pdf in ProviderScope.containerOf(
      tester.element(find.byType(LibraryWindow)),
    ).read(pdfSelectionProvider))
      pdfTitle(pdf.name),
  ];

  Future<void> press(
    WidgetTester tester,
    LogicalKeyboardKey key, {
    bool control = false,
    bool shift = false,
    bool alt = false,
  }) async {
    final held = [
      if (control) LogicalKeyboardKey.controlLeft,
      if (shift) LogicalKeyboardKey.shiftLeft,
      if (alt) LogicalKeyboardKey.altLeft,
    ];
    for (final key in held) {
      await tester.sendKeyDownEvent(key);
    }
    await tester.sendKeyEvent(key);
    for (final key in held) {
      await tester.sendKeyUpEvent(key);
    }
    await tester.pumpAndSettle();
  }

  Future<void> rightClick(WidgetTester tester, Finder what) async {
    await tester.tap(what, buttons: kSecondaryButton);
    await tester.pumpAndSettle();
  }

  /// The menu that's open, from the top.
  List<String> inMenu(WidgetTester tester) => [
    for (final item in tester.widgetList<MenuItemButton>(
      find.byType(MenuItemButton),
    ))
      (item.child! as Text).data!,
  ];

  /// The row or card with the frame round it.
  String? framed(WidgetTester tester) {
    final on = find.byWidgetPredicate(
      (w) =>
          w is Semantics &&
          w.properties.label != null &&
          (w.properties.focused ?? false),
    );
    return on.evaluate().isEmpty
        ? null
        : tester.widget<Semantics>(on.first).properties.label!.split(',').first;
  }

  int openTabs(WidgetTester tester) => ProviderScope.containerOf(
    tester.element(find.byType(LibraryWindow, skipOffstage: false)),
  ).read(pdfTabsProvider).pdfs.length;

  group('places', () {
    testWidgets('first asks for a folder', (tester) async {
      final source = await open(tester, roots: const [], onboarded: false);
      expect(find.textContaining('All files access'), findsNothing);
      source.roots = const [StorageRoot('/pc/Books', StorageKind.folder)];
      await tester.tap(find.text('Choose a folder'));
      await tester.pumpAndSettle();
      expect(source.requests, 1);
      expect(find.byType(LibraryWindow), findsOneWidget);
      expect(side('Books'), findsOneWidget);
    }, variant: windows);

    testWidgets('without folders, says so and offers to choose one', (
      tester,
    ) async {
      await open(tester, roots: const []);
      await go(tester, 'All PDFs');
      expect(find.text('No folders yet'), findsOneWidget);
      expect(find.text('Choose a folder'), findsOneWidget);
    }, variant: windows);

    testWidgets('each lists its own, with how many', (tester) async {
      await open(
        tester,
        recent: [
          row('/pc/Books/loose.pdf', page: 4),
          row('/pc/Downloads/b.pdf', pages: null, favourite: true),
        ],
      );
      await go(tester, 'All PDFs');
      // Newest first.
      expect(listed(tester), ['b', 'loose', 'a']);
      expect(inTable('4 of 10'), findsOneWidget);
      expect(inTable('Not opened yet'), findsNWidgets(2));
      await go(tester, 'Favourites');
      expect(listed(tester), ['b']);
      await go(tester, 'Not opened yet');
      expect(listed(tester), ['b', 'a']);
      await go(tester, 'Books');
      expect(listed(tester), ['Novels', 'loose']);
      for (final (name, count) in [
        ('All PDFs', '3'),
        ('Favourites', '1'),
        ('Not opened yet', '2'),
        ('Books', '2'),
        ('Downloads', '1'),
      ]) {
        final item = find.ancestor(
          of: side(name),
          matching: find.byType(InkWell),
        );
        expect(
          find.descendant(of: item, matching: find.text(count)),
          findsOneWidget,
          reason: name,
        );
      }
    }, variant: windows);

    testWidgets('Favourites has one from outside the chosen folders, unless '
        'its file is gone', (tester) async {
      await open(tester, recent: [row('/elsewhere/a.pdf', favourite: true)]);
      await go(tester, 'Favourites');
      expect(listed(tester), ['a']);
      await tester.tap(inTable('a'));
      await tester.pumpAndSettle();
      expect(inDetails('Page 1 of 10'), findsOneWidget);
    }, variant: windows);

    testWidgets('a folder opens its subfolders, up again, and is pinned', (
      tester,
    ) async {
      await open(tester);
      await go(tester, 'Books');
      expect(find.byTooltip('Pin Books'), findsNothing);
      await tester.tap(inTable('Novels'));
      await tester.pumpAndSettle();
      expect(listed(tester), ['a']);
      await tester.tap(find.byTooltip('Pin Novels'));
      await tester.pumpAndSettle();
      expect(side('Novels'), findsOneWidget);
      await tester.tap(find.byTooltip('Up to Books'));
      await tester.pumpAndSettle();
      expect(listed(tester), ['Novels', 'loose']);
      await go(tester, 'Novels');
      await tester.tap(find.byTooltip('Unpin Novels'));
      await tester.pumpAndSettle();
      expect(side('Novels'), findsNothing);
    }, variant: windows);

    testWidgets('a chosen folder is taken off the list, with Undo', (
      tester,
    ) async {
      final source = await open(tester);
      await go(tester, 'Books');
      source.roots = [source.roots.last];
      await tester.tap(find.byTooltip('Take Books off the list'));
      await tester.pumpAndSettle();
      expect(side('Books'), findsNothing);
      expect(find.textContaining('Books is off the list'), findsOneWidget);
      source.roots = const [
        StorageRoot('/pc/Downloads', StorageKind.folder),
        StorageRoot('/pc/Books', StorageKind.folder),
      ];
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(side('Books'), findsOneWidget);
    }, variant: windows);

    testWidgets('Add a folder asks Windows for one', (tester) async {
      final source = await open(tester);
      source.roots = [
        ...source.roots,
        const StorageRoot('/pc/Work', StorageKind.folder),
      ];
      await tester.tap(side('Add a folder'));
      await tester.pumpAndSettle();
      expect(source.requests, 1);
      expect(side('Work'), findsOneWidget);
    }, variant: windows);

    testWidgets('Home has no details, and Recent stays put', (tester) async {
      await open(
        tester,
        window: const Size(1120, 1000),
        recent: [for (var i = 0; i < 30; i++) row('/pc/Books/$i.pdf')],
      );
      expect(find.byType(PdfDetails), findsNothing);
      expect(find.text('Sign'), findsOneWidget);
      expect(find.text('Recognise text'), findsNothing);
      expect(
        find.byWidgetPredicate(
          (w) => w is ListView && w.scrollDirection == Axis.horizontal,
        ),
        findsNothing,
      );
    }, variant: windows);

    testWidgets('Open a PDF takes one from anywhere', (tester) async {
      final source = await open(tester)
        ..chosenPdf = '/elsewhere/c.pdf';
      await tester.tap(find.byTooltip('Open a PDF (Ctrl+O)'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(OpenDocumentScreen), findsOneWidget);
      expect(source.chosenPdf, '/elsewhere/c.pdf');
    }, variant: windows);

    testWidgets('New PDF has its ways in a menu', (tester) async {
      await open(tester);
      await tester.tap(find.text('New PDF'));
      await tester.pumpAndSettle();
      expect(find.text('Choose photos'), findsOneWidget);
      await tester.tap(find.widgetWithText(MenuItemButton, 'Combine PDFs'));
      await tester.pumpAndSettle();
      expect(find.byType(CombineScreen), findsOneWidget);
    }, variant: windows);

    testWidgets('files saved meanwhile are listed on the way back', (
      tester,
    ) async {
      final source = await open(tester);
      await go(tester, 'All PDFs');
      // Only its picture fits, beside the details.
      await tester.tap(find.byIcon(WindowsIcons.add).last);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(MenuItemButton, 'Combine PDFs'));
      await tester.pumpAndSettle();
      source.pdfsOnDevice = [pdf('/pc/Books/loose.pdf')];
      Navigator.of(tester.element(find.byType(CombineScreen))).pop();
      await tester.pumpAndSettle();
      expect(listed(tester), ['loose']);
    }, variant: windows);

    testWidgets("What's new has the notes for Windows", (tester) async {
      PackageInfo.setMockInitialValues(
        appName: 'PageWick',
        packageName: 'pagewick',
        version: '0.1.0-beta.1',
        buildNumber: '1',
        buildSignature: '',
      );
      await open(tester);
      await go(tester, 'Settings');
      // At the end of the list, and the changelog is read from a real file.
      await tester.drag(find.byType(Scrollable).last, const Offset(0, -3000));
      final row = find.text('0.1.0-beta.1', skipOffstage: false);
      await pumpUntilFound(tester, row);
      await tester.ensureVisible(row);
      await tester.pumpAndSettle();
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(find.text("What's new in 0.1.0-beta.1"), findsOneWidget);
      expect(find.text('Made for Windows'), findsOneWidget);
    }, variant: windows);

    testWidgets('Settings is a place in the window', (tester) async {
      await open(tester);
      await go(tester, 'Settings');
      expect(find.text('Accent colour'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      await go(tester, 'All PDFs');
      expect(listed(tester), hasLength(3));
    }, variant: windows);
  });

  group('the table', () {
    testWidgets('sorts by the column clicked', (tester) async {
      await open(tester);
      await go(tester, 'All PDFs');
      await tester.tap(inTable('Name'));
      await tester.pumpAndSettle();
      expect(listed(tester), ['a', 'b', 'loose']);
      await tester.tap(inTable('Size'));
      await tester.pumpAndSettle();
      expect(listed(tester).first, 'a');
      await tester.tap(inTable('Changed'));
      await tester.pumpAndSettle();
      expect(listed(tester), ['b', 'loose', 'a']);
    }, variant: windows);

    testWidgets('a click selects, another opens', (tester) async {
      await open(tester, recent: [row('/pc/Books/loose.pdf', page: 4)]);
      await go(tester, 'All PDFs');
      expect(find.textContaining('Choose a PDF to see it'), findsOneWidget);
      await tester.tap(inTable('loose'));
      await tester.pumpAndSettle();
      expect(inDetails('Page 4 of 10'), findsOneWidget);
      expect(inDetails('10 pages, 2.0 KB'), findsOneWidget);
      expect(inDetails('Continue reading'), findsOneWidget);
      // Another PDF is another first click.
      await tester.tap(inTable('a'));
      await tester.pumpAndSettle();
      expect(inDetails('Open'), findsOneWidget);
      expect(find.byType(OpenDocumentScreen), findsNothing);
      await tester.tap(inTable('a'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(OpenDocumentScreen), findsOneWidget);
    }, variant: windows);

    testWidgets('Ctrl adds to the selection, and Escape ends it', (
      tester,
    ) async {
      await open(tester);
      await go(tester, 'All PDFs');
      await tester.tap(inTable('a'));
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.tap(inTable('b'));
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(selected(tester), ['a', 'b']);
      expect(inDetails('2 selected'), findsOneWidget);
      expect(inDetails('6.0 KB in all'), findsOneWidget);
      expect(inDetails('Combine'), findsOneWidget);
      expect(inDetails('Sign'), findsNothing);
      await press(tester, LogicalKeyboardKey.escape);
      expect(selected(tester), isEmpty);
      await press(tester, LogicalKeyboardKey.keyA, control: true);
      expect(selected(tester), hasLength(3));
      // A plain click is one PDF again, and another place none.
      await tester.tap(inTable('loose'));
      await tester.pumpAndSettle();
      expect(selected(tester), ['loose']);
      await go(tester, 'Books');
      expect(selected(tester), isEmpty);
    }, variant: windows);

    testWidgets('Ctrl+F searches from anywhere, in subfolders too', (
      tester,
    ) async {
      await open(tester);
      await press(tester, LogicalKeyboardKey.keyF, control: true);
      tester.testTextInput.enterText('LOO');
      await tester.pumpAndSettle();
      expect(listed(tester), ['loose']);
      // A new place starts with everything.
      await go(tester, 'Books');
      expect(listed(tester), ['Novels', 'loose']);
      await tester.enterText(find.byType(TextField), 'a');
      await tester.pumpAndSettle();
      expect(listed(tester), ['a']);
      await tester.enterText(find.byType(TextField), 'nothing');
      await tester.pumpAndSettle();
      expect(find.text('No PDFs match "nothing".'), findsOneWidget);
    }, variant: windows);

    testWidgets('typing on Home searches every PDF', (tester) async {
      await open(tester);
      await tester.tap(find.byType(TextField));
      await tester.pump();
      tester.testTextInput.enterText('lo');
      await tester.pumpAndSettle();
      expect(listed(tester), ['loose']);
      // The field keeps the focus, for the next letter.
      tester.testTextInput.enterText('loo');
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextField, 'loo'), findsOneWidget);
      expect(listed(tester), ['loose']);
    }, variant: windows);

    testWidgets('the grid selects and opens the same way', (tester) async {
      await open(tester);
      await go(tester, 'All PDFs');
      await tester.tap(find.byTooltip('Show as grid'));
      await tester.pumpAndSettle();
      expect(find.byType(PdfGridCard), findsNWidgets(3));
      await tester.tap(find.byType(PdfGridCard).first);
      await tester.pumpAndSettle();
      expect(selected(tester), ['b']);
      await tester.tap(find.byType(PdfGridCard).first);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(OpenDocumentScreen), findsOneWidget);
      // In a tab, not over the library.
      final container = ProviderScope.containerOf(
        tester.element(find.byType(OpenDocumentScreen)),
      );
      expect(
        container.read(pdfTabsProvider).pdfs.single.path,
        '/pc/Downloads/b.pdf',
      );
    }, variant: windows);

    testWidgets('dates are today, yesterday, or the day', (tester) async {
      final l10n = AppLocalizationsEn();
      final now = DateTime(2026, 3, 1, 9);
      expect(changedOn(l10n, DateTime(2026, 3, 1, 1), now), 'Today');
      expect(changedOn(l10n, DateTime(2026, 2, 28, 23), now), 'Yesterday');
      expect(changedOn(l10n, DateTime(2026, 2, 27), now), 'Feb 27');
      expect(changedOn(l10n, DateTime(2025, 12, 31), now), 'Dec 31, 2025');
    });
  });

  group('a tool on Home asks for a PDF', () {
    final dialog = find.byType(ChoosePdfDialog);

    Future<FakeDocumentSource> ask(
      WidgetTester tester, {
      String tool = 'Organise pages',
      List<Document> recent = const [],
      List<PdfFileInfo>? pdfs,
      List<StorageRoot>? roots,
    }) async {
      final source = roots == null
          ? await open(tester, recent: recent, pdfs: pdfs)
          : await open(tester, recent: recent, pdfs: pdfs, roots: roots);
      await tester.scrollUntilVisible(
        find.text(tool),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text(tool));
      await tester.pumpAndSettle();
      expect(dialog, findsOneWidget);
      expect(find.byType(BottomSheet), findsNothing);
      return source;
    }

    List<String> names(WidgetTester tester) => [
      for (final row in tester.widgetList<PdfChoiceRow>(
        find.byType(PdfChoiceRow),
      ))
        row.pdf.name,
    ];
    List<String> chosen(WidgetTester tester) => [
      for (final row in tester.widgetList<PdfChoiceRow>(
        find.byType(PdfChoiceRow),
      ))
        if (row.chosen) row.pdf.name,
    ];
    String opened(WidgetTester tester) => ProviderScope.containerOf(
      tester.element(find.byType(OpenDocumentScreen)),
    ).read(pdfTabsProvider).pdfs.single.path;

    Future<void> opens(WidgetTester tester) async {
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(dialog, findsNothing);
      expect(find.byType(OpenDocumentScreen), findsOneWidget);
    }

    testWidgets('recent ones first, then the others, each once', (
      tester,
    ) async {
      await ask(
        tester,
        recent: [row('/pc/Books/loose.pdf'), row('/elsewhere/c.pdf')],
      );
      expect(find.text('Choose a PDF to organise'), findsOneWidget);
      expect(names(tester).take(2).toSet(), {'loose.pdf', 'c.pdf'});
      expect(names(tester).skip(2), ['b.pdf', 'a.pdf']);
      expect(find.text('Other PDFs'), findsOneWidget);
      expect(chosen(tester), isEmpty);
    }, variant: windows);

    testWidgets('a click chooses, and the button takes it', (tester) async {
      await ask(tester);
      final button = find.widgetWithText(FilledButton, 'Choose');
      expect(tester.widget<FilledButton>(button).onPressed, isNull);
      await tester.tap(find.byType(PdfChoiceRow).at(1));
      await tester.pumpAndSettle();
      expect(chosen(tester), ['loose.pdf']);
      await tester.tap(button);
      await opens(tester);
      expect(opened(tester), '/pc/Books/loose.pdf');
    }, variant: windows);

    testWidgets('two clicks take it', (tester) async {
      await ask(tester);
      await tester.tap(find.byType(PdfChoiceRow).first);
      await tester.pump();
      await tester.tap(find.byType(PdfChoiceRow).first);
      await opens(tester);
      expect(opened(tester), '/pc/Downloads/b.pdf');
    }, variant: windows);

    testWidgets('typing finds one, and Enter takes it', (tester) async {
      await ask(tester);
      tester.testTextInput.enterText('LOO');
      await tester.pumpAndSettle();
      expect(names(tester), ['loose.pdf']);
      expect(chosen(tester), ['loose.pdf']);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await opens(tester);
      expect(opened(tester), '/pc/Books/loose.pdf');
    }, variant: windows);

    testWidgets('nothing found, so nothing to take', (tester) async {
      await ask(tester);
      tester.testTextInput.enterText('nothing');
      await tester.pumpAndSettle();
      expect(find.text('No PDFs match "nothing".'), findsOneWidget);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(dialog, findsOneWidget);
    }, variant: windows);

    testWidgets('the arrows choose, after a click too, and the list follows', (
      tester,
    ) async {
      await ask(
        tester,
        pdfs: [for (var i = 1; i <= 28; i++) pdf('/pc/Books/$i.pdf', day: i)],
      );
      await press(tester, LogicalKeyboardKey.arrowDown);
      expect(chosen(tester), ['28.pdf']);
      await press(tester, LogicalKeyboardKey.arrowUp);
      expect(chosen(tester), ['28.pdf']);
      await tester.tap(find.byType(PdfChoiceRow).at(2));
      await tester.pumpAndSettle();
      await press(tester, LogicalKeyboardKey.arrowDown);
      expect(chosen(tester), ['25.pdf']);
      for (var i = 0; i < 4; i++) {
        await press(tester, LogicalKeyboardKey.pageDown);
      }
      expect(chosen(tester), ['1.pdf']);
      final last = tester.getRect(
        find.byWidgetPredicate((w) => w is PdfChoiceRow && w.chosen),
      );
      final list = tester.getRect(
        find.descendant(of: dialog, matching: find.byType(ListView)),
      );
      expect(last.bottom, lessThanOrEqualTo(list.bottom + 0.5));
      expect(last.top, greaterThanOrEqualTo(list.top));
    }, variant: windows);

    testWidgets('one from anywhere; cancelling goes back to the list', (
      tester,
    ) async {
      final source = await ask(tester);
      final browse = find.descendant(
        of: dialog,
        matching: find.text('Browse folders'),
      );
      await tester.tap(browse);
      await tester.pumpAndSettle();
      expect(dialog, findsOneWidget);
      source.chosenPdf = '/elsewhere/c.pdf';
      await tester.tap(browse);
      await opens(tester);
      expect(opened(tester), '/elsewhere/c.pdf');
    }, variant: windows);

    testWidgets('each tool says what for, and Escape leaves it', (
      tester,
    ) async {
      for (final (tool, title) in [
        ('Sign', 'Choose a PDF to sign'),
        ('Fill in form', 'Choose a form to fill in'),
        ('Extract or split', 'Choose a PDF to extract from or split'),
        ('Compress PDF', 'Choose a PDF to compress'),
        ('Share PDF', 'Choose a PDF to share'),
      ]) {
        await ask(tester, tool: tool);
        expect(find.text(title), findsOneWidget);
        await press(tester, LogicalKeyboardKey.escape);
        expect(dialog, findsNothing);
      }
    }, variant: windows);

    testWidgets('without folders, it offers to choose one', (tester) async {
      await ask(tester, roots: const [], pdfs: const []);
      expect(
        find.descendant(of: dialog, matching: find.text('Choose a folder')),
        findsOneWidget,
      );
    }, variant: windows);
  });

  group('the keyboard', () {
    /// 0.pdf to 39.pdf, with names that sort in that order.
    List<PdfFileInfo> many() => [
      for (var i = 10; i < 50; i++) pdf('/pc/Downloads/$i.pdf'),
    ];

    testWidgets('the arrows select, Shift adds and Ctrl only moves', (
      tester,
    ) async {
      await open(tester);
      await go(tester, 'All PDFs');
      expect(framed(tester), isNull);
      await press(tester, LogicalKeyboardKey.arrowDown);
      expect(selected(tester), ['b']);
      expect(framed(tester), 'b');
      await press(tester, LogicalKeyboardKey.arrowDown);
      expect(selected(tester), ['loose']);
      await press(tester, LogicalKeyboardKey.arrowDown, shift: true);
      expect(selected(tester), ['loose', 'a']);
      // The end stays the end, and the other way it starts from the same.
      await press(tester, LogicalKeyboardKey.arrowDown, shift: true);
      await press(tester, LogicalKeyboardKey.home, shift: true);
      expect(selected(tester), ['b', 'loose']);
      await press(tester, LogicalKeyboardKey.end, control: true);
      expect(selected(tester), ['b', 'loose']);
      expect(framed(tester), 'a');
      await press(tester, LogicalKeyboardKey.space, control: true);
      expect(selected(tester), ['b', 'loose', 'a']);
      await press(tester, LogicalKeyboardKey.space);
      expect(selected(tester), ['a']);
      // Sideways there's nowhere to go.
      await press(tester, LogicalKeyboardKey.arrowLeft);
      await press(tester, LogicalKeyboardKey.arrowUp);
      expect(selected(tester), ['loose']);
      // A click takes the frame away, and the keys go on from there.
      await tester.tap(inTable('b'));
      await tester.pumpAndSettle();
      expect(framed(tester), isNull);
      await press(tester, LogicalKeyboardKey.arrowDown);
      expect(selected(tester), ['loose']);
    }, variant: windows);

    testWidgets('Enter opens the one with the frame', (tester) async {
      await open(tester);
      await go(tester, 'All PDFs');
      // None yet.
      await press(tester, LogicalKeyboardKey.enter);
      expect(openTabs(tester), 0);
      await press(tester, LogicalKeyboardKey.arrowDown);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(OpenDocumentScreen), findsOneWidget);
    }, variant: windows);

    testWidgets('Tab comes to the list as a whole, and leaves it', (
      tester,
    ) async {
      await open(tester);
      await go(tester, 'All PDFs');
      Focus.of(
        tester.element(
          find.descendant(
            of: find.byType(PdfTable),
            matching: find.text('Changed'),
          ),
        ),
      ).requestFocus();
      await tester.pump();
      await press(tester, LogicalKeyboardKey.tab);
      expect(framed(tester), 'b');
      expect(selected(tester), isEmpty);
      await press(tester, LogicalKeyboardKey.tab);
      expect(framed(tester), isNull);
    }, variant: windows);

    testWidgets('folders are gone through too, and up again', (tester) async {
      await open(tester);
      await go(tester, 'Books');
      await press(tester, LogicalKeyboardKey.arrowDown);
      expect(framed(tester), 'Novels');
      expect(selected(tester), isEmpty);
      await press(tester, LogicalKeyboardKey.arrowDown, shift: true);
      expect(selected(tester), ['loose']);
      await press(tester, LogicalKeyboardKey.arrowUp);
      await press(tester, LogicalKeyboardKey.enter);
      expect(listed(tester), ['a']);
      for (final (key, alt) in [
        (LogicalKeyboardKey.backspace, false),
        (LogicalKeyboardKey.arrowUp, true),
        (LogicalKeyboardKey.arrowLeft, true),
      ]) {
        await press(tester, key, alt: alt);
        expect(listed(tester), ['Novels', 'loose'], reason: '$key');
        // On the folder that was left.
        expect(framed(tester), 'Novels');
        await press(tester, LogicalKeyboardKey.enter);
        expect(listed(tester), ['a']);
      }
      await tester.tap(inTable('a'), buttons: kBackMouseButton);
      await tester.pumpAndSettle();
      expect(listed(tester), ['Novels', 'loose']);
      // Not out of a chosen folder.
      await press(tester, LogicalKeyboardKey.backspace);
      expect(listed(tester), ['Novels', 'loose']);
    }, variant: windows);

    testWidgets('a long list scrolls along', (tester) async {
      await open(tester, pdfs: many());
      await go(tester, 'All PDFs');
      await tester.tap(inTable('Name'));
      await tester.pumpAndSettle();
      final list = find.descendant(
        of: find.byType(PdfTable),
        matching: find.byType(ListView),
      );
      void inSight(String name) {
        final place = tester.getRect(list);
        final row = tester.getRect(inTable(name));
        expect(row.top, greaterThanOrEqualTo(place.top), reason: name);
        expect(row.bottom, lessThanOrEqualTo(place.bottom), reason: name);
        expect(selected(tester), [name]);
      }

      await press(tester, LogicalKeyboardKey.arrowDown);
      await press(tester, LogicalKeyboardKey.end);
      inSight('49');
      await press(tester, LogicalKeyboardKey.home);
      inSight('10');
      await press(tester, LogicalKeyboardKey.pageDown);
      final page = int.parse(selected(tester).single) - 10;
      expect(page, greaterThan(5));
      inSight('${10 + page}');
      await press(tester, LogicalKeyboardKey.pageDown);
      inSight('${10 + 2 * page}');
      await press(tester, LogicalKeyboardKey.pageUp);
      inSight('${10 + page}');
      await press(tester, LogicalKeyboardKey.pageUp);
      inSight('10');
    }, variant: windows);

    testWidgets('the grid goes in every direction', (tester) async {
      await open(
        tester,
        pdfs: many(),
        prefs: {'allPdfsGrid': true, 'allPdfsSort': 'name'},
      );
      await go(tester, 'All PDFs');
      final top = tester.getTopLeft(find.byType(PdfGridCard).first).dy;
      final columns = tester
          .widgetList(find.byType(PdfGridCard))
          .indexed
          .where(
            (card) =>
                tester.getTopLeft(find.byType(PdfGridCard).at(card.$1)).dy ==
                top,
          )
          .length;
      expect(columns, greaterThan(2));
      Future<void> goes(LogicalKeyboardKey key, int to) async {
        await press(tester, key);
        expect(selected(tester), ['${10 + to}'], reason: '$key');
        expect(framed(tester), '${10 + to}.pdf');
      }

      await goes(LogicalKeyboardKey.arrowDown, 0);
      await goes(LogicalKeyboardKey.arrowRight, 1);
      await goes(LogicalKeyboardKey.arrowDown, 1 + columns);
      await goes(LogicalKeyboardKey.arrowLeft, columns);
      await goes(LogicalKeyboardKey.arrowUp, 0);
      await goes(LogicalKeyboardKey.arrowUp, 0);
      await goes(LogicalKeyboardKey.arrowLeft, 0);
      await goes(LogicalKeyboardKey.end, 39);
      await goes(LogicalKeyboardKey.arrowRight, 39);
      await goes(LogicalKeyboardKey.arrowDown, 39);
      final card = tester.getRect(find.byType(PdfGridCard).last);
      expect(
        card.bottom,
        lessThanOrEqualTo(tester.getRect(find.byType(CustomScrollView)).bottom),
      );
      await goes(LogicalKeyboardKey.home, 0);
    }, variant: windows);

    testWidgets('from the search box to what it found', (tester) async {
      await open(tester);
      for (final key in [
        LogicalKeyboardKey.arrowDown,
        LogicalKeyboardKey.enter,
      ]) {
        await go(tester, 'All PDFs');
        await tester.enterText(find.byType(TextField), 'lo');
        await tester.pumpAndSettle();
        // These are the box's own while typing.
        await press(tester, LogicalKeyboardKey.keyA, control: true);
        await press(tester, LogicalKeyboardKey.delete);
        await press(tester, LogicalKeyboardKey.backspace);
        expect(selected(tester), isEmpty);
        expect(find.byType(AlertDialog), findsNothing);
        if (key == LogicalKeyboardKey.enter) {
          await tester.testTextInput.receiveAction(TextInputAction.done);
          await tester.pumpAndSettle();
        } else {
          await press(tester, key);
        }
        expect(selected(tester), [listed(tester).first]);
        expect(framed(tester), listed(tester).first);
        await go(tester, 'Home');
      }
    }, variant: windows);

    testWidgets('Delete asks, and the next one is there after it', (
      tester,
    ) async {
      final source = await open(tester);
      await go(tester, 'All PDFs');
      // Nothing selected, nothing asked.
      await press(tester, LogicalKeyboardKey.delete);
      expect(find.byType(AlertDialog), findsNothing);
      await press(tester, LogicalKeyboardKey.arrowDown);
      await press(tester, LogicalKeyboardKey.delete);
      expect(find.byType(AlertDialog), findsOneWidget);
      source.pdfsOnDevice = [
        for (final pdf in source.pdfsOnDevice)
          if (pdf.name != 'b.pdf') pdf,
      ];
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Delete'),
        ),
      );
      await tester.pumpAndSettle();
      expect(source.trashRequests.single, ['/pc/Downloads/b.pdf']);
      expect(listed(tester), ['loose', 'a']);
      await press(tester, LogicalKeyboardKey.space);
      expect(selected(tester), ['loose']);
    }, variant: windows);
  });

  group('the mouse', () {
    testWidgets('Shift selects as far as the click', (tester) async {
      await open(tester);
      await go(tester, 'All PDFs');
      Future<void> shiftClick(String name) async {
        await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        await tester.tap(inTable(name));
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        await tester.pumpAndSettle();
      }

      // From nowhere it's only that one.
      await shiftClick('loose');
      expect(selected(tester), ['loose']);
      await shiftClick('a');
      expect(selected(tester), ['loose', 'a']);
      // Still from the first.
      await shiftClick('b');
      expect(selected(tester), ['b', 'loose']);
    }, variant: windows);

    testWidgets('the right button has a menu for a PDF', (tester) async {
      await open(tester);
      await go(tester, 'All PDFs');
      await rightClick(tester, inTable('loose'));
      expect(selected(tester), ['loose']);
      expect(inMenu(tester), [
        'Open',
        'Add to favourites',
        'Sign',
        'Organise',
        'Compress',
        'Share',
        'Move',
        'Delete',
      ]);
      // At the pointer.
      expect(
        tester.getTopLeft(find.byType(MenuItemButton).first).dy -
            tester.getCenter(inTable('loose')).dy,
        inInclusiveRange(0, 12),
      );
      await press(tester, LogicalKeyboardKey.escape);
      expect(find.byType(MenuItemButton), findsNothing);
      expect(selected(tester), ['loose']);
      await rightClick(tester, inTable('loose'));
      await tester.tap(find.widgetWithText(MenuItemButton, 'Delete'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
    }, variant: windows);

    testWidgets('and for several, or another one', (tester) async {
      await open(tester);
      await go(tester, 'All PDFs');
      await press(tester, LogicalKeyboardKey.arrowDown);
      await press(tester, LogicalKeyboardKey.arrowDown, shift: true);
      await rightClick(tester, inTable('loose'));
      expect(selected(tester), ['b', 'loose']);
      expect(inMenu(tester), ['Combine', 'Share', 'Move', 'Delete']);
      await press(tester, LogicalKeyboardKey.escape);
      await rightClick(tester, inTable('a'));
      expect(selected(tester), ['a']);
      expect(inMenu(tester).first, 'Open');
    }, variant: windows);

    testWidgets("a folder's menu pins it, or takes it off the list", (
      tester,
    ) async {
      await open(tester);
      await go(tester, 'Books');
      await rightClick(tester, inTable('Novels'));
      expect(inMenu(tester), ['Open', 'Pin Novels']);
      await tester.tap(find.text('Pin Novels'));
      await tester.pumpAndSettle();
      expect(side('Novels'), findsOneWidget);
      await rightClick(tester, side('Novels'));
      expect(inMenu(tester), ['Open', 'Unpin Novels']);
      await tester.tap(find.text('Open').last);
      await tester.pumpAndSettle();
      expect(listed(tester), ['a']);
      await rightClick(tester, side('Books'));
      expect(inMenu(tester), ['Open', 'Take Books off the list']);
    }, variant: windows);

    testWidgets('taking a folder off the list leaves the place alone, unless '
        'it was in there', (tester) async {
      final source = await open(tester);
      await go(tester, 'Books');
      await tester.tap(inTable('Novels'));
      await tester.pumpAndSettle();
      final all = source.roots;
      source.roots = [all.first];
      await rightClick(tester, side('Downloads'));
      await tester.tap(find.text('Take Downloads off the list'));
      await tester.pumpAndSettle();
      expect(side('Downloads'), findsNothing);
      expect(listed(tester), ['a']);
      expect(find.byTooltip('Up to Books'), findsOneWidget);
      source.roots = [all.last];
      await rightClick(tester, side('Books'));
      await tester.tap(find.text('Take Books off the list'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Up to Books'), findsNothing);
      expect(find.byType(PdfTable), findsOneWidget);
    }, variant: windows);

    testWidgets('the Menu key opens it where the keyboard is', (tester) async {
      await open(tester);
      await go(tester, 'Books');
      await press(tester, LogicalKeyboardKey.end);
      await press(tester, LogicalKeyboardKey.contextMenu);
      expect(inMenu(tester), contains('Add to favourites'));
      expect(
        tester.getTopLeft(find.byType(MenuItemButton).first).dy,
        greaterThan(tester.getTopLeft(inTable('loose')).dy),
      );
      await press(tester, LogicalKeyboardKey.escape);
      // The first choice has the focus, and the keyboard comes back after.
      await press(tester, LogicalKeyboardKey.home);
      await press(tester, LogicalKeyboardKey.f10, shift: true);
      expect(inMenu(tester), ['Open', 'Pin Novels']);
      await press(tester, LogicalKeyboardKey.arrowDown);
      await press(tester, LogicalKeyboardKey.enter);
      expect(side('Novels'), findsOneWidget);
      await press(tester, LogicalKeyboardKey.end);
      expect(selected(tester), ['loose']);
    }, variant: windows);

    testWidgets("Home's cards have one too", (tester) async {
      await open(
        tester,
        recent: [
          row('/pc/Books/loose.pdf', page: 4),
          row('/pc/Downloads/b.pdf', page: 2),
        ],
      );
      for (final name in ['loose', 'b']) {
        await rightClick(tester, find.text(name));
        expect(inMenu(tester), [
          'Open',
          'Add to favourites',
          'Remove from Recent',
        ]);
        await press(tester, LogicalKeyboardKey.escape);
      }
      await rightClick(tester, find.text('b'));
      await tester.tap(find.text('Remove from Recent'));
      await tester.pumpAndSettle();
      expect(find.text('b'), findsNothing);
    }, variant: windows);
  });

  group('details', () {
    testWidgets('a deleted PDF leaves the list and the panel', (tester) async {
      final source = await open(tester);
      await go(tester, 'All PDFs');
      await tester.tap(inTable('b'));
      await tester.pumpAndSettle();
      await tester.tap(inDetails('Delete'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Recycle Bin'), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Delete'),
        ),
      );
      await tester.pumpAndSettle();
      expect(source.pdfsOnDevice, hasLength(2));
      expect(listed(tester), ['loose', 'a']);
      expect(selected(tester), isEmpty);
    }, variant: windows);

    testWidgets("an open PDF's tab goes where the PDF goes", (tester) async {
      await open(tester);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(LibraryWindow)),
      );
      OpenTabs state() => container.read(pdfTabsProvider);
      // Kept behind the library, so that nothing is read.
      container.read(pdfTabsProvider.notifier)
        ..open('/pc/Downloads/b.pdf')
        ..show(state().library);
      await tester.pumpAndSettle();
      await go(tester, 'All PDFs');
      await tester.tap(inTable('b'));
      await tester.pumpAndSettle();
      await tester.tap(inDetails('Move'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Books').last);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Move'));
      await tester.pumpAndSettle();
      expect(state().pdfs.single.path, '/pc/Books/b.pdf');

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(state().pdfs.single.path, '/pc/Downloads/b.pdf');

      // Another one first: on a fast PC, b's two clicks would be a double one.
      await tester.tap(inTable('a'));
      await tester.pumpAndSettle();
      await tester.tap(inTable('b'));
      await tester.pumpAndSettle();
      await tester.tap(inDetails('Delete'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Delete'),
        ),
      );
      await tester.pumpAndSettle();
      expect(state().pdfs, isEmpty);
    }, variant: windows);

    testWidgets('sharing keeps the PDF selected', (tester) async {
      final shared = <String>[];
      await open(
        tester,
        overrides: [
          shareFilesProvider.overrideWithValue((files) async {
            shared.addAll([for (final file in files) file.path]);
          }),
        ],
      );
      await go(tester, 'All PDFs');
      await tester.tap(inTable('b'));
      await tester.pumpAndSettle();
      await tester.tap(inDetails('Share'));
      await tester.pumpAndSettle();
      expect(shared, ['/pc/Downloads/b.pdf']);
      expect(selected(tester), ['b']);
    }, variant: windows);

    testWidgets('a PDF that changed or went is followed', (tester) async {
      final source = await open(tester);
      await go(tester, 'All PDFs');
      await tester.tap(inTable('b'));
      await tester.pumpAndSettle();
      source.pdfsOnDevice = [pdf('/pc/Downloads/b.pdf', size: 10240, day: 5)];
      await press(tester, LogicalKeyboardKey.f5);
      expect(inDetails('10 KB'), findsOneWidget);
      source.pdfsOnDevice = [pdf('/pc/Books/loose.pdf')];
      await press(tester, LogicalKeyboardKey.f5);
      expect(selected(tester), isEmpty);
    }, variant: windows);

    testWidgets('open over the list in a narrower window', (tester) async {
      await open(tester, window: const Size(700, 600));
      // The side shows icons alone.
      expect(side('All PDFs'), findsNothing);
      await tester.tap(find.byIcon(WindowsIcons.pdf));
      await tester.pumpAndSettle();
      expect(find.byType(PdfDetails), findsNothing);
      await tester.tap(inTable('b'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Show details'));
      await tester.pumpAndSettle();
      expect(inDetails('Open'), findsOneWidget);
    }, variant: windows);
  });

  group('Settings', () {
    Color primary(WidgetTester tester) =>
        Theme.of(tester.element(find.byType(LibraryWindow)))
            .colorScheme
            .primary;

    Future<void> choose(WidgetTester tester, String now, String then) async {
      await tester.tap(find.text(now));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(MenuItemButton, then));
      await tester.pumpAndSettle();
    }

    testWidgets('Windows is told about the theme too', (tester) async {
      final told = <bool>[];
      await open(
        tester,
        prefs: {'themeMode': 'light'},
        overrides: [setWindowDarkProvider.overrideWithValue(told.add)],
      );
      await go(tester, 'Settings');
      await choose(tester, 'Light', 'Dark');
      final context = tester.element(find.byType(LibraryWindow));
      expect(Theme.of(context).brightness, Brightness.dark);
      expect((told.first, told.last), (false, true));
    }, variant: windows);

    testWidgets("the accent is Windows' until another is chosen", (
      tester,
    ) async {
      const pink = (light: Color(0xFF8E0055), dark: Color(0xFFFFB0D8));
      await open(
        tester,
        prefs: {'themeMode': 'light'},
        overrides: [systemAccentProvider.overrideWithValue(pink)],
      );
      expect(primary(tester), pink.light);
      await go(tester, 'Settings');
      await choose(tester, 'Windows colour', 'Teal');
      expect(primary(tester), ExpressiveColour.teal.light.primary);
      final settings = ProviderScope.containerOf(
        tester.element(find.byType(LibraryWindow)),
      ).read(settingsStoreProvider);
      expect(settings.accent, ExpressiveColour.teal);
      await choose(tester, 'Teal', 'Windows colour');
      expect(primary(tester), pink.light);
      expect(settings.accent, isNull);
    }, variant: windows);

    testWidgets('reading choices are made on their rows', (tester) async {
      await open(tester);
      await go(tester, 'Settings');
      // The phone's style and its colours aren't here.
      expect(find.text('Style'), findsNothing);
      await choose(tester, 'Normal', 'Sepia');
      expect(find.text('Sepia'), findsOneWidget);
      final settings = ProviderScope.containerOf(
        tester.element(find.byType(LibraryWindow)),
      ).read(settingsStoreProvider);
      // Nearly every window is wide, so it's off until it's wanted.
      expect(settings.twoPagesWhenWide, isFalse);
      await tester.tap(find.text('Two pages side by side'));
      await tester.pumpAndSettle();
      expect(settings.twoPagesWhenWide, isTrue);
    }, variant: windows);
  });

  for (final (name, window) in [
    ('first', const Size(1120, 640)),
    ('narrow', const Size(700, 500)),
    ('small', const Size(500, 400)),
    ('full screen', const Size(1920, 1000)),
  ]) {
    for (final (scale, dark) in [(1.0, false), (1.0, true), (2.0, false)]) {
      testWidgets('fits a $name window at ${scale * 100}% text'
          '${dark ? ', dark' : ''}', (tester) async {
        await open(
          tester,
          window: window,
          textScale: scale,
          prefs: {'themeMode': dark ? 'dark' : 'light'},
          recent: [
            row('/pc/Books/loose.pdf', page: 4, favourite: true),
            row('/pc/Books/A rather long name for a PDF.pdf'),
          ],
        );
        final semantics = tester.ensureSemantics();
        Future<void> check() async {
          expect(tester.takeException(), isNull);
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          await expectLater(tester, meetsGuideline(textContrastGuideline));
        }

        await check();
        await tester.tap(find.byIcon(WindowsIcons.settings));
        await tester.pumpAndSettle();
        await check();
        await press(tester, LogicalKeyboardKey.keyF, control: true);
        await check();
        await tester.tap(inTable('loose'));
        await tester.pumpAndSettle();
        await check();
        if (find.byTooltip('Show details').evaluate().isNotEmpty) {
          await tester.tap(find.byTooltip('Show details'));
          await tester.pumpAndSettle();
          await check();
        }
        semantics.dispose();
      }, variant: windows);
    }
  }

  testWidgets('Android keeps its own library', (tester) async {
    await open(tester);
    expect(find.byType(LibraryWindow), findsNothing);
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.byType(TabStrip), findsNothing);
    expect(find.text('Recognise text'), findsOneWidget);
    await openFoldersTab(tester);
    expect(find.text('Add a folder'), findsNothing);
  });
}
