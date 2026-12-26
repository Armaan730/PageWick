import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pagewick/app/theme/tokens.dart';
import 'package:pagewick/core/storage/database.dart';
import 'package:pagewick/core/storage/tables.dart';
import 'package:pagewick/features/library/home_cards.dart';
import 'package:pagewick/features/library/home_feed.dart';
import 'package:pagewick/features/opening/card_route.dart';
import 'package:pagewick/features/opening/open_document_screen.dart';

import '../helpers.dart';

void main() {
  final page = GlobalKey();
  final origin = CardOrigin(page: page, picture: null, tilt: -0.1, radius: 14);
  final navigator = GlobalKey<NavigatorState>();
  final reader = find.byType(_Reader, skipOffstage: false);

  /// A screen with the card's page on it, unless [large] text takes its room.
  Future<void> show(WidgetTester tester, {bool large = false}) =>
      tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigator,
          home: Stack(
            children: [
              if (!large)
                Positioned(
                  left: 40,
                  top: 100,
                  child: SizedBox(key: page, width: 100, height: 141),
                ),
            ],
          ),
        ),
      );

  CardRoute open({double startAt = 0}) {
    final route = CardRoute(
      from: origin,
      startAt: startAt,
      builder: (_) => const _Reader(),
    );
    unawaited(navigator.currentState!.push(route));
    return route;
  }

  /// Where the reader's own top left and bottom right corners are drawn.
  Rect drawn(WidgetTester tester) => tester.getRect(reader);
  final whole = Offset.zero & const Size(800, 600);

  testWidgets('grows from the page on the card to the whole screen', (
    tester,
  ) async {
    await show(tester);
    open();
    await tester.pump(); // hidden for a frame, as every new screen is
    await tester.pump();
    expect(drawn(tester).width, closeTo(100, 15));
    expect(drawn(tester).left, closeTo(40, 15));

    var width = drawn(tester).width;
    for (var t = 0; t < 300; t += 50) {
      await tester.pump(const Duration(milliseconds: 50));
      expect(drawn(tester).width, greaterThanOrEqualTo(width));
      width = drawn(tester).width;
    }
    await tester.pumpAndSettle();
    expect(drawn(tester), whole);
  });

  testWidgets('the reader lies flat under the cover while it swings', (
    tester,
  ) async {
    await show(tester);
    open();
    await tester.pump();
    var swinging = 0;
    for (var t = 0; t < 340; t += 20) {
      await tester.pump(const Duration(milliseconds: 20));
      final transforms = [
        for (final transform in tester.widgetList<Transform>(
          find.descendant(
            of: find.byType(Stack).last,
            matching: find.byType(Transform),
          ),
        ))
          transform.transform,
      ];
      // Perspective is what tilts: only the cover, drawn last, has any.
      expect(transforms.first.entry(3, 0), 0);
      if (transforms.length > 1 && transforms.last.entry(3, 0) != 0) swinging++;
    }
    expect(swinging, greaterThan(3));
  });

  testWidgets('one that takes over goes on from there and ends on time', (
    tester,
  ) async {
    await show(tester);
    final loading = open();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final before = drawn(tester);
    final at = loading.animation!.value;
    expect(at, inExclusiveRange(0, 1));

    final next = CardRoute(
      from: origin,
      startAt: at,
      builder: (_) => const _Reader(),
    );
    unawaited(navigator.currentState!.pushReplacement(next));
    await tester.pump();
    expect(tester.getRect(reader.last).width, closeTo(before.width, 1));
    await tester.pump(
      Tokens.cardOpen - const Duration(milliseconds: 100) + _frame,
    );
    expect(next.animation!.isCompleted, isTrue);
    await tester.pumpAndSettle();
    expect(reader, findsOneWidget);
  });

  testWidgets('goes back into the card, and keeps its state on the way', (
    tester,
  ) async {
    await show(tester);
    open();
    await tester.pumpAndSettle();
    await tester.tap(find.text('0'));
    await tester.pump();
    expect(find.text('1'), findsOneWidget);

    navigator.currentState!.pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('1'), findsOneWidget);
    expect(drawn(tester).width, closeTo(100, 25));
    expect(drawn(tester).left, closeTo(40, 25));
    await tester.pumpAndSettle();
    expect(reader, findsNothing);
  });

  testWidgets('fades when the page has gone from the card meanwhile', (
    tester,
  ) async {
    await show(tester);
    open();
    await tester.pumpAndSettle();
    await show(tester, large: true);
    navigator.currentState!.pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);
    expect(drawn(tester), whole);
    await tester.pumpAndSettle();
    expect(reader, findsNothing);
  });

  group('on Home', () {
    Future<Route<Object?>?> tapped(
      WidgetTester tester,
      Finder card, {
      double textScale = 1,
    }) async {
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpApp(
        tester,
        startOnFolders: false,
        recent: [_doc('Novel.pdf'), _doc('Recipes.pdf')],
      );
      await tester.tap(card);
      await tester.pump();
      await tester.pump();
      return ModalRoute.of(tester.element(find.byType(OpenDocumentScreen)));
    }

    testWidgets('Continue reading opens out of its page', (tester) async {
      expect(await tapped(tester, find.byType(ContinueHero)), isA<CardRoute>());
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('the other cards open as ever', (tester) async {
      expect(
        await tapped(tester, find.byType(DocumentCard).first),
        isA<MaterialPageRoute<void>>(),
      );
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('and so does Continue reading without a page on it', (
      tester,
    ) async {
      expect(
        await tapped(tester, find.byType(ContinueHero), textScale: 2),
        isA<MaterialPageRoute<void>>(),
      );
      await tester.pumpWidget(const SizedBox());
    });
  });
}

const _frame = Duration(milliseconds: 20);

class _Reader extends StatefulWidget {
  const _Reader();

  @override
  State<_Reader> createState() => _ReaderState();
}

class _ReaderState extends State<_Reader> {
  int _taps = 0;

  @override
  Widget build(BuildContext context) => Material(
    child: InkWell(
      onTap: () => setState(() => _taps++),
      child: Center(child: Text('$_taps')),
    ),
  );
}

Document _doc(String name) => Document(
  hash: name,
  path: '/storage/emulated/0/Download/$name',
  sourceKind: SourceKind.path,
  displayName: name,
  sizeBytes: 2048,
  mtime: DateTime(2026, 11, 20),
  pageCount: 37,
  isEncrypted: false,
  lastOpenedAt: DateTime(2026, 12, name.length),
  lastPage: 14,
  isFavorite: false,
);
