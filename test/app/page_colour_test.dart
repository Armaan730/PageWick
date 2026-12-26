import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pagewick/app/theme/app_theme.dart';
import 'package:pagewick/app/theme/page_colour.dart';
import 'package:pagewick/app/theme/tokens.dart';
import 'package:pagewick/core/storage/settings_store.dart';
import 'package:pagewick/features/reader/page_colour_sheet.dart';
import 'package:pagewick/features/settings/reading_defaults_provider.dart';
import 'package:pagewick/l10n/app_localizations.dart';

import 'theme_test.dart' show contrast;

Matcher closeToColour(Color expected) => predicate<Color>(
  (c) =>
      (c.r - expected.r).abs() < 0.01 &&
      (c.g - expected.g).abs() < 0.01 &&
      (c.b - expected.b).abs() < 0.01,
  'close to $expected',
);

void main() {
  test('Normal leaves the pages alone', () {
    expect(PageColour.normal.filter, isNull);
    expect(PageColour.normal.apply(Colors.red), Colors.red);
  });

  for (final colour in PageColour.values.skip(1)) {
    group(colour.name, () {
      test('white becomes the paper and black the ink', () {
        expect(colour.apply(Colors.white), closeToColour(colour.paper!));
        expect(colour.apply(Colors.black), closeToColour(colour.ink!));
      });

      test('text stays easy to read (7:1 or more)', () {
        expect(contrast(colour.paper!, colour.ink!), greaterThan(7));
      });

      test('is a 4×5 matrix that keeps transparency', () {
        final m = colour.matrix!;
        expect(m, hasLength(20));
        expect(m.sublist(15), [0, 0, 0, 1, 0]);
      });
    });
  }

  for (final dark in [PageColour.night, PageColour.black]) {
    test('${dark.name} keeps hues: red stays red, grey stays grey', () {
      expect(dark.isDark, isTrue);
      final red = dark.apply(const Color(0xFFD03030));
      expect(red.r, greaterThan(red.g));
      expect(red.r, greaterThan(red.b));

      final grey = dark.apply(const Color(0xFF808080));
      expect((grey.r - grey.g).abs(), lessThan(0.05));
      expect((grey.g - grey.b).abs(), lessThan(0.05));
    });
  }

  // Up to 1.8 there were these two as well.
  for (final gone in ['grey', 'green']) {
    test('$gone, chosen in an earlier version, is Normal now', () async {
      SharedPreferences.setMockInitialValues({'pageColour': gone});
      final store = SettingsStore(await SharedPreferences.getInstance());
      expect(store.pageColour, PageColour.normal);
    });
  }

  testWidgets('the chooser saves the picked colour', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: [
        settingsStoreProvider.overrideWithValue(SettingsStore(prefs)),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: buildTheme(AppStyle.expressive, Brightness.light),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: const Scaffold(body: PageColourPanel()),
        ),
      ),
    );

    expect(container.read(pageColourProvider), PageColour.normal);
    await tester.tap(find.text('Night'));
    await tester.pumpAndSettle();

    expect(container.read(pageColourProvider), PageColour.night);
    expect(prefs.getString('pageColour'), 'night');
    expect(
      tester.getSemantics(find.bySemanticsLabel('Night')),
      isSemantics(isSelected: true, isButton: true),
    );
  });
}
