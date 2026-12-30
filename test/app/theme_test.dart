import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pagewick/app/theme/page_colour.dart';
import 'package:pagewick/app/theme/app_theme.dart';
import 'package:pagewick/app/theme/tokens.dart';
import 'package:pagewick/app/theme/windows_accent.dart';
import 'package:pagewick/app/theme/windows_theme.dart';
import 'package:pagewick/features/annotations/selection.dart';

double contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final (hi, lo) = la > lb ? (la, lb) : (lb, la);
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  // The shades Windows makes of a colour, from the lightest to the darkest.
  List<Color> shadesOf(Color colour) => [
    for (final light in [.75, .5, .25])
      Color.lerp(colour, const Color(0xFFFFFFFF), light)!,
    colour,
    for (final dark in [.2, .4, .6])
      Color.lerp(colour, const Color(0xFF000000), dark)!,
  ];

  // Expressive in every colour, Material in every colour and scheme, and
  // Windows with its own accents and PageWick's.
  final looks = {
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
    for (final colour in ExpressiveColour.values)
      'expressive ${colour.name}': (Brightness b, bool black) =>
          buildTheme(AppStyle.expressive, b, expressive: colour, black: black),
    for (final (name, accent) in [
      ('blue', windowsBlue),
      // The hardest ones to read.
      ('yellow', windowsAccentFrom(shadesOf(const Color(0xFFFFB900)))),
      ('grey', windowsAccentFrom(shadesOf(const Color(0xFF7A7574)))),
      ('navy', windowsAccentFrom(shadesOf(const Color(0xFF0B1F5C)))),
      ('white', windowsAccentFrom(shadesOf(const Color(0xFFFFFFFF)))),
      ('black', windowsAccentFrom(shadesOf(const Color(0xFF000000)))),
      for (final colour in ExpressiveColour.values)
        (colour.name, (light: colour.light.primary, dark: colour.dark.primary)),
    ])
      'windows $name': (Brightness b, _) => buildWindowsTheme(b, accent),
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

        // The dock's tools that aren't chosen.
        test('the dock meets the contrast targets', () {
          final bar = decor.barBackground;
          final unselected = Color.alphaBlend(
            decor.onBar.withValues(alpha: 0.72),
            bar,
          );
          expect(contrast(unselected, bar), greaterThan(4.5));
        });

        // The reader: bar text and icons, the progress line, and the page
        // rail's tab against a white page and its grip against the tab.
        test('the reader bars and page rail meet the contrast targets', () {
          expect(contrast(decor.onBar, decor.barBackground), greaterThan(4.5));
          expect(contrast(decor.barMark, decor.barBackground), greaterThan(3));
          expect(contrast(decor.onBarMark, decor.barMark), greaterThan(4.5));
          expect(contrast(decor.railTab, Colors.white), greaterThan(3));
          expect(contrast(decor.railGrip, decor.railTab), greaterThan(3));
          // On dark pages the tab or its outline, in the grip's colour.
          for (final page in [PageColour.night, PageColour.black]) {
            expect(
              math.max(
                contrast(decor.railGrip, page.paper!),
                contrast(decor.railTab, page.paper!),
              ),
              greaterThan(3),
            );
          }
        });

        test('dock tools and icon badges meet the contrast targets', () {
          expect(
            contrast(decor.onBarChosen, decor.barChosen),
            greaterThan(4.5),
          );
          expect(contrast(decor.onBadge, decor.badge), greaterThan(4.5));
        });

        // The outline round a selected mark, or the line either side of it.
        test("Continue reading's card meets the contrast targets", () {
          expect(contrast(decor.barMark, decor.hero), greaterThan(3));
          expect(contrast(decor.onHero, decor.hero), greaterThan(4.5));
        });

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

        // Most things are on cards.
        test('words on cards can be read', () {
          for (final card in [
            scheme.surfaceContainerLowest,
            scheme.surfaceContainerLow,
            scheme.surfaceContainer,
            scheme.surfaceContainerHigh,
            scheme.surfaceContainerHighest,
          ]) {
            expect(contrast(scheme.onSurface, card), greaterThan(4.5));
            expect(contrast(scheme.onSurfaceVariant, card), greaterThan(4.5));
          }
          for (final card in [
            scheme.surfaceContainerLow,
            scheme.surfaceContainer,
          ]) {
            expect(contrast(scheme.primary, card), greaterThan(4.5));
            expect(contrast(scheme.error, card), greaterThan(4.5));
          }
          expect(contrast(scheme.onError, scheme.error), greaterThan(4.5));
          expect(
            contrast(scheme.onInverseSurface, scheme.inverseSurface),
            greaterThan(4.5),
          );
          expect(
            contrast(scheme.inversePrimary, scheme.inverseSurface),
            greaterThan(4.5),
          );
        });

        // A sheet's buttons and rows are cards on it.
        test('a card shows on a sheet', () {
          for (final under in [scheme.surface, scheme.surfaceContainerLow]) {
            expect(contrast(scheme.surfaceContainer, under), greaterThan(1.1));
          }
        });

        // Boxes to fill in and stamps, drawn on the page itself.
        test('marks show on every page', () {
          for (final page in PageColour.values) {
            expect(
              contrast(
                page.isDark ? decor.darkPageMark : decor.pageMark,
                page.apply(Colors.white),
              ),
              greaterThan(3),
              reason: page.name,
            );
          }
        });
      });
    }
  }

  test("Windows' accent is the shade its own apps use, if it can be read", () {
    const shades = [
      Color(0xFF99EBFF),
      Color(0xFF4CC2FF),
      Color(0xFF0091F8),
      Color(0xFF0078D4),
      Color(0xFF0067C0),
      Color(0xFF003E92),
      Color(0xFF001A68),
    ];
    expect(windowsAccentFrom(shades), windowsBlue);
    final yellow = windowsAccentFrom(shadesOf(const Color(0xFFFFB900)));
    expect(contrast(yellow.light, const Color(0xFFFFFFFF)), greaterThan(4.5));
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

  test('Expressive: each colour is its own, green by default', () {
    for (final brightness in Brightness.values) {
      expect({
        for (final colour in ExpressiveColour.values)
          buildTheme(
            AppStyle.expressive,
            brightness,
            expressive: colour,
          ).colorScheme.primary,
      }, hasLength(ExpressiveColour.values.length));
    }
    expect(
      buildTheme(AppStyle.expressive, Brightness.light).colorScheme.primary,
      ExpressiveColour.green.light.primary,
    );
  });

  test('Expressive: green, honey on the bars, bold names', () {
    for (final (brightness, palette) in [
      (Brightness.light, ExpressivePalette.greenLight),
      (Brightness.dark, ExpressivePalette.greenDark),
    ]) {
      final theme = buildTheme(AppStyle.expressive, brightness);
      final decor = theme.extension<PageWickDecor>()!;
      expect(theme.colorScheme.primary, palette.primary);
      expect(decor.barMark, palette.honey);
      expect(decor.documentTitle.fontFamily, Tokens.font);
      expect(decor.documentTitle.fontWeight, FontWeight.w700);
      expect(theme.textTheme.titleLarge!.fontWeight, FontWeight.w700);
    }
  });

  test('Material looks like Expressive but for its colours', () {
    for (final brightness in Brightness.values) {
      final material = buildTheme(AppStyle.material, brightness);
      final expressive = buildTheme(AppStyle.expressive, brightness);
      expect(material.cardTheme.shape, expressive.cardTheme.shape);
      expect(material.dialogTheme.shape, expressive.dialogTheme.shape);
      expect(
        material.textTheme.titleLarge!.fontWeight,
        expressive.textTheme.titleLarge!.fontWeight,
      );
      expect(
        material.extension<PageWickDecor>()!.documentTitle.fontWeight,
        FontWeight.w700,
      );
    }
  });

  test('all text is in Atkinson Hyperlegible', () {
    final theme = buildTheme(AppStyle.material, Brightness.light);
    for (final style in [
      theme.textTheme.titleLarge,
      theme.textTheme.bodyMedium,
      theme.textTheme.labelLarge,
      theme.extension<PageWickDecor>()!.documentTitle,
    ]) {
      expect(style!.fontFamily, Tokens.font);
    }
    // Atkinson is wide already; Material's extra spacing is taken off.
    expect(theme.textTheme.bodyLarge!.letterSpacing, 0);
    expect(theme.textTheme.titleMedium!.letterSpacing, 0);
  });
}
