import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:pagewick/app/theme/app_theme.dart';
import 'package:pagewick/app/theme/tokens.dart';
import 'package:pagewick/features/outline/outline_list.dart';
import 'package:pagewick/l10n/app_localizations.dart';

PdfOutlineNode node(
  String title,
  int? page, [
  List<PdfOutlineNode> children = const [],
]) => PdfOutlineNode(
  title: title,
  dest: page == null ? null : PdfDest(page, PdfDestCommand.xyz, null),
  children: children,
);

void main() {
  Future<List<PdfOutlineNode>> pumpOutline(
    WidgetTester tester,
    List<PdfOutlineNode> nodes, {
    int currentPage = 1,
    int pageCount = 500,
    Set<PdfOutlineNode>? opened,
  }) async {
    final selected = <PdfOutlineNode>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(AppStyle.expressive, Brightness.light),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Scaffold(
          body: OutlineList(
            nodes: nodes,
            currentPage: currentPage,
            pageCount: pageCount,
            opened: opened ?? Set.identity(),
            onSelect: selected.add,
          ),
        ),
      ),
    );
    return selected;
  }

  final outline = [
    node('Introduction', 1),
    node('Part 1: Basics', 10, [node('1.1 Getting started', 12)]),
  ];

  testWidgets('shows top-level entries with their page numbers', (
    tester,
  ) async {
    await pumpOutline(tester, outline);

    expect(find.text('Introduction'), findsOneWidget);
    expect(find.text('10'), findsOneWidget);
    expect(find.text('1.1 Getting started'), findsNothing); // collapsed
  });

  testWidgets('the arrow shows sub-entries; tapping one selects it', (
    tester,
  ) async {
    final selected = await pumpOutline(tester, outline);

    await tester.tap(find.byTooltip('Show sections'));
    await tester.pump();
    await tester.tap(find.text('1.1 Getting started'));

    expect(selected.single.title, '1.1 Getting started');
  });

  Finder marked(String title) => find.ancestor(
    of: find.text(title),
    matching: find.byWidgetPredicate((w) => w is ListTile && w.selected),
  );

  testWidgets('the chapter being read is open, with the pages left', (
    tester,
  ) async {
    final book = [
      node('One', 1, [
        node('1.1', 2),
        node('1.2', 5, [node('1.2.1', 7)]),
      ]),
      node('Two', 20, [node('2.1', 20), node('2.2', 26)]),
      node('Three', 40, [node('3.1', 41)]),
    ];
    await pumpOutline(tester, book, currentPage: 23, pageCount: 50);
    expect(marked('2.1'), findsOneWidget);
    expect(find.text("You're on page 23, 2 pages left"), findsOneWidget);
    expect(find.text('2.2'), findsOneWidget);
    expect(find.text('1.1'), findsNothing);
    expect(find.text('3.1'), findsNothing);
    // The open chapter is a card; the others aren't.
    expect(find.byType(DecoratedSliver), findsOneWidget);
  });

  testWidgets('closing the chapter being read marks the chapter', (
    tester,
  ) async {
    await pumpOutline(tester, outline, currentPage: 13, pageCount: 30);
    expect(marked('1.1 Getting started'), findsOneWidget);
    await tester.tap(find.byTooltip('Hide sections'));
    await tester.pump();
    expect(marked('Part 1: Basics'), findsOneWidget);
    expect(find.text("You're on page 13, 17 pages left"), findsOneWidget);
    expect(find.byType(DecoratedSliver), findsNothing);
  });

  test('pages left in a section', () {
    final book = [
      node('A', 1, [node('A1', 3), node('A2', 8)]),
      node('no page', null),
      node('B', 12),
    ];
    int left(PdfOutlineNode section, int page) =>
        sectionPagesLeft(book, section, page: page, pageCount: 20);
    expect(left(book[0], 3), 8, reason: 'its own sections are part of it');
    expect(left(book[0].children[0], 3), 4);
    expect(left(book[0].children[1], 11), 0);
    expect(left(book[2], 12), 8, reason: 'to the end of the PDF');
  });

  testWidgets('what was opened is open the next time, the rest is not', (
    tester,
  ) async {
    final book = [
      node('One', 1, [node('1.1', 1)]),
      node('Two', 20, [node('2.1', 21)]),
      node('Three', 40, [node('3.1', 41)]),
    ];
    final opened = Set<PdfOutlineNode>.identity();
    await pumpOutline(tester, book, currentPage: 1, opened: opened);
    await tester.tap(find.byTooltip('Show sections').last);
    await tester.pump();
    expect(find.text('3.1'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await pumpOutline(tester, book, currentPage: 25, opened: opened);
    await tester.pumpAndSettle();
    expect(find.text('3.1'), findsOneWidget, reason: 'opened by hand');
    expect(marked('2.1'), findsOneWidget);
    expect(find.text('1.1'), findsNothing, reason: 'only open while read');
  });

  group('finding a section', () {
    Future<List<PdfOutlineNode>> pumpFound(
      WidgetTester tester,
      String query,
    ) async {
      final selected = <PdfOutlineNode>[];
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(AppStyle.expressive, Brightness.light),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Scaffold(
            body: FoundSections(
              nodes: [
                node('Selection', 80, [node('Sexual selection (a+b)', 87)]),
                node('Selection without a page', null),
                node('Laws', 131),
              ],
              query: query,
              onSelect: selected.add,
            ),
          ),
        ),
      );
      return selected;
    }

    testWidgets('looks in closed chapters, whatever the case', (tester) async {
      final selected = await pumpFound(tester, 'SELECTION');
      expect(find.text('2 sections'), findsOneWidget);
      expect(find.text('In Selection'), findsOneWidget);
      await tester.tap(find.text('Sexual selection (a+b)', findRichText: true));
      expect(selected.single.dest!.pageNumber, 87);
    });

    testWidgets('takes signs as they are', (tester) async {
      await pumpFound(tester, '(a+b');
      expect(find.text('1 section'), findsOneWidget);
    });

    testWidgets('says when there are none', (tester) async {
      await pumpFound(tester, 'zebra');
      expect(find.text('No sections found'), findsOneWidget);
    });
  });

  group('opens with the section being read in sight', () {
    // Two with the same name and page, and titles of different lengths.
    final long = [
      node('Same', 1),
      node('Same', 1),
      for (var i = 2; i <= 400; i++)
        node(i % 7 == 0 ? 'Chapter $i, ${'and more ' * 12}' : 'Chapter $i', i),
    ];

    for (final page in [1, 40, 211, 400]) {
      testWidgets('page $page', (tester) async {
        await pumpOutline(tester, long, currentPage: page);
        await tester.pumpAndSettle();
        final here = find.byWidgetPredicate((w) => w is ListTile && w.selected);
        expect(here, findsOneWidget);
        final list = tester.getRect(find.byType(CustomScrollView));
        final tile = tester.getRect(here);
        expect(tile.top, greaterThanOrEqualTo(list.top));
        expect(tile.bottom, lessThanOrEqualTo(list.bottom));
      });
    }

    // One chapter holding all the others, and many open ones: neither may
    // build the whole list to find the section.
    for (final page in [1, 250, 700, 1000]) {
      testWidgets('page $page, deep down', (tester) async {
        final deep = [
          node('Cover', 1),
          node('The book', 1, [
            for (var i = 0; i < 100; i++)
              node('Chapter $i', i * 10 + 1, [
                for (var j = 1; j < 10; j++)
                  node('Section $i.$j ${'long ' * (j * 3)}', i * 10 + j + 1),
              ]),
          ]),
        ];
        await pumpOutline(
          tester,
          deep,
          currentPage: page,
          pageCount: 1000,
          opened: Set.identity()..addAll(deep[1].children.take(60)),
        );
        await tester.pumpAndSettle();
        final here = find.byWidgetPredicate((w) => w is ListTile && w.selected);
        expect(here, findsOneWidget);
        final list = tester.getRect(find.byType(CustomScrollView));
        final tile = tester.getRect(here);
        expect(tile.top, greaterThanOrEqualTo(list.top));
        expect(tile.bottom, lessThanOrEqualTo(list.bottom));
        expect(tester.widgetList(find.byType(ListTile)).length, lessThan(60));
      });
    }

    testWidgets('a short list stays at its start', (tester) async {
      await pumpOutline(tester, outline, currentPage: 12);
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.text('Introduction')).dy, lessThan(80));
    });
  });
}
