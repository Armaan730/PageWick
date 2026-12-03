import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';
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
    List<PdfOutlineNode> nodes,
  ) async {
    final selected = <PdfOutlineNode>[];
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Scaffold(
          body: OutlineList(nodes: nodes, onSelect: selected.add),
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
}
