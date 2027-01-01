import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pagewick/app/parts/shape_badge.dart';
import 'package:pagewick/app/parts/floating_dock.dart';
import 'package:pagewick/app/parts/grouped_row.dart';
import 'package:pagewick/app/parts/joined_buttons.dart';
import 'package:pagewick/app/parts/large_app_bar.dart';
import 'package:pagewick/app/parts/tool_tiles.dart';
import 'package:pagewick/app/parts/windows_parts.dart';
import 'package:pagewick/app/readable_width.dart';
import 'package:pagewick/app/theme/app_theme.dart';
import 'package:pagewick/app/theme/tokens.dart';
import 'package:pagewick/features/library/home_cards.dart';

import 'parts_gallery.dart';

/// Text at 200% as Android 14 and later enlarge it: small text doubles, and
/// big text hardly grows. The test's own text scale enlarges it all evenly.
class _AndroidLargeText extends TextScaler {
  const _AndroidLargeText();

  @override
  double scale(double fontSize) =>
      fontSize <= 12 ? fontSize * 2 : math.max(24, fontSize);

  @override
  double get textScaleFactor => 2;
}

void main() {
  Future<void> pump(
    WidgetTester tester,
    Widget child, {
    Size size = const Size(411, 1400),
    double textScale = 1,
    AppStyle style = AppStyle.expressive,
    String mode = 'Light',
    TextDirection direction = TextDirection.ltr,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(
          style,
          mode == 'Light' ? Brightness.light : Brightness.dark,
          black: mode == 'Black',
        ),
        home: Directionality(textDirection: direction, child: child),
      ),
    );
    await tester.pumpAndSettle();
  }

  for (final style in AppStyle.values) {
    for (final mode in ['Light', 'Dark', 'Black']) {
      testWidgets('${style.name} $mode: labels, 48 dp targets, contrast', (
        tester,
      ) async {
        final semantics = tester.ensureSemantics();
        await pump(
          tester,
          PartsGallery(style: style, mode: mode),
          style: style,
          mode: mode,
        );
        Future<void> check() async {
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          await expectLater(tester, meetsGuideline(textContrastGuideline));
        }

        await check();
        await tester.tap(find.text('Draw'));
        await tester.pumpAndSettle();
        await check(); // a chosen tool, and one that's off
        semantics.dispose();
      });
    }
  }

  for (final width in [360.0, 411.0, 1280.0]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('fits a $width dp screen at ${scale}x text', (tester) async {
        final semantics = tester.ensureSemantics();
        await pump(
          tester,
          const PartsGallery(),
          size: Size(width, 1400),
          textScale: scale,
        );
        expect(tester.takeException(), isNull);
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        final dock = tester.getRect(find.byType(FloatingDock));
        for (final name in ['Contents', 'Pages', 'Note', 'Colour', 'Draw']) {
          final rect = tester.getRect(find.text(name));
          expect(rect.left, greaterThanOrEqualTo(dock.left), reason: name);
          expect(rect.right, lessThanOrEqualTo(dock.right), reason: name);
        }
        semantics.dispose();
      });
    }
  }

  testWidgets('works from right to left', (tester) async {
    await pump(tester, const PartsGallery(), direction: TextDirection.rtl);
    expect(tester.takeException(), isNull);
    expect(
      tester.getCenter(find.text('Draw')).dx,
      lessThan(tester.getCenter(find.text('Contents')).dx),
    );
  });

  testWidgets('a chosen tool that is off can still be read', (tester) async {
    await pump(
      tester,
      const Center(
        child: FloatingDock(
          label: 'Drawing tools',
          tools: [
            DockTool(
              icon: Icon(Icons.edit),
              label: 'Pen',
              chosen: true,
              onPressed: null,
            ),
          ],
        ),
      ),
    );
    final decor = PageWickDecor.of(tester.element(find.text('Pen')));
    final colour = DefaultTextStyle.of(tester.element(find.text('Pen')))
        .style
        .color!;
    expect(colour, decor.onBarChosen.withValues(alpha: 0.6));
  });

  testWidgets('lists keep clear of a cutout at the side, and so do titles', (
    tester,
  ) async {
    tester.view.padding = const FakeViewPadding(left: 40, right: 48);
    await pump(
      tester,
      Builder(
        builder: (context) => Scaffold(
          appBar: largeAppBar(
            context,
            title: const Text('Title'),
            actions: [
              IconButton(onPressed: () {}, icon: const Icon(Icons.sort)),
            ],
          ),
          body: ListView(
            padding: readableInsets(
              context,
              const EdgeInsets.symmetric(horizontal: 16),
            ),
            children: const [SizedBox(height: 50, key: Key('row'))],
          ),
        ),
      ),
      size: const Size(700, 360),
    );
    final row = tester.getRect(find.byKey(const Key('row')));
    expect((row.left, row.right), (56, 700 - 64));
    expect(tester.getRect(find.text('Title')).left, row.left);
    expect(tester.getRect(find.byType(IconButton)).right, row.right);
  });

  testWidgets('a dock tool says its name and whether it is chosen', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    var taps = 0;
    await pump(
      tester,
      Center(
        child: FloatingDock(
          label: 'Drawing tools',
          tools: [
            DockTool(
              icon: Icon(Icons.edit),
              label: 'Pen',
              chosen: true,
              onPressed: () => taps++,
            ),
            const DockTool(
              icon: Icon(Icons.redo),
              label: 'Redo',
              onPressed: null,
            ),
          ],
          button: MainButton(
            icon: Icons.check,
            label: 'Done',
            onPressed: () => taps += 10,
          ),
        ),
      ),
    );
    expect(find.bySemanticsLabel('Drawing tools'), findsOneWidget);
    expect(
      tester.getSemantics(find.text('Pen')),
      isSemantics(
        label: 'Pen',
        isButton: true,
        isSelected: true,
        isEnabled: true,
        hasTapAction: true,
      ),
    );
    expect(
      tester.getSemantics(find.text('Redo')),
      isSemantics(label: 'Redo', isButton: true, isEnabled: false),
    );
    await tester.tap(find.text('Pen'));
    await tester.tap(find.text('Redo'));
    await tester.tap(find.byTooltip('Done')); // its name isn't shown
    expect(taps, 11);
    semantics.dispose();
  });

  testWidgets('large text on a phone gives tools and cards more room', (
    tester,
  ) async {
    late CardMetrics cards;
    await pump(
      tester,
      MediaQuery(
        data: const MediaQueryData(textScaler: _AndroidLargeText()),
        child: Scaffold(
          body: Builder(
            builder: (context) {
              cards = CardMetrics(context);
              return ToolTiles(
                tools: [
                  for (final name in ['Sign', 'Print', 'Share'])
                    ToolTile(Icons.edit, name, () {}, BadgeShape.cookie),
                ],
              );
            },
          ),
        ),
      ),
    );
    expect(cards.largeText, isTrue);
    double top(String name) => tester.getTopLeft(find.text(name)).dy;
    expect(top('Print'), top('Sign'));
    expect(top('Share'), greaterThan(top('Sign')), reason: 'two to a row');
  });

  testWidgets("Windows' text box has an accent line with the focus", (
    tester,
  ) async {
    const accent = Color(0xFF0067C0);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(colorScheme: const ColorScheme.light(primary: accent)),
        home: Scaffold(
          body: Builder(
            builder: (context) =>
                TextField(decoration: windowsTextBox(context)),
          ),
        ),
      ),
    );
    final box = find.descendant(
      of: find.byType(InputDecorator),
      matching: find.byType(CustomPaint),
    );
    expect(box.first, isNot(paints..rect(color: accent)));
    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();
    expect(box.first, paints..rect(color: accent));
  });

  testWidgets('joined buttons shrink a long name onto one line', (
    tester,
  ) async {
    await pump(
      tester,
      Center(
        child: SizedBox(
          width: 300,
          child: JoinedButtons(
            choices: const [('a', 'My contents'), ('b', 'My bookmarks')],
            chosen: 'a',
            onChosen: (_) {},
          ),
        ),
      ),
      textScale: 2,
    );
    expect(tester.getSize(find.byType(TextButton).first).height, lessThan(64));
  });

  testWidgets('joined buttons choose, and only the chosen one is a pill', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    var chosen = 'Two';
    await pump(
      tester,
      Center(
        child: StatefulBuilder(
          builder: (context, setState) => JoinedButtons(
            choices: const [('One', 'One'), ('Two', 'Two'), ('Three', 'Three')],
            chosen: chosen,
            onChosen: (value) => setState(() => chosen = value),
          ),
        ),
      ),
    );
    BorderRadius corners(String name) {
      final material = tester.widget<Material>(
        find
            .ancestor(of: find.text(name), matching: find.byType(Material))
            .first,
      );
      return (material.shape! as RoundedRectangleBorder).borderRadius.resolve(
        TextDirection.ltr,
      );
    }

    const pill = BorderRadius.all(Radius.circular(24));
    expect(corners('Two'), pill);
    expect(
      corners('One'),
      const BorderRadius.horizontal(
        left: Radius.circular(24),
        right: Radius.circular(10),
      ),
    );
    await tester.tap(find.text('Three'));
    await tester.pumpAndSettle();
    expect(chosen, 'Three');
    expect(corners('Three'), pill);
    expect(corners('Two'), const BorderRadius.all(Radius.circular(10)));
    expect(
      tester.getSemantics(find.text('Three')),
      isSemantics(
        isSelected: true,
        isButton: true,
        isInMutuallyExclusiveGroup: true,
      ),
    );
    semantics.dispose();
  });

  testWidgets('a group has big corners only at its ends', (tester) async {
    Future<BorderRadius> corners(int index, int count) async {
      await pump(
        tester,
        GroupedRow(index: index, count: count, child: const Text('Row')),
      );
      final material = tester.widget<Material>(
        find.descendant(
          of: find.byType(GroupedRow),
          matching: find.byType(Material),
        ),
      );
      return (material.shape! as RoundedRectangleBorder).borderRadius
          as BorderRadius;
    }

    const big = Radius.circular(28);
    const small = Radius.circular(8);
    expect(
      await corners(0, 3),
      const BorderRadius.vertical(top: big, bottom: small),
    );
    expect(await corners(1, 3), const BorderRadius.all(small));
    expect(
      await corners(2, 3),
      const BorderRadius.vertical(top: small, bottom: big),
    );
    expect(await corners(0, 1), const BorderRadius.all(big));
  });
}
