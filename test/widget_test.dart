import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

ThemeMode currentThemeMode(WidgetTester tester) =>
    tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode!;

void main() {
  group('theme', () {
    testWidgets('choosing Dark in settings applies and saves it', (
      tester,
    ) async {
      final prefs = await pumpApp(tester);
      expect(currentThemeMode(tester), ThemeMode.system);

      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dark'));
      await tester.pumpAndSettle();

      expect(currentThemeMode(tester), ThemeMode.dark);
      expect(prefs.getString('themeMode'), 'dark');
    });

    testWidgets('a saved theme is used on the next launch', (tester) async {
      await pumpApp(
        tester,
        prefsValues: {'onboardingDone': true, 'themeMode': 'light'},
      );

      expect(currentThemeMode(tester), ThemeMode.light);
    });
  });

  group('onboarding', () {
    testWidgets('first launch without access asks for it', (tester) async {
      await pumpApp(
        tester,
        source: FakeDocumentSource(access: false),
        prefsValues: {},
      );

      expect(find.text('Let Pagewick find your PDFs'), findsOneWidget);
    });

    testWidgets('"Not now" goes home and explains the missing access', (
      tester,
    ) async {
      final prefs = await pumpApp(
        tester,
        source: FakeDocumentSource(access: false),
        prefsValues: {},
      );

      await tester.tap(find.text('Not now'));
      await tester.pumpAndSettle();

      expect(find.text("Pagewick can't see your folders"), findsOneWidget);
      expect(prefs.getBool('onboardingDone'), isTrue);
    });

    testWidgets('"Allow access" goes home and lists the folder', (
      tester,
    ) async {
      final source = FakeDocumentSource(access: false);
      await pumpApp(tester, source: source, prefsValues: {});

      await tester.tap(find.text('Allow access'));
      await tester.pumpAndSettle();

      expect(source.requests, 1);
      expect(find.text('book.pdf'), findsOneWidget);
    });

    testWidgets('is skipped when access was already granted', (tester) async {
      await pumpApp(tester, prefsValues: {});

      expect(find.text('Let Pagewick find your PDFs'), findsNothing);
      expect(find.text('book.pdf'), findsOneWidget);
    });
  });

  group('folder browser', () {
    testWidgets('lists folders first, then PDFs with size and date', (
      tester,
    ) async {
      await pumpApp(tester);

      expect(
        tester.getTopLeft(find.text('Download')).dy,
        lessThan(tester.getTopLeft(find.text('book.pdf')).dy),
      );
      expect(find.text('1.5 KB, Nov 30, 2026'), findsOneWidget);
    });

    testWidgets('opens a folder on its own screen', (tester) async {
      await pumpApp(tester);

      await tester.tap(find.text('Download'));
      await tester.pumpAndSettle();

      expect(find.widgetWithText(AppBar, 'Download'), findsOneWidget);
    });

    testWidgets('"Allow access" on the no-access view requests it', (
      tester,
    ) async {
      final source = FakeDocumentSource(access: false);
      await pumpApp(tester, source: source);

      await tester.tap(find.text('Allow access'));
      await tester.pumpAndSettle();

      expect(source.requests, 1);
      expect(find.text('book.pdf'), findsOneWidget);
    });
  });
}
