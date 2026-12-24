import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pagewick/app/theme/page_colour.dart';
import 'package:pagewick/app/theme/app_theme.dart';
import 'package:pagewick/app/theme/tokens.dart';
import 'package:pagewick/features/annotations/selection.dart';

double contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final (hi, lo) = la > lb ? (la, lb) : (lb, la);
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  // Desk blotter in every leather, Material in every colour and scheme, then
  // Expressive.
  final looks = {
    for (final leather in Leather.values)
      'blotter ${leather.name}': (Brightness b, bool black) =>
          buildTheme(AppStyle.blotter, b, leather: leather, black: black),
    for (final colour in MaterialColour.values)
      for (final scheme in MaterialScheme.values)
        'material ${colour.name} ${scheme.name}': (Brightness b, bool black) =>
            buildTheme(
              AppStyle.material,
              b,
              colour: colour,
              scheme: scheme,
              black: black,
            ),
    'expressive': (Brightness b, bool black) =>
        buildTheme(AppStyle.expressive, b, black: black),
  };
  for (final MapEntry(key: name, value: build) in looks.entries) {
    for (final (mode, brightness, black) in [
      ('light', Brightness.light, false),
      ('dark', Brightness.dark, false),
      ('black', Brightness.dark, true),
    ]) {
      group('$name $mode', () {
        final theme = build(brightness, black);
        final scheme = theme.colorScheme;
        final decor = theme.extension<PageWickDecor>()!;

        test('has the right brightness and the decor extension', () {
          expect(scheme.brightness, brightness);
          expect(decor, isNotNull);
        });

        // PLAN.md, Phase 6: 4.5:1 for text, 3:1 for marks such as the
        // progress line and the selected-tab rule.
        test('text and marks meet the contrast targets', () {
          expect(contrast(scheme.onSurface, scheme.surface), greaterThan(4.5));
          expect(
            contrast(scheme.onSurfaceVariant, scheme.surface),
            greaterThan(4.5),
          );
          expect(contrast(scheme.primary, scheme.surface), greaterThan(4.5));
          expect(contrast(scheme.onPrimary, scheme.primary), greaterThan(4.5));
          expect(
            contrast(scheme.onSecondaryContainer, scheme.secondaryContainer),
            greaterThan(4.5),
          );
          expect(
            contrast(scheme.onTertiaryContainer, scheme.tertiaryContainer),
            greaterThan(4.5),
          );
          expect(contrast(scheme.error, scheme.surface), greaterThan(4.5));
          expect(contrast(decor.progressFill, scheme.surface), greaterThan(3));
        });

        // The top bar: its title, both tab states and the tab rule.
        test('the top bar meets the contrast targets', () {
          final bar = theme.appBarTheme.backgroundColor ?? scheme.surface;
          final tabs = theme.tabBarTheme;
          final rule =
              (tabs.indicator as UnderlineTabIndicator?)?.borderSide.color;
          Color over(Color c) => Color.alphaBlend(c, bar);
          if (theme.appBarTheme.foregroundColor case final fg?) {
            expect(contrast(fg, bar), greaterThan(4.5));
          }
          if (tabs.labelColor case final c?) {
            expect(contrast(over(c), bar), greaterThan(4.5));
          }
          if (tabs.unselectedLabelColor case final c?) {
            expect(contrast(over(c), bar), greaterThan(4.5));
          }
          if (rule != null) expect(contrast(rule, bar), greaterThan(3));
        });

        // Home's tab bar: unselected names, and the selected one on its pill.
        test('the tab bar meets the contrast targets', () {
          final bar = decor.barBackground;
          final unselected = Color.alphaBlend(
            decor.onBar.withValues(alpha: 0.72),
            bar,
          );
          final pill = Color.alphaBlend(decor.tabPill, bar);
          expect(contrast(unselected, bar), greaterThan(4.5));
          expect(contrast(decor.onBar, pill), greaterThan(4.5));
        });

        // The reader: bar text and icons, the progress line, and the page
        // rail's tab against a white page and its grip against the tab.
        test('the reader bars and page rail meet the contrast targets', () {
          expect(contrast(decor.onBar, decor.barBackground), greaterThan(4.5));
          expect(contrast(decor.barMark, decor.barBackground), greaterThan(3));
          expect(contrast(decor.onBarMark, decor.barMark), greaterThan(4.5));
          expect(contrast(decor.railTab, Colors.white), greaterThan(3));
          expect(contrast(decor.railGrip, decor.railTab), greaterThan(3));
        });

        test('dock tools and icon badges meet the contrast targets', () {
          expect(
            contrast(decor.onBarChosen, decor.barChosen),
            greaterThan(4.5),
          );
          expect(contrast(decor.onBadge, decor.badge), greaterThan(4.5));
        });

        // The outline round a selected mark, or the line either side of it.
        test('the selection outline shows on every page colour', () {
          final outline = scheme.primary;
          for (final page in PageColour.values) {
            final paper = page.apply(Colors.white);
            expect(
              math.max(
                contrast(outline, paper),
                contrast(outlineHalo(outline), paper),
              ),
              greaterThan(3),
              reason: page.name,
            );
          }
        });
      });
    }
  }

  test('the blotter uses its green, and brass for marks', () {
    final light = buildTheme(AppStyle.blotter, Brightness.light);
    final dark = buildTheme(AppStyle.blotter, Brightness.dark);
    expect(light.colorScheme.primary, Tokens.blotterGreen);
    expect(
      light.extension<PageWickDecor>()!.progressFill,
      Tokens.blotterBrassDeep,
    );
    expect(dark.extension<PageWickDecor>()!.progressFill, Tokens.blotterBrass);
    expect(light.textTheme.titleLarge!.fontFamily, Tokens.serif);
    // The frame is Home's tab bar and the reader's bars; top bars are paper.
    expect(
      light.extension<PageWickDecor>()!.barBackground,
      Tokens.blotterGreen,
    );
    expect(light.appBarTheme.backgroundColor, Leather.green.light.paper);
  });

  for (final style in AppStyle.values) {
    test('${style.name}: black backgrounds are black, in dark mode only', () {
      final black = buildTheme(style, Brightness.dark, black: true);
      final decor = black.extension<PageWickDecor>()!;
      for (final colour in [
        black.colorScheme.surface,
        black.scaffoldBackgroundColor,
        decor.barBackground,
        decor.readerBackdrop,
      ]) {
        expect(colour, const Color(0xFF000000));
      }
      // Material would tint the top bar once the screen scrolls under it.
      expect(black.colorScheme.surfaceTint.a, 0);
      // Nothing else would show where a black bar ends.
      expect(decor.barLine, isNotNull);

      final light = buildTheme(style, Brightness.light, black: true);
      final usual = buildTheme(style, Brightness.light);
      expect(light.colorScheme, usual.colorScheme);
      expect(light.extension<PageWickDecor>()!.barLine, isNull);
    });
  }

  // The Style sheet is open while the styles cross-fade. A colour only one
  // of them names would fade through see-through.
  test('a sheet stays solid while the style changes', () {
    for (final brightness in Brightness.values) {
      for (final from in AppStyle.values) {
        for (final to in AppStyle.values) {
          final halfway = ThemeData.lerp(
            buildTheme(from, brightness),
            buildTheme(to, brightness),
            0.5,
          );
          expect(halfway.bottomSheetTheme.backgroundColor!.a, 1);
        }
      }
    }
  });

  test('Expressive: green, honey on the bars, bold names, big corners', () {
    for (final (brightness, palette) in [
      (Brightness.light, ExpressivePalette.greenLight),
      (Brightness.dark, ExpressivePalette.greenDark),
    ]) {
      final theme = buildTheme(AppStyle.expressive, brightness);
      final decor = theme.extension<PageWickDecor>()!;
      expect(theme.colorScheme.primary, palette.primary);
      expect(decor.barMark, palette.honey);
      expect(decor.documentTitle.fontFamily, Tokens.materialFont);
      expect(decor.documentTitle.fontWeight, FontWeight.w700);
      expect(theme.textTheme.titleLarge!.fontWeight, FontWeight.w700);
      expect(decor.cardRadius, Tokens.expressiveRadius);
    }
    // The other two styles keep the corners they had.
    for (final style in [AppStyle.blotter, AppStyle.material]) {
      final decor = buildTheme(
        style,
        Brightness.light,
      ).extension<PageWickDecor>()!;
      expect(decor.cardRadius, Tokens.blotterRadius);
    }
  });

  test('Material sets all its text in Atkinson Hyperlegible', () {
    final theme = buildTheme(AppStyle.material, Brightness.light);
    for (final style in [
      theme.textTheme.titleLarge,
      theme.textTheme.bodyMedium,
      theme.textTheme.labelLarge,
      theme.extension<PageWickDecor>()!.documentTitle,
    ]) {
      expect(style!.fontFamily, Tokens.materialFont);
    }
    // Atkinson is wide already; Material's extra spacing is taken off.
    expect(theme.textTheme.bodyLarge!.letterSpacing, 0);
    expect(theme.textTheme.titleMedium!.letterSpacing, 0);
  });
}
