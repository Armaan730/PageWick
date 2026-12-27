import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pagewick/app/parts/shape_badge.dart';
import 'package:pagewick/app/parts/wick.dart';
import 'package:pagewick/app/parts/wick_motion.dart';
import 'package:pagewick/app/theme/app_theme.dart';
import 'package:pagewick/app/theme/tokens.dart';
import 'package:pagewick/core/storage/database.dart';
import 'package:pagewick/core/storage/tables.dart';
import 'package:pagewick/features/library/home_feed.dart';

import '../helpers.dart';

void main() {
  late WickMotion motion;
  final theme = buildTheme(AppStyle.expressive, Brightness.light);

  Widget card(int page, {bool seen = true, bool still = false}) => MaterialApp(
    theme: theme,
    home: Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: still),
        child: TickerMode(
          enabled: seen,
          child: Scaffold(
            body: ListView(
              children: [
                BurningWick(
                  page: page,
                  pages: 37,
                  builder: (context, now) {
                    motion = now;
                    return Row(
                      children: [
                        Expanded(
                          child: Wick(
                            value: page / 37,
                            colour: Colors.yellow,
                            track: Colors.grey,
                            motion: now.frame,
                          ),
                        ),
                        ValueListenableBuilder(
                          valueListenable: now.page,
                          builder: (context, page, _) => Text('$page'),
                        ),
                        ShapeBadge(
                          icon: Icons.arrow_forward,
                          shape: BadgeShape.bright,
                          turn: now.turn,
                        ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 3000),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  /// Lets [time] go by in short frames, and says what [value] was in each.
  Future<List<T>> watch<T>(
    WidgetTester tester,
    Duration time,
    T Function() value,
  ) async {
    final seen = <T>[];
    for (var t = Duration.zero; t < time; t += _frame) {
      await tester.pump(_frame);
      seen.add(value());
    }
    return seen;
  }

  testWidgets('burns to the page read since, then the shape turns once', (
    tester,
  ) async {
    await tester.pumpWidget(card(14));
    await tester.pumpWidget(card(14, seen: false));
    await tester.pumpWidget(card(21, seen: false));
    await tester.pump(const Duration(seconds: 5));
    expect(find.text('14'), findsOneWidget);

    await tester.pumpWidget(card(21));
    expect(motion.frame.value.to, 14 / 37, reason: 'not there at once');
    final seen = await watch(
      tester,
      BurningWick.settle + BurningWick.burn(7) + BurningWick.flare,
      () => (motion.page.value, motion.turn.value, motion.frame.value.sweep),
    );
    final pages = [for (final (page, _, _) in seen) page];
    expect(pages.toSet().toList(), [14, 15, 16, 17, 18, 19, 20, 21]);
    final turns = [for (final (_, turn, _) in seen) turn];
    expect(turns, contains(1));
    final turning = turns.sublist(0, turns.indexOf(1) + 1);
    expect(turning, [...turning]..sort(), reason: 'clockwise only');
    // Not before the light has caught the flame.
    for (final (_, turn, sweep) in seen) {
      if (sweep != null && sweep < 1) expect(turn, 0);
    }
    expect(find.text('21'), findsOneWidget);
  });

  testWidgets('only the shape turns, not the arrow', (tester) async {
    await tester.pumpWidget(card(14));
    await tester.pumpWidget(card(15));
    await watch(
      tester,
      BurningWick.settle +
          BurningWick.burn(1) +
          const Duration(milliseconds: 150),
      () => null,
    );
    expect(motion.turn.value, inExclusiveRange(0, 1));
    double tilt(Finder finder) =>
        tester.renderObject(finder).getTransformTo(null).entry(1, 0);
    expect(tilt(find.byIcon(Icons.arrow_forward)), 0);
    final shape = find.descendant(
      of: find.byType(ShapeBadge),
      matching: find.byType(DecoratedBox),
    );
    expect(tilt(shape), isNot(0));
  });

  // On a phone that draws with OpenGL a gradient can be left out, and what's
  // drawn after it too: the card lost its page number and arrow.
  testWidgets('the light and the glow are drawn without a gradient', (
    tester,
  ) async {
    for (final frame in const [
      WickFrame(from: 0.4, pass: 0.42),
      WickFrame(from: 0.2, to: 0.6, burnt: 0.5, sweep: 1.5, glow: 1),
    ]) {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Wick(
            value: 0.4,
            colour: Colors.yellow,
            track: Colors.grey,
            motion: ValueNotifier(frame),
          ),
        ),
      );
      final wick = find.byType(Wick);
      expect(
        wick,
        paints
          ..something((method, _) => method == #drawVertices)
          ..something((method, _) => method == #drawVertices),
      );
      expect(
        wick,
        paints..everything(
          (_, arguments) =>
              !arguments.any((a) => a is Paint && a.shader != null),
        ),
      );
    }
  });

  testWidgets('at rest a light runs again and again; pauses draw nothing', (
    tester,
  ) async {
    await tester.pumpWidget(card(14));
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.binding.hasScheduledFrame, isFalse);
      await tester.pump(BurningWick.pause);
      final passes = await watch(
        tester,
        const Duration(milliseconds: 900),
        () => motion.frame.value.pass!,
      );
      expect(passes, [...passes]..sort());
      expect(passes.last, greaterThan(passes.first));
      expect(motion.turn.value, 0);
      await tester.pumpAndSettle(_frame);
      expect(motion.frame.value.pass, isNull);
    }
  });

  testWidgets('without a touch the light rests, until something happens', (
    tester,
  ) async {
    const halfMinute = Duration(seconds: 32);
    Future<int> runs(Duration time) async {
      final lit = await watch(
        tester,
        time,
        () => motion.frame.value.pass != null,
      );
      return [for (var i = 1; i < lit.length; i++) lit[i] && !lit[i - 1]]
          .where((started) => started)
          .length;
    }

    await tester.pumpWidget(card(14));
    expect(await runs(halfMinute), BurningWick.passes);
    expect(await runs(halfMinute), 0);

    // Anywhere on the screen.
    await tester.tapAt(const Offset(200, 500));
    expect(await runs(halfMinute), BurningWick.passes);
    expect(await runs(halfMinute), 0);

    // A touch while it runs gives it the whole time again.
    await tester.tapAt(const Offset(200, 500));
    expect(await runs(const Duration(seconds: 15)), 5);
    await tester.tapAt(const Offset(200, 500));
    // The one already waiting comes on top.
    expect(await runs(halfMinute + BurningWick.pause), BurningWick.passes + 1);
    expect(await runs(halfMinute), 0);

    await tester.pumpWidget(card(14, seen: false));
    await tester.pumpWidget(card(14));
    expect(await runs(halfMinute), BurningWick.passes, reason: 'seen anew');

    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    expect(await runs(halfMinute), BurningWick.passes, reason: 'app is back');

    await tester.pumpWidget(card(15));
    expect(await runs(halfMinute), greaterThan(5), reason: 'a new page');
  });

  testWidgets('nothing moves while it cannot be seen', (tester) async {
    Future<void> expectStill(String reason) async {
      final passes = await watch(
        tester,
        const Duration(seconds: 6),
        () => motion.frame.value.pass,
      );
      expect(passes.nonNulls, isEmpty, reason: reason);
    }

    await tester.pumpWidget(card(14, seen: false));
    await expectStill('under another screen');

    await tester.pumpWidget(card(14));
    await tester.drag(find.byType(ListView), const Offset(0, -120));
    await tester.pump();
    expect(find.byType(BurningWick, skipOffstage: false), findsOneWidget);
    await expectStill('scrolled away');

    await tester.drag(find.byType(ListView), const Offset(0, 120));
    await tester.pump();
    await tester.pump(BurningWick.pause * 2);
    await tester.pump(_frame);
    expect(motion.frame.value.pass, isNotNull, reason: 'back again');
  });

  testWidgets('hidden half way, it shows the new page and rests', (
    tester,
  ) async {
    await tester.pumpWidget(card(14));
    await tester.pumpWidget(card(21));
    await watch(tester, const Duration(milliseconds: 800), () => null);
    expect(motion.page.value, inExclusiveRange(14, 21));
    await tester.pumpWidget(card(21, seen: false));
    expect(find.text('21'), findsOneWidget);
    expect(motion.frame.value.sweep, isNull);
    expect(motion.frame.value.from, 21 / 37);
  });

  testWidgets('with Remove animations, the new page is there at once', (
    tester,
  ) async {
    await tester.pumpWidget(card(14, still: true));
    await tester.pumpWidget(card(21, still: true));
    await tester.pump();
    expect(find.text('21'), findsOneWidget);
    final moved = await watch(
      tester,
      const Duration(seconds: 6),
      () => motion.frame.value.pass != null || motion.turn.value != 0,
    );
    expect(moved, everyElement(isFalse));
  });

  testWidgets('Continue reading on Home burns; TalkBack has the new page', (
    tester,
  ) async {
    final recent = StreamController<List<Document>>();
    addTearDown(recent.close);
    recent.add([_novel(14)]);
    await pumpApp(tester, startOnFolders: false, recentStream: recent.stream);
    Finder progress(int page) => find.descendant(
      of: find.byType(ContinueHero),
      matching: find.text('Page $page of 37'),
    );
    expect(progress(14), findsOneWidget);

    recent.add([_novel(20)]);
    await tester.pump();
    await tester.pump();
    expect(progress(14), findsOneWidget);
    expect(
      find.bySemanticsLabel(RegExp('Novel.*page 20 of 37')),
      findsOneWidget,
    );
    await watch(tester, const Duration(seconds: 2), () => null);
    expect(progress(20), findsOneWidget);

    // On another tab it rests, and carries on back on Home.
    bool drawing() => tester.binding.hasScheduledFrame;
    await tester.tap(find.byTooltip('Folders'));
    await tester.pumpAndSettle();
    expect(
      await watch(tester, const Duration(seconds: 6), drawing),
      everyElement(isFalse),
    );
    await tester.tap(find.byTooltip('Home'));
    await tester.pumpAndSettle();
    expect(
      await watch(tester, const Duration(seconds: 3), drawing),
      contains(true),
    );
  });
}

const _frame = Duration(milliseconds: 16);

Document _novel(int page) => Document(
  hash: 'novel',
  path: '/storage/emulated/0/Download/Novel.pdf',
  sourceKind: SourceKind.path,
  displayName: 'Novel.pdf',
  sizeBytes: 2048,
  mtime: DateTime(2026, 11, 20),
  pageCount: 37,
  isEncrypted: false,
  lastOpenedAt: DateTime(2026, 12, 1),
  lastPage: page,
  isFavorite: false,
);
