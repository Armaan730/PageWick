import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pagewick/app/parts/floating_dock.dart';
import 'package:pagewick/core/platform/document_source.dart';
import 'package:pagewick/core/storage/database.dart';
import 'package:pagewick/core/storage/tables.dart';
import 'package:pagewick/features/combine/combine_screen.dart';
import 'package:pagewick/features/library/all_pdfs.dart';
import 'package:pagewick/features/library/folder_cards.dart';
import 'package:pagewick/features/library/folders_tab.dart';
import 'package:pagewick/features/library/home_cards.dart';
import 'package:pagewick/features/library/home_feed.dart';
import 'package:pagewick/features/library/home_tab.dart';
import 'package:pagewick/features/library/letter_rail.dart';
import 'package:pagewick/features/library/pdf_row.dart';

import '../helpers.dart';

/// The library where bars float: the Expressive style's layout.

const _download = '/storage/emulated/0/Download';

Document _doc(String name, {int day = 1, bool favourite = false}) => Document(
  hash: name,
  path: '$_download/$name',
  sourceKind: SourceKind.path,
  displayName: name,
  sizeBytes: 2048,
  mtime: DateTime(2026, 11, 20),
  pageCount: 37,
  isEncrypted: false,
  lastOpenedAt: DateTime(2026, 12, day),
  lastPage: 14,
  isFavorite: favourite,
);

PdfFileInfo _file(String name) => PdfFileInfo(
  path: '$_download/$name',
  name: name,
  sizeBytes: 2048,
  modified: DateTime(2026, 11, 20),
);

Future<void> _start(
  WidgetTester tester, {
  List<Document> recent = const [],
  List<PdfFileInfo>? files,
  Map<String, Object> prefs = const {},
  Size screen = const Size(411, 914),
  FakeScanner? scanner,
}) {
  tester.view.devicePixelRatio = 2.625;
  tester.view.physicalSize = screen * 2.625;
  addTearDown(tester.view.reset);
  return pumpApp(
    tester,
    startOnFolders: false,
    source: FakeDocumentSource()
      ..pdfsOnDevice = files ?? [_file('Atlas.pdf'), _file('Birds.pdf')],
    recent: recent,
    scanner: scanner,
    prefsValues: {'onboardingDone': true, 'appStyle': 'expressive', ...prefs},
  );
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Finder _title(String text) =>
    find.descendant(of: find.byType(AppBar), matching: find.text(text));

void main() {
  testWidgets('the dock goes between the tabs, and says which is on', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await _start(tester);
    expect(_title('PageWick'), findsOneWidget);
    expect(
      tester.getSemantics(find.text('Home')),
      isSemantics(label: 'Home', isSelected: true, isButton: true),
    );
    expect(
      tester.getSemantics(find.byTooltip('Folders')),
      isSemantics(tooltip: 'Folders', isSelected: false, isButton: true),
    );

    await _tap(tester, find.byTooltip('All PDFs'));
    expect(_title('All PDFs'), findsOneWidget);
    expect(find.text('Search 2 PDFs by name'), findsOneWidget);

    await _tap(tester, find.byTooltip('Folders'));
    expect(_title('Folders'), findsOneWidget);
    semantics.dispose();
  });

  group('switching tabs', () {
    double pill(WidgetTester tester, String tab) => tester
        .getSize(
          find.descendant(
            of: find.byWidgetPredicate(
              (widget) => widget is Tooltip && widget.message == tab,
            ),
            matching: find.byType(TextButton),
          ),
        )
        .width;
    double left(WidgetTester tester, Type tab) =>
        tester.getTopLeft(find.byType(tab)).dx;

    testWidgets('the pill grows on the new tab and shrinks on the last', (
      tester,
    ) async {
      await _start(tester);
      final wide = pill(tester, 'Home');
      final narrow = pill(tester, 'Folders');
      expect(wide, greaterThan(narrow + 30));

      await tester.tap(find.byTooltip('Folders'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 30));
      final growing = pill(tester, 'Folders');
      final shrinking = pill(tester, 'Home');
      await tester.pumpAndSettle();
      expect(growing, inExclusiveRange(narrow, pill(tester, 'Folders')));
      expect(shrinking, inExclusiveRange(pill(tester, 'Home'), wide));
    });

    testWidgets('the new tab comes in from the side its button is on', (
      tester,
    ) async {
      await _start(tester);
      await tester.tap(find.byTooltip('Folders'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 20));
      expect(left(tester, FoldersTab), greaterThan(0));
      await tester.pumpAndSettle();
      expect(left(tester, FoldersTab), 0);

      await tester.tap(find.byTooltip('Home'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 20));
      expect(left(tester, HomeTab), lessThan(0));
      await tester.pumpAndSettle();
      expect(left(tester, HomeTab), 0);
    });

    testWidgets('nothing moves when the phone asks for less motion', (
      tester,
    ) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await _start(tester);
      await tester.tap(find.byTooltip('Folders'));
      await tester.pump();
      expect(left(tester, FoldersTab), 0);
      final width = pill(tester, 'Folders');
      await tester.pumpAndSettle();
      expect(pill(tester, 'Folders'), width);
    });

    testWidgets("the tabs aren't built again", (tester) async {
      await _start(tester);
      Widget tab(Type type) =>
          tester.widget(find.byType(type, skipOffstage: false));
      final home = tab(HomeTab), all = tab(AllPdfsTab);
      await _tap(tester, find.byTooltip('All PDFs'));
      // The same widget is what tells Flutter there's nothing to build.
      expect(tab(HomeTab), same(home));
      expect(tab(AllPdfsTab), same(all));
    });

    testWidgets('the dock fits at every step, on a narrow phone with large '
        'text', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await _start(tester, screen: const Size(320, 640));
      for (final tab in ['All PDFs', 'Folders', 'Home', 'All PDFs']) {
        await tester.tap(find.byTooltip(tab));
        for (var i = 0; i < 16; i++) {
          await tester.pump(const Duration(milliseconds: 16));
          expect(tester.takeException(), isNull);
        }
        await tester.pumpAndSettle();
      }
      // Changing again before the last change is done.
      for (final tab in ['Folders', 'Home', 'All PDFs', 'Folders']) {
        await tester.tap(find.byTooltip(tab));
        for (var i = 0; i < 4; i++) {
          await tester.pump(const Duration(milliseconds: 16));
          expect(tester.takeException(), isNull);
        }
      }
      await tester.pumpAndSettle();
      expect(_title('Folders'), findsOneWidget);
    });
  });

  testWidgets('titles are whole on a narrow phone with large text', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _start(tester, screen: const Size(320, 640));
    for (final (tab, title) in [
      (null, 'PageWick'),
      ('All PDFs', 'All PDFs'),
      ('Folders', 'Folders'),
    ]) {
      if (tab != null) await _tap(tester, find.byTooltip(tab));
      final text = tester.renderObject<RenderParagraph>(_title(title));
      expect(
        text.size.width,
        greaterThanOrEqualTo(text.getMaxIntrinsicWidth(double.infinity)),
        reason: title,
      );
    }
  });

  testWidgets('a phone on its side has no title over the search field', (
    tester,
  ) async {
    await _start(tester, screen: const Size(914, 411));
    await _tap(tester, find.byTooltip('All PDFs'));
    expect(_title('All PDFs'), findsNothing);
    expect(find.byTooltip('Sort'), findsOneWidget);
    expect(find.byTooltip('Show as grid'), findsOneWidget);
  });

  group('New PDF', () {
    testWidgets('offers its ways from Home too, and opens the one chosen', (
      tester,
    ) async {
      await _start(tester, scanner: FakeScanner(available: true));
      await _tap(tester, find.byTooltip('New PDF'));
      expect(find.text('Scan with camera'), findsOneWidget);
      expect(find.text('Choose photos'), findsOneWidget);
      await _tap(tester, find.text('Several files into one'));
      expect(find.byType(CombineScreen), findsOneWidget);
    });

    testWidgets('no scanning without Google Play services', (tester) async {
      await _start(tester);
      await _tap(tester, find.byTooltip('New PDF'));
      expect(find.text('Scan with camera'), findsNothing);
      expect(find.text('Choose photos'), findsOneWidget);
    });

    testWidgets('closes with its button, a tap beside it, Back or a tab', (
      tester,
    ) async {
      await _start(tester);
      final menu = find.text('Choose photos');
      for (final close in [
        () => tester.tap(find.byTooltip('Close the New PDF menu')),
        () => tester.tapAt(const Offset(20, 100)),
        () => tester.binding.handlePopRoute(),
      ]) {
        await _tap(tester, find.byTooltip('New PDF'));
        expect(menu, findsOneWidget);
        await close();
        await tester.pumpAndSettle();
        expect(menu, findsNothing);
        expect(_title('PageWick'), findsOneWidget);
      }
      await _tap(tester, find.byTooltip('New PDF'));
      await _tap(tester, find.byTooltip('Folders').last);
      expect(menu, findsNothing);
      expect(_title('Folders'), findsOneWidget);
    });

    testWidgets('it rises out of the button, nearest first, and goes back', (
      tester,
    ) async {
      await _start(tester);
      double seen(String name) => tester
          .widget<FadeTransition>(
            find
                .ancestor(
                  of: find.text(name).last,
                  matching: find.byType(FadeTransition),
                )
                .first,
          )
          .opacity
          .value;
      double turned() =>
          tester.widgetList<MainButton>(find.byType(MainButton)).last.turned;

      await tester.tap(find.byTooltip('New PDF'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(turned(), inExclusiveRange(0, 1));
      expect(seen('Combine PDFs'), greaterThan(seen('Choose photos')));
      expect(seen('Choose photos'), lessThan(1));
      final low = tester.getCenter(find.text('Combine PDFs').last).dy;
      await tester.pumpAndSettle();
      expect(turned(), 1);
      expect(seen('Choose photos'), 1);
      expect(
        tester.getCenter(find.text('Combine PDFs').last).dy,
        lessThan(low),
      );

      await tester.tap(find.byTooltip('Close the New PDF menu'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(turned(), inExclusiveRange(0, 1));
      await tester.pumpAndSettle();
      expect(find.text('Combine PDFs'), findsOneWidget); // Home's tool.
      expect(find.byTooltip('New PDF'), findsOneWidget);
    });

    testWidgets('it opens at once when the phone asks for less motion', (
      tester,
    ) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await _start(tester);
      await tester.tap(find.byTooltip('New PDF'));
      await tester.pump();
      await tester.pump();
      expect(
        tester.widgetList<MainButton>(find.byType(MainButton)).last.turned,
        1,
      );
    });

    testWidgets('its Close is where New PDF was', (tester) async {
      await _start(tester);
      final at = tester.getCenter(find.byTooltip('New PDF'));
      await _tap(tester, find.byTooltip('New PDF'));
      expect(
        tester.getCenter(find.byTooltip('Close the New PDF menu')),
        offsetMoreOrLessEquals(at, epsilon: 0.5),
      );
    });
  });

  group('Home', () {
    testWidgets('the newest PDF is the big card; the others follow', (
      tester,
    ) async {
      await _start(
        tester,
        recent: [
          _doc('Old notes.pdf', day: 1),
          _doc('Novel.pdf', day: 5),
          _doc('Recipes.pdf', day: 3, favourite: true),
        ],
      );
      expect(
        find.descendant(
          of: find.byType(ContinueHero),
          matching: find.text('Novel'),
        ),
        findsOneWidget,
      );
      expect(find.text('Page 14 of 37'), findsOneWidget);
      List<String> cards() => [
        for (final card in tester.widgetList<DocumentCard>(
          find.byType(DocumentCard),
        ))
          card.document.displayName,
      ];
      expect(cards(), ['Recipes.pdf', 'Old notes.pdf']);

      await _tap(tester, find.text('Favourites'));
      expect(cards(), ['Recipes.pdf']);
      expect(find.bySemanticsLabel('See all favourites'), findsOneWidget);
    });

    testWidgets('Recent and Favourites come in from their own sides', (
      tester,
    ) async {
      double left() => tester.getTopLeft(find.byType(CardRow).last).dx;
      await _start(
        tester,
        recent: [
          _doc('Novel.pdf'),
          _doc('Recipes.pdf', favourite: true),
          _doc('Old notes.pdf'),
        ],
      );
      expect(left(), 0);
      for (final (name, side) in [('Favourites', 1), ('Recent', -1)]) {
        await tester.tap(find.text(name));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 20));
        expect(left() * side, greaterThan(0), reason: name);
        expect(find.byType(CardRow), findsNWidgets(2));
        await tester.pumpAndSettle();
        expect(left(), 0);
        expect(find.byType(CardRow), findsOneWidget);
      }
    });

    testWidgets('says so when there is nothing to list', (tester) async {
      await _start(tester, recent: [_doc('Novel.pdf')]);
      expect(
        find.text('Other PDFs you open will appear here.'),
        findsOneWidget,
      );
      await _tap(tester, find.text('Favourites'));
      expect(find.textContaining('No favourites yet'), findsOneWidget);
    });

    testWidgets('before the first PDF, a way to the folders', (tester) async {
      await _start(tester);
      expect(find.byType(ContinueHero), findsNothing);
      await _tap(tester, find.text('Browse folders'));
      expect(_title('Folders'), findsOneWidget);
    });

    testWidgets('Tools has Sign and Fill in form, and asks for a PDF', (
      tester,
    ) async {
      await _start(tester, recent: [_doc('Novel.pdf')]);
      expect(find.text('Fill in form'), findsOneWidget);
      // Making a PDF from photos is in New PDF's menu.
      expect(find.text('Photos to PDF'), findsNothing);
      await tester.ensureVisible(find.text('Sign'));
      await _tap(tester, find.text('Sign'));
      expect(find.text('Choose a PDF.'), findsOneWidget);
    });
  });

  group('All PDFs', () {
    // More than a screen, from A to T.
    final many = [
      for (var i = 0; i < 20; i++) ...[
        _file('${String.fromCharCode(65 + i)} one.pdf'),
        _file('${String.fromCharCode(65 + i)} two.pdf'),
      ],
    ];

    for (final scale in [1.0, 2.0]) {
      testWidgets('the letters jump exactly, over grouped rows, at $scale', (
        tester,
      ) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await _start(tester, files: many, prefs: {'allPdfsSort': 'name'});
        await _tap(tester, find.byTooltip('All PDFs'));
        final rail = find.byKey(const ValueKey('letterRail'));
        final slots = find.descendant(of: rail, matching: find.text('I'));
        await _tap(tester, slots);
        final heading = find.descendant(
          of: find.byType(PdfGroupHeading),
          matching: find.text('I'),
        );
        final list = tester.getRect(find.byType(ListView).last);
        expect(
          tester
              .getTopLeft(
                find.ancestor(
                  of: heading,
                  matching: find.byType(PdfGroupHeading),
                ),
              )
              .dy,
          closeTo(list.top, 0.5),
        );
        // The letters end above the dock.
        expect(
          tester.getRect(find.byType(LetterRail)).bottom,
          lessThan(tester.getRect(find.byType(FloatingDock)).top + 1),
        );
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('the last row can be scrolled clear of the dock', (
      tester,
    ) async {
      await _start(tester, files: many, prefs: {'allPdfsSort': 'name'});
      await _tap(tester, find.byTooltip('All PDFs'));
      // Twice: the list only knows its whole length near the end.
      for (var i = 0; i < 2; i++) {
        await tester.drag(find.byType(ListView).last, const Offset(0, -9000));
        await tester.pumpAndSettle();
      }
      expect(
        tester.getRect(find.text('T two.pdf')).bottom,
        lessThan(tester.getRect(find.byType(FloatingDock)).top),
      );
    });
  });

  group('selecting', () {
    testWidgets('says how many and how big; Select all takes what is listed', (
      tester,
    ) async {
      await _start(
        tester,
        files: [
          _file('Atlas.pdf'),
          _file('Birds.pdf'),
          _file('Birds, volume 2.pdf'),
        ],
      );
      await _tap(tester, find.byTooltip('All PDFs'));
      await tester.enterText(find.byType(TextField), 'birds');
      await tester.pumpAndSettle();
      await tester.longPress(find.text('Birds.pdf'));
      await tester.pumpAndSettle();
      expect(_title('1 selected'), findsOneWidget);
      expect(_title('2.0 KB in all'), findsOneWidget);
      // Combining takes two, and says so.
      await tester.tap(find.text('Combine'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Select at least 2 PDFs to combine'), findsOneWidget);
      await tester.pumpAndSettle(const Duration(seconds: 2));

      await _tap(tester, find.byTooltip('Select all'));
      expect(_title('2 selected'), findsOneWidget);
      expect(_title('4.0 KB in all'), findsOneWidget);

      await _tap(tester, find.text('Combine'));
      expect(find.byType(CombineScreen), findsOneWidget);
    });

    testWidgets('Stop selecting brings the tabs back', (tester) async {
      await _start(tester);
      await _tap(tester, find.byTooltip('All PDFs'));
      await tester.longPress(find.text('Atlas.pdf'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('New PDF'), findsNothing);
      await _tap(tester, find.byTooltip('Stop selecting'));
      expect(_title('All PDFs'), findsOneWidget);
      expect(find.byTooltip('New PDF'), findsOneWidget);
    });
  });

  testWidgets('a folder is pinned from inside, and unpinned from its card', (
    tester,
  ) async {
    await _start(tester);
    await _tap(tester, find.byTooltip('Folders'));
    expect(find.byType(PinnedFolderCard), findsNothing);
    await _tap(tester, find.text('Download'));
    await _tap(tester, find.byTooltip('Pin Download'));
    expect(find.byTooltip('Unpin Download'), findsOneWidget);
    await _tap(tester, find.byTooltip('Back'));

    expect(find.text('Pinned'), findsOneWidget);
    expect(find.byType(PinnedFolderCard), findsOneWidget);
    await _tap(tester, find.byTooltip('Unpin Download'));
    expect(find.byType(PinnedFolderCard), findsNothing);
    expect(find.text('Download'), findsOneWidget);
  });

  testWidgets('Select all inside a folder takes the PDFs in it', (
    tester,
  ) async {
    await _start(tester);
    await _tap(tester, find.byTooltip('Folders'));
    await _tap(tester, find.text('Download'));
    final pdfs = tester.widgetList<PdfRow>(find.byType(PdfRow)).length;
    expect(pdfs, greaterThan(0));
    await tester.longPress(find.byType(PdfRow).first);
    await tester.pumpAndSettle();
    await _tap(tester, find.byTooltip('Select all'));
    expect(_title('$pdfs selected'), findsOneWidget);
  });
}
