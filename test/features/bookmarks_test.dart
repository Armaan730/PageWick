import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:pagewick/app/theme/app_theme.dart';
import 'package:pagewick/app/theme/page_colour.dart';
import 'package:pagewick/app/theme/tokens.dart';
import 'package:pagewick/core/pdf/pdf_service.dart';
import 'package:pagewick/core/storage/database.dart';
import 'package:pagewick/core/util/logger.dart';
import 'package:pagewick/features/annotations/annotations_repository.dart';
import 'package:pagewick/features/bookmarks/bookmarks_controller.dart';
import 'package:pagewick/features/library/library_repository.dart';
import 'package:pagewick/features/opening/open_document.dart';
import 'package:pagewick/features/organise/organise_pages_screen.dart'
    show pageThumbnailProvider;
import 'package:pagewick/features/outline/outline_sheet.dart';
import 'package:pagewick/features/outline/page_picture.dart';
import 'package:pagewick/features/settings/reading_defaults_provider.dart';
import 'package:pagewick/l10n/app_localizations.dart';

import '../helpers.dart';

const hash = 'book';

void main() {
  late AppDatabase db;
  late LibraryRepository library;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    library = LibraryRepository(db);
  });
  tearDown(() => db.close());

  var pageColour = PageColour.normal;
  setUp(() => pageColour = PageColour.normal);

  List<Override> overrides() => [
    libraryRepositoryProvider.overrideWithValue(library),
    loggerProvider.overrideWithValue(
      AppLogger(Directory.systemTemp.createTempSync('pagewick_log')),
    ),
    // drift's live queries don't advance on the test clock.
    annotationsProvider.overrideWith((ref, hash) => Stream.value(const [])),
    // No PDFium here.
    pageThumbnailProvider.overrideWithValue(
      (_, number, _) => const ColoredBox(color: Colors.white),
    ),
    pageColourProvider.overrideWithBuild((ref, _) => pageColour),
  ];

  group('BookmarksController', () {
    test('toggles a page and saves it', () async {
      final container = ProviderContainer(overrides: overrides());
      addTearDown(container.dispose);
      final provider = bookmarksProvider(hash);
      // Keep the autoDispose provider alive, as a widget watching it would.
      container.listen(provider, (_, _) {});
      final bookmarks = container.read(provider.notifier);
      await container.read(provider.future);

      await bookmarks.toggle(30);
      await bookmarks.toggle(4);
      expect(container.read(provider).value, [4, 30]);
      expect(bookmarks.isBookmarked(30), isTrue);

      await bookmarks.toggle(30);
      expect(container.read(provider).value, [4]);
      expect(await library.bookmarkedPages(hash), [4]);
    });
  });

  group('the contents sheet', () {
    final outline = [
      PdfOutlineNode(
        title: 'Chapter 1',
        dest: PdfDest(5, PdfDestCommand.xyz, null),
        children: const [],
      ),
    ];

    final long = [
      for (var i = 1; i <= ContentsTabs.findAbove + 1; i++)
        PdfOutlineNode(
          title: 'Section $i',
          dest: PdfDest(i, PdfDestCommand.xyz, null),
          children: const [],
        ),
    ];

    Future<List<ContentsChoice>> pumpSheet(
      WidgetTester tester, {
      ContentsTab initialTab = ContentsTab.contents,
      AppStyle style = AppStyle.expressive,
      Brightness brightness = Brightness.light,
      double textScale = 1,
      int currentPage = 1,
      int pageCount = 120,
      List<PdfOutlineNode>? nodes,
    }) async {
      final chosen = <ContentsChoice>[];
      await tester.pumpWidget(
        ProviderScope(
          overrides: overrides(),
          child: MaterialApp(
            theme: buildTheme(style, brightness),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            builder: (context, child) => MediaQuery.withClampedTextScaling(
              minScaleFactor: textScale,
              maxScaleFactor: textScale,
              child: child!,
            ),
            home: Scaffold(
              body: ContentsTabs(
                currentPage: currentPage,
                outline: Future.value(nodes ?? outline),
                opened: Set.identity(),
                document: OpenedDocument(
                  hash: hash,
                  path: '/book.pdf',
                  displayName: 'A long book.pdf',
                  pdf: OpenedPdf(
                    FakePdfDocument(pageCount: pageCount),
                    pageCount: pageCount,
                    isEncrypted: false,
                    hasTextLayer: true,
                  ),
                ),
                initialTab: initialTab,
                onChoose: chosen.add,
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      return chosen;
    }

    testWidgets('opens on Contents; an entry goes to its page', (tester) async {
      final chosen = await pumpSheet(tester);
      await tester.tap(find.text('Chapter 1'));
      expect((chosen.single as GoToDest).dest.pageNumber, 5);
    });

    testWidgets('the tabs fit at large text', (tester) async {
      await pumpSheet(tester, textScale: 2);
      await tester.tap(find.text('Annotations'));
      await tester.pumpAndSettle();
      expect(find.textContaining('No highlights'), findsOneWidget);
    });

    testWidgets('Bookmarks says how to add one when there are none', (
      tester,
    ) async {
      await pumpSheet(tester);
      await tester.tap(find.text('Bookmarks'));
      await pumpUntilFound(tester, find.textContaining('No bookmarks yet'));
    });

    testWidgets('lists bookmarks in page order; tapping one goes there', (
      tester,
    ) async {
      await tester.runAsync(() async {
        await library.addBookmark(hash, 88, at: DateTime(2026, 12, 5));
        await library.addBookmark(hash, 12, at: DateTime(2026, 12, 5));
      });
      final chosen = await pumpSheet(tester, initialTab: ContentsTab.bookmarks);
      await pumpUntilFound(tester, find.text('Page 12'));

      final pages = tester
          .widgetList<Text>(find.textContaining(RegExp(r'^Page \d+$')))
          .map((t) => t.data);
      expect(pages, ['Page 12', 'Page 88']);

      await tester.tap(find.text('Page 88'));
      expect((chosen.single as GoToBookmark).page, 88);
    });

    testWidgets('a removed bookmark stays listed until it is added back', (
      tester,
    ) async {
      await tester.runAsync(
        () => library.addBookmark(hash, 12, at: DateTime(2026, 12, 5)),
      );
      await pumpSheet(tester, initialTab: ContentsTab.bookmarks);
      await pumpUntilFound(tester, find.text('Page 12'));

      await tester.tap(find.byTooltip('Remove bookmark'));
      await pumpUntil(
        tester,
        () => find.byTooltip('Bookmark this page').evaluate().isNotEmpty,
      );
      expect(find.text('Page 12'), findsOneWidget, reason: 'still listed');
      expect(find.textContaining('Removed.'), findsOneWidget);
      await tester.runAsync(() async {
        expect(await library.bookmarkedPages(hash), isEmpty);
      });

      await tester.tap(find.byTooltip('Bookmark this page'));
      await pumpUntilFound(tester, find.byTooltip('Remove bookmark'));
      await tester.runAsync(() async {
        expect(await library.bookmarkedPages(hash), [12]);
      });
    });

    testWidgets('a bookmark shows its page and section; the one being read '
        'stands out', (tester) async {
      await tester.runAsync(() async {
        // The last one is past the end, as a bad backup could have it.
        for (final page in [2, 12, 500]) {
          await library.addBookmark(hash, page, at: DateTime(2026, 12, 5));
        }
      });
      await pumpSheet(
        tester,
        initialTab: ContentsTab.bookmarks,
        currentPage: 12,
      );
      await pumpUntilFound(tester, find.text('Page 12'));
      expect(find.byType(PagePicture), findsNWidgets(2));
      // Page 2 comes before the first section.
      expect(find.text('Chapter 1'), findsNWidgets(2));
      final semantics = tester.ensureSemantics();
      expect(
        tester.getSemantics(find.text('Page 12')),
        isSemantics(isSelected: true, isButton: true),
      );
      expect(
        tester.getSemantics(find.text('Page 2')),
        isSemantics(isSelected: false),
      );
      semantics.dispose();
    });

    testWidgets('without contents it offers the pages', (tester) async {
      final chosen = await pumpSheet(tester, nodes: const [], pageCount: 24);
      expect(find.text('This PDF has no table of contents'), findsOneWidget);
      expect(find.text('Look through its 24 pages instead.'), findsOneWidget);
      expect(find.byTooltip('Find a section'), findsNothing);
      await tester.tap(find.text('Show pages'));
      expect(chosen.single, isA<ShowPages>());
    });

    testWidgets('page pictures are dark at night, like the pages', (
      tester,
    ) async {
      await pumpSheet(tester, nodes: const []);
      final filters = find.descendant(
        of: find.byType(PagePicture),
        matching: find.byType(ColorFiltered),
      );
      expect(filters, findsNothing);
      await tester.pumpWidget(const SizedBox());
      pageColour = PageColour.night;
      await pumpSheet(tester, nodes: const []);
      expect(filters, findsNWidgets(3));
    });

    testWidgets('a single page has no pages to offer', (tester) async {
      await pumpSheet(tester, nodes: const [], pageCount: 1);
      expect(find.text('This PDF has no table of contents'), findsOneWidget);
      expect(find.text('Show pages'), findsNothing);
    });

    testWidgets('fits a phone on its side with large text', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(640, 340);
      addTearDown(tester.view.reset);
      await pumpSheet(tester, nodes: const [], textScale: 2);
      await tester.ensureVisible(find.text('Show pages'));
      expect(tester.takeException(), isNull);
    });

    testWidgets('a long table of contents can be searched', (tester) async {
      final chosen = await pumpSheet(tester, nodes: long);
      expect(find.text('A long book'), findsOneWidget);
      await tester.tap(find.byTooltip('Find a section'));
      await tester.pumpAndSettle();
      expect(find.text('Section 1'), findsOneWidget, reason: 'not typed yet');

      await tester.enterText(find.byType(TextField), ' 21 ');
      await tester.pumpAndSettle();
      expect(find.text('1 section'), findsOneWidget);

      // Back leaves finding, not the sheet.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
      expect(find.text('A long book'), findsOneWidget);

      await tester.tap(find.byTooltip('Find a section'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '21');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Section 21', findRichText: true));
      expect((chosen.single as GoToDest).dest.pageNumber, 21);
    });

    testWidgets('Find is only for a long one, on its own tab', (tester) async {
      await pumpSheet(tester);
      expect(find.byTooltip('Find a section'), findsNothing);
      await pumpSheet(tester, nodes: long);
      expect(find.byTooltip('Find a section'), findsOneWidget);
      await tester.tap(find.text('Bookmarks'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Find a section'), findsNothing);
    });

    // The sheet only opens inside the reader, which the accessibility test
    // can't reach, so check it here in every look.
    for (final style in AppStyle.values) {
      for (final brightness in Brightness.values) {
        testWidgets('readable and usable: ${style.name} ${brightness.name}', (
          tester,
        ) async {
          // The guidelines read the semantics tree; without it they pass
          // without checking anything.
          final semantics = tester.ensureSemantics();
          await tester.runAsync(
            () => library.addBookmark(hash, 12, at: DateTime(2026, 12, 5)),
          );
          await pumpSheet(tester, style: style, brightness: brightness);
          await pumpUntilFound(tester, find.text('Chapter 1'));
          await expectLater(tester, meetsGuideline(textContrastGuideline));
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

          await tester.tap(find.text('Bookmarks'));
          await pumpUntilFound(tester, find.text('Page 12'));
          await tester.pumpAndSettle();
          await expectLater(tester, meetsGuideline(textContrastGuideline));
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

          // Nothing in it, and finding in a long one.
          Future<void> check() async {
            await tester.pumpAndSettle();
            await expectLater(tester, meetsGuideline(textContrastGuideline));
            await expectLater(
              tester,
              meetsGuideline(androidTapTargetGuideline),
            );
            await expectLater(
              tester,
              meetsGuideline(labeledTapTargetGuideline),
            );
          }

          await tester.pumpWidget(const SizedBox());
          await pumpSheet(
            tester,
            style: style,
            brightness: brightness,
            nodes: const [],
          );
          await check();
          await tester.pumpWidget(const SizedBox());
          await pumpSheet(
            tester,
            style: style,
            brightness: brightness,
            nodes: long,
          );
          await check();
          await tester.tap(find.byTooltip('Find a section'));
          await tester.pumpAndSettle();
          await tester.enterText(find.byType(TextField), 'sec');
          await check();
          semantics.dispose();
        });
      }
    }
  });
}
