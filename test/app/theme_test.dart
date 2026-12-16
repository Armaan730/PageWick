import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pagewick/app/theme/app_theme.dart';
import 'package:pagewick/app/theme/tokens.dart';

double contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final (hi, lo) = la > lb ? (la, lb) : (lb, la);
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  // Desk blotter, then Material in every colour and scheme.
  final looks = {
    'blotter': (Brightness b) => buildTheme(AppStyle.blotter, b),
    for (final colour in MaterialColour.values)
      for (final scheme in MaterialScheme.values)
        'material ${colour.name} ${scheme.name}': (Brightness b) =>
            buildTheme(AppStyle.material, b, colour: colour, scheme: scheme),
  };
  for (final MapEntry(key: name, value: build) in looks.entries) {
    for (final brightness in Brightness.values) {
      group('$name ${brightness.name}', () {
        final theme = build(brightness);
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
          expect(contrast(decor.railTab, Colors.white), greaterThan(3));
          expect(contrast(decor.railGrip, decor.railTab), greaterThan(3));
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
    expect(light.appBarTheme.backgroundColor, Tokens.blotterLight.paper);
  });

  // The Style sheet is open while the styles cross-fade. A colour only one
  // of them names would fade through see-through.
  test('a sheet stays solid while the style changes', () {
    for (final brightness in Brightness.values) {
      final halfway = ThemeData.lerp(
        buildTheme(AppStyle.blotter, brightness),
        buildTheme(AppStyle.material, brightness),
        0.5,
      );
      expect(halfway.bottomSheetTheme.backgroundColor!.a, 1);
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
