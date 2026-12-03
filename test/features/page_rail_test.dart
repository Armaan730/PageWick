import 'package:flutter/semantics.dart' show SemanticsAction;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pagewick/app/theme/app_theme.dart';
import 'package:pagewick/app/theme/tokens.dart';
import 'package:pagewick/features/reader/page_rail.dart';
import 'package:pagewick/l10n/app_localizations.dart';

/// Records what the rail asks the reader to do.
class RailLog {
  int starts = 0;
  final pages = <int>[];
}

void main() {
  const railHeight = 600.0;
  final tab = find.byKey(const ValueKey('page-rail-tab'));
  final bubble = find.byKey(const ValueKey('page-rail-bubble'));

  Future<RailLog> pumpRail(
    WidgetTester tester, {
    int pageCount = 100,
    int pageNumber = 1,
    bool barsVisible = true,
  }) async {
    final log = RailLog();
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(AppStyle.blotter, Brightness.light),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Scaffold(
          body: Stack(
            children: [
              Positioned(
                top: 0,
                right: 0,
                width: PageRail.width,
                height: railHeight,
                child: PageRail(
                  pageCount: pageCount,
                  pageNumber: pageNumber,
                  barsVisible: barsVisible,
                  onScrubStart: () => log.starts++,
                  onScrub: log.pages.add,
                  preview: (_, page) => Text('preview $page'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return log;
  }

  double tabTop(WidgetTester tester) => tester.getCenter(tab).dy;

  testWidgets('the tab sits at the top on page 1 and the bottom on the last', (
    tester,
  ) async {
    await pumpRail(tester, pageNumber: 1);
    final first = tabTop(tester);
    await pumpRail(tester, pageNumber: 100);
    await tester.pumpAndSettle();
    final last = tabTop(tester);

    expect(first, closeTo(PageRail.handleHeight / 2, 1));
    expect(last, closeTo(railHeight - PageRail.handleHeight / 2, 1));
  });

  testWidgets('dragging shows the page in a bubble and goes there', (
    tester,
  ) async {
    final log = await pumpRail(tester);
    final drag = await tester.startGesture(tester.getCenter(tab));
    await drag.moveBy(const Offset(0, 20)); // past the drag slop
    await tester.pump();
    expect(log.starts, 1);

    // Half way down the travel: about page 50.
    await drag.moveBy(Offset(0, (railHeight - PageRail.handleHeight) / 2 - 20));
    await tester.pump();
    expect(bubble, findsOneWidget);
    expect(find.textContaining('Page 5'), findsOneWidget);
    expect(find.textContaining('preview 5'), findsOneWidget);

    await drag.up();
    await tester.pump();
    expect(bubble, findsNothing);
    expect(log.pages.last, inInclusiveRange(49, 51));
    expect(log.starts, 1);
  });

  testWidgets('while dragging, jumps are throttled', (tester) async {
    final log = await pumpRail(tester);
    final drag = await tester.startGesture(tester.getCenter(tab));
    await drag.moveBy(const Offset(0, 20));
    // Ten quick moves inside one throttle window.
    for (var i = 0; i < 10; i++) {
      await drag.moveBy(const Offset(0, 20));
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(log.pages, hasLength(1)); // the first, at once

    await tester.pump(const Duration(milliseconds: 200));
    expect(log.pages, hasLength(2)); // the latest, after the wait

    await drag.up();
    await tester.pump();
    expect(log.pages.toSet(), hasLength(log.pages.length)); // no repeats
  });

  testWidgets(
    'hidden in full screen; shows for a moment when the page changes',
    (tester) async {
      await pumpRail(tester, barsVisible: false, pageNumber: 10);
      await tester.pumpAndSettle();
      double opacity() => tester
          .widget<AnimatedOpacity>(
            find.ancestor(of: tab, matching: find.byType(AnimatedOpacity)),
          )
          .opacity;
      expect(opacity(), 0);

      await pumpRail(tester, barsVisible: false, pageNumber: 11);
      expect(opacity(), 1);

      await tester.pump(Tokens.railHideDelay);
      await tester.pumpAndSettle();
      expect(opacity(), 0);
    },
  );

  testWidgets('TalkBack can step through pages', (tester) async {
    final semantics = tester.ensureSemantics();
    final log = await pumpRail(tester, pageNumber: 7);
    final node = tester.getSemantics(find.bySemanticsLabel('Scroll to a page'));

    expect(node.value, 'Page 7 of 100');
    node.owner!.performAction(node.id, SemanticsAction.increase);
    expect(log.pages, [8]);
    semantics.dispose();
  });

  testWidgets('a one-page document has no rail', (tester) async {
    await pumpRail(tester, pageCount: 1);
    expect(tab, findsNothing);
  });
}
