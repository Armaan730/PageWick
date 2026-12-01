import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:xpdf/core/platform/document_source.dart';

import 'helpers.dart';

ThemeMode currentThemeMode(WidgetTester tester) =>
    tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode!;

void main() {
  group('opening', openingTests);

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

    testWidgets('keep-screen-on is on by default and can be turned off', (
      tester,
    ) async {
      final prefs = await pumpApp(tester);
      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();

      final toggle = find.widgetWithText(
        SwitchListTile,
        'Keep the screen on while reading',
      );
      expect(tester.widget<SwitchListTile>(toggle).value, isTrue);

      await tester.tap(toggle);
      await tester.pumpAndSettle();

      expect(tester.widget<SwitchListTile>(toggle).value, isFalse);
      expect(prefs.getBool('keepScreenOn'), isFalse);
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

void openingTests() {
  testWidgets('a shared file that is not a PDF shows a clear error', (
    tester,
  ) async {
    final dir = Directory.systemTemp.createTempSync('xpdf_test');
    final text = File('${dir.path}/notes.pdf')..writeAsStringSync('hello');
    final source = FakeDocumentSource(resolvedPath: text.path);
    await pumpApp(tester, source: source);

    source.incoming.add(const IncomingFile(uri: 'content://files/1'));
    await pumpUntilFound(tester, find.text("This file isn't a PDF."));

    expect(find.text("Can't open this file"), findsOneWidget);
  });

  testWidgets('no space for a shared file is explained', (tester) async {
    await pumpApp(
      tester,
      source: FakeDocumentSource(
        initialFile: const IncomingFile(uri: 'content://gmail/1'),
        importError: const DocumentAccessException(
          DocumentAccessFailure.noSpace,
        ),
      ),
    );
    await pumpUntilFound(
      tester,
      find.textContaining("isn't enough free space"),
    );

    expect(find.textContaining("isn't enough free space"), findsOneWidget);
  });

  testWidgets('a wrong password asks again; Cancel goes back', (tester) async {
    final source = FakeDocumentSource(resolvedPath: tempPdf('locked.pdf').path);
    await pumpApp(
      tester,
      source: source,
      pdf: FakePdfService(password: 'xpdf123'),
    );

    source.incoming.add(
      const IncomingFile(uri: 'content://files/2', displayName: 'locked.pdf'),
    );
    await pumpUntilFound(tester, find.text('Password needed'));
    expect(
      find.text('"locked.pdf" is protected with a password.'),
      findsOneWidget,
    );

    await tester.enterText(find.byType(TextField), 'wrong');
    await tester.tap(find.text('Open'));
    await pumpUntilFound(
      tester,
      find.text("That password isn't right. Try again."),
    );

    await tester.tap(find.text('Cancel'));
    await pumpUntilGone(tester, find.text('Password needed'));
    await pumpUntilGone(tester, find.widgetWithText(AppBar, 'locked.pdf'));
    expect(find.text('Password needed'), findsNothing);
    expect(find.text('book.pdf'), findsOneWidget); // back on the home screen
  });

  testWidgets('a start-up file is taken only once', (tester) async {
    final source = FakeDocumentSource(
      initialFile: const IncomingFile(uri: 'content://gmail/1'),
      importError: const DocumentAccessException(DocumentAccessFailure.io),
    );
    await pumpApp(tester, source: source);

    expect(await source.takeInitialFile(), isNull);
  });
}
