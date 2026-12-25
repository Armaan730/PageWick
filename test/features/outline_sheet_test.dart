import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:pagewick/app/theme/app_theme.dart';
import 'package:pagewick/app/theme/tokens.dart';
import 'package:pagewick/features/outline/outline_sheet.dart';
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
    int? currentPage,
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

  testWidgets('says so when there is no table of contents', (tester) async {
    await pumpOutline(tester, const []);

    expect(
      find.text('This document has no table of contents.'),
      findsOneWidget,
    );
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
        final list = tester.getRect(find.byType(ListView));
        final tile = tester.getRect(here);
        expect(tile.top, greaterThanOrEqualTo(list.top));
        expect(tile.bottom, lessThanOrEqualTo(list.bottom));
      });
    }

    testWidgets('a short list stays at its start', (tester) async {
      await pumpOutline(tester, outline, currentPage: 12);
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.text('Introduction')).dy, lessThan(80));
    });
  });
}
