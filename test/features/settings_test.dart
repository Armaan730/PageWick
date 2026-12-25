import 'dart:io';

import 'package:archive/archive.dart';
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:pagewick/app/licenses.dart';
import 'package:pagewick/app/theme/app_theme.dart';
import 'package:pagewick/app/theme/tokens.dart';
import 'package:pagewick/core/storage/database.dart';
import 'package:pagewick/core/storage/tables.dart';
import 'package:pagewick/core/util/logger.dart';
import 'package:pagewick/features/backup/library_backup.dart';
import 'package:pagewick/features/library/library_repository.dart';
import 'package:pagewick/features/library/thumbnail_cache.dart';

import '../helpers.dart';

void main() {
  /// A phone-sized screen (360 × 800), so every setting is on screen.
  void usePhoneSize(WidgetTester tester) {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
  }

  Future<void> openSettings(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
  }

  /// Scrolls a settings entry onto the screen, then taps it.
  /// (Tiles far below aren't built yet, so scroll until one exists first.)
  Future<void> tapSetting(WidgetTester tester, String text) async {
    await tester.scrollUntilVisible(find.text(text), 100);
    await tester.ensureVisible(find.text(text));
    await tester.pumpAndSettle();
    await tester.tap(find.text(text));
  }

  /// What a settings row says it's set to.
  Finder rowValue(String title, String value) => find.descendant(
    of: find.widgetWithText(ListTile, title),
    matching: find.text(value),
  );

  Future<void> recordAt(AppDatabase db, String hash, String path) =>
      LibraryRepository(db).recordOpened(
        hash: hash,
        path: path,
        sourceKind: SourceKind.imported,
        displayName: p.basename(path),
        sizeBytes: 10,
        mtime: DateTime(2026),
        pageCount: 1,
        hasTextLayer: true,
        isEncrypted: false,
        openedAt: DateTime(2026, 12, 1),
      );

  testWidgets('Expressive green is the default style; Material can be chosen', (
    tester,
  ) async {
    usePhoneSize(tester);
    final prefs = await pumpApp(tester);
    Color primary() =>
        Theme.of(tester.element(find.byType(Scaffold).first))
            .colorScheme
            .primary;
    expect(primary(), ExpressivePalette.greenLight.primary);

    await openSettings(tester);
    expect(rowValue('Style', 'Expressive, green'), findsOneWidget);
    await tester.tap(find.text('Style'));
    await tester.pumpAndSettle();
    expect(find.text('Scheme'), findsNothing);
    await tester.tap(find.text('Material'));
    await tester.pumpAndSettle();

    expect(prefs.getString('appStyle'), 'material');
    expect(primary(), isNot(ExpressivePalette.greenLight.primary));
    // The sheet stays open, so the other style can be compared.
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(rowValue('Style', 'Material'), findsOneWidget);

    await tester.tap(find.text('Expressive').first);
    await tester.pumpAndSettle();
    expect(prefs.getString('appStyle'), 'expressive');
    expect(primary(), ExpressivePalette.greenLight.primary);
  });

  // Desk blotter was the default until 1.7, and had five leathers.
  for (final (saved, colour) in [
    (<String, Object>{}, ExpressiveColour.green),
    ({'appStyle': 'blotter'}, ExpressiveColour.green),
    for (final name in ['green', 'oxblood', 'navy', 'walnut', 'black'])
      ({'leather': name}, ExpressiveColour.values.byName(name)),
    // A colour chosen since counts, not the leather from before.
    (
      {'appStyle': 'blotter', 'leather': 'navy', 'expressiveColour': 'teal'},
      ExpressiveColour.teal,
    ),
  ]) {
    testWidgets('from an earlier version, with $saved: ${colour.name}', (
      tester,
    ) async {
      await pumpApp(tester, prefsValues: {'onboardingDone': true, ...saved});
      expect(
        Theme.of(tester.element(find.byType(Scaffold).first))
            .colorScheme
            .primary,
        colour.light.primary,
      );
    });
  }

  testWidgets('Expressive can be another colour, and is kept', (tester) async {
    usePhoneSize(tester);
    final handle = tester.ensureSemantics();
    final prefs = await pumpApp(
      tester,
      prefsValues: {'onboardingDone': true, 'appStyle': 'expressive'},
    );
    await openSettings(tester);
    await tester.tap(find.text('Style'));
    await tester.pumpAndSettle();
    expect(
      tester.getSemantics(find.bySemanticsLabel('Colour: Green')),
      isSemantics(isSelected: true, isButton: true),
    );
    for (final colour in ExpressiveColour.values) {
      final name = '${colour.name[0].toUpperCase()}${colour.name.substring(1)}';
      await tester.tap(find.bySemanticsLabel('Colour: $name'));
      await tester.pumpAndSettle();
      expect(prefs.getString('expressiveColour'), colour.name);
      expect(rowValue('Style', 'Expressive, ${colour.name}'), findsOneWidget);
      // The sheet is still open, and what's behind it has changed.
      expect(
        Theme.of(tester.element(find.byType(Scaffold).first))
            .colorScheme
            .primary,
        colour.light.primary,
      );
    }
    handle.dispose();
  });

  testWidgets('a saved Expressive colour is used on the next launch', (
    tester,
  ) async {
    await pumpApp(
      tester,
      prefsValues: {
        'onboardingDone': true,
        'appStyle': 'expressive',
        'expressiveColour': 'navy',
      },
    );
    expect(
      Theme.of(tester.element(find.byType(Scaffold).first)).colorScheme.primary,
      ExpressiveColour.navy.light.primary,
    );
  });

  testWidgets('dark mode can have black backgrounds', (tester) async {
    usePhoneSize(tester);
    final prefs = await pumpApp(tester);
    Color surface() =>
        Theme.of(tester.element(find.byType(Scaffold).first))
            .colorScheme
            .surface;
    await openSettings(tester);
    await tester.tap(find.text('Theme'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Black backgrounds'));
    await tester.pumpAndSettle();
    expect(prefs.getBool('blackBackgrounds'), isTrue);
    expect(rowValue('Theme', 'System, black'), findsOneWidget);
    // The test's system theme is light, so nothing is black yet.
    expect(surface(), ExpressivePalette.greenLight.surface);

    await tester.tap(find.text('Light'));
    await tester.pumpAndSettle();
    expect(rowValue('Theme', 'Light'), findsOneWidget);

    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(rowValue('Theme', 'Dark, black'), findsOneWidget);
    expect(surface(), const Color(0xFF000000));
  });

  testWidgets('Material can be another colour and scheme', (tester) async {
    usePhoneSize(tester);
    final prefs = await pumpApp(tester);
    ColorScheme scheme() =>
        Theme.of(tester.element(find.byType(Scaffold).first)).colorScheme;
    ColorScheme expected(MaterialColour colour, MaterialScheme scheme) =>
        buildTheme(
          AppStyle.material,
          Brightness.light,
          colour: colour,
          scheme: scheme,
        ).colorScheme;
    await openSettings(tester);
    await tester.tap(find.text('Style'));
    await tester.pumpAndSettle();
    // Only the Material style has them.
    expect(find.text('Scheme'), findsNothing);
    await tester.tap(find.text('Material'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Candle-wood brown'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Colour: Sea teal'));
    await tester.pumpAndSettle();
    expect(prefs.getString('materialColour'), 'teal');
    expect(find.textContaining('Sea teal'), findsOneWidget);
    expect(
      scheme().primary,
      expected(MaterialColour.teal, MaterialScheme.tonalSpot).primary,
    );

    await tester.tap(find.text('Vibrant'));
    await tester.pumpAndSettle();
    expect(prefs.getString('materialScheme'), 'vibrant');
    expect(find.text('Fuller colour everywhere'), findsOneWidget);
    expect(
      scheme().primary,
      expected(MaterialColour.teal, MaterialScheme.vibrant).primary,
    );

    // Monochrome has no use for a colour, but the choice is kept.
    await tester.tap(find.text('Monochrome'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Colour: Sage'));
    await tester.pumpAndSettle();
    expect(prefs.getString('materialColour'), 'teal');
  });

  testWidgets('a saved colour and scheme are used on the next launch', (
    tester,
  ) async {
    await pumpApp(
      tester,
      prefsValues: {
        'onboardingDone': true,
        'appStyle': 'material',
        'materialColour': 'dusk',
        'materialScheme': 'fidelity',
        'themeMode': 'dark',
      },
    );
    expect(
      Theme.of(tester.element(find.byType(Scaffold).first)).colorScheme.primary,
      buildTheme(
        AppStyle.material,
        Brightness.dark,
        colour: MaterialColour.dusk,
        scheme: MaterialScheme.fidelity,
      ).colorScheme.primary,
    );
  });

  testWidgets('black backgrounds are used on the next launch', (tester) async {
    await pumpApp(
      tester,
      prefsValues: {
        'onboardingDone': true,
        'expressiveColour': 'walnut',
        'blackBackgrounds': true,
        'themeMode': 'dark',
      },
    );
    final theme = Theme.of(tester.element(find.byType(Scaffold).first));
    expect(theme.colorScheme.primary, ExpressiveColour.walnut.dark.primary);
    expect(theme.colorScheme.surface, const Color(0xFF000000));
  });

  testWidgets('page colour is saved', (tester) async {
    usePhoneSize(tester);
    final prefs = await pumpApp(tester);
    await openSettings(tester);

    await tapSetting(tester, 'Page colour');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sepia'));
    await tester.pumpAndSettle();

    expect(prefs.getString('pageColour'), 'sepia');
    expect(rowValue('Page colour', 'Sepia'), findsOneWidget);
  });

  // These say what they are themselves, so they must offer the tap too.
  testWidgets('TalkBack can choose a style and a page colour', (tester) async {
    final semantics = tester.ensureSemantics();
    usePhoneSize(tester);
    final prefs = await pumpApp(tester);
    await openSettings(tester);

    await tester.tap(find.text('Style'));
    await tester.pumpAndSettle();
    tester.semantics.tap(find.semantics.byLabel('Material'));
    await tester.pumpAndSettle();
    expect(prefs.getString('appStyle'), 'material');

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tapSetting(tester, 'Page colour');
    await tester.pumpAndSettle();
    tester.semantics.tap(find.semantics.byLabel('Sepia'));
    await tester.pumpAndSettle();
    expect(prefs.getString('pageColour'), 'sepia');
    semantics.dispose();
  });

  testWidgets('reading defaults are saved', (tester) async {
    usePhoneSize(tester);
    final prefs = await pumpApp(tester);
    await openSettings(tester);

    expect(rowValue('PDFs open with', 'Scroll, fit width'), findsOneWidget);
    await tester.tap(find.text('PDFs open with'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fit page'));
    await tester.pumpAndSettle();
    expect(prefs.getBool('defaultFitWidth'), isFalse);
    expect(rowValue('PDFs open with', 'Scroll, fit page'), findsOneWidget);

    await tester.tap(find.text('One page'));
    await tester.pumpAndSettle();
    expect(prefs.getString('defaultScrollMode'), 'paged');
    expect(rowValue('PDFs open with', 'One page'), findsOneWidget);

    // One page always shows the whole page, so there's no fit to choose.
    await tester.tap(find.text('Fit width'));
    await tester.pumpAndSettle();
    expect(prefs.getBool('defaultFitWidth'), isFalse);
  });

  testWidgets('with large text, a value goes under its name', (tester) async {
    usePhoneSize(tester);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpApp(tester);
    await openSettings(tester);

    final row = find.widgetWithText(ListTile, 'Style');
    expect(tester.widget<ListTile>(row).trailing, isNull);
    expect(rowValue('Style', 'Expressive, green'), findsOneWidget);
  });

  testWidgets('clearing the Recent list asks first', (tester) async {
    usePhoneSize(tester);
    final db = AppDatabase(NativeDatabase.memory());
    await tester.runAsync(() => recordAt(db, 'a', '/a.pdf'));
    await pumpApp(tester, db: db);
    await openSettings(tester);
    Future<DateTime?> openedAt() async =>
        (await tester.runAsync(() => LibraryRepository(db).findByHash('a')))!
            .lastOpenedAt;

    await tapSetting(tester, 'Clear the Recent list');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(await openedAt(), isNotNull);

    await tapSetting(tester, 'Clear the Recent list');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Clear'));
    await pumpUntilFound(tester, find.text('Recent list cleared'));

    expect(await openedAt(), isNull);
  });

  group('imported copies', () {
    testWidgets('lists the copies and deletes one with its data', (
      tester,
    ) async {
      usePhoneSize(tester);
      final storage = Directory.systemTemp.createTempSync('pagewick_imported');
      final imported = Directory(p.join(storage.path, 'imported'))
        ..createSync();
      final keep = File(p.join(imported.path, 'keep.pdf'))
        ..writeAsBytesSync(List.filled(2048, 0));
      final gone = File(p.join(imported.path, 'shared.pdf'))
        ..writeAsBytesSync(List.filled(1024, 0));
      final thumb = File(p.join(storage.path, 'thumbs', 'h1.png'))
        ..createSync(recursive: true);
      final db = AppDatabase(NativeDatabase.memory());
      await tester.runAsync(() => recordAt(db, 'h1', gone.path));

      await pumpApp(tester, db: db, storage: storage);
      await openSettings(tester);
      await pumpUntilFound(tester, rowValue('Imported copies', '3.0 KB'));
      await tapSetting(tester, 'Imported copies');
      await pumpUntilFound(tester, find.text('shared.pdf'));
      await tester.pumpAndSettle(); // let the page finish sliding in

      expect(find.text('keep.pdf'), findsOneWidget);
      expect(find.text('2 files, 3.0 KB'), findsOneWidget);

      await tester.tap(
        find.descendant(
          of: find.widgetWithText(ListTile, 'shared.pdf'),
          matching: find.byTooltip('Delete'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Delete "shared.pdf"?'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Delete'));
      await pumpUntilGone(tester, find.text('shared.pdf'));

      expect(gone.existsSync(), isFalse);
      expect(keep.existsSync(), isTrue);
      expect(thumb.existsSync(), isFalse);
      expect(
        await tester.runAsync(() => LibraryRepository(db).findByHash('h1')),
        isNull,
      );
      expect(find.text('1 file, 2.0 KB'), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(rowValue('Imported copies', '2.0 KB'), findsOneWidget);
    });

    testWidgets('says so when there are none', (tester) async {
      usePhoneSize(tester);
      await pumpApp(tester);
      await openSettings(tester);
      await pumpUntilFound(tester, rowValue('Imported copies', 'None'));
      await tapSetting(tester, 'Imported copies');
      await pumpUntilFound(tester, find.textContaining('No imported copies'));

      expect(find.textContaining('No imported copies'), findsOneWidget);
    });
  });

  group('about', () {
    setUp(
      () => PackageInfo.setMockInitialValues(
        appName: 'PageWick',
        packageName: 'com.armaan730.pagewick',
        version: '1.2.3',
        buildNumber: '4',
        buildSignature: '',
      ),
    );

    Future<void> openAbout(WidgetTester tester) async {
      usePhoneSize(tester);
      await pumpApp(tester);
      await openSettings(tester);
      await tapSetting(tester, 'About PageWick');
      await tester.pumpAndSettle();
    }

    testWidgets('shows the version and the links', (tester) async {
      await openAbout(tester);

      expect(find.text('Version 1.2.3'), findsOneWidget);
      expect(find.text('Source code'), findsOneWidget);
      expect(find.text('Report a problem'), findsOneWidget);
      expect(find.text('Privacy'), findsOneWidget);
      expect(find.text('Open-source licences'), findsOneWidget);
    });

    testWidgets('Share logs shows the log, with paths shortened', (
      tester,
    ) async {
      await openAbout(tester);
      ProviderScope.containerOf(tester.element(find.text('Version 1.2.3')))
          .read(loggerProvider)
          .info('opened /storage/emulated/0/Private/x.pdf');

      await tester.tap(find.text('Share logs'));
      await pumpUntilFound(tester, find.textContaining('…/x.pdf'));

      expect(find.textContaining('Private'), findsNothing);
      expect(find.byTooltip('Share'), findsOneWidget);
    });
  });

  testWidgets('the licences page includes PDFium', (tester) async {
    registerBundledLicenses();
    final packages = await tester.runAsync(
      () => LicenseRegistry.licenses.expand((l) => l.packages).toSet(),
    );

    expect(packages, contains('PDFium'));
    expect(packages, contains('PDFium: FreeType'));
    expect(packages, contains('Literata (font)'));
    expect(packages, contains('Atkinson Hyperlegible (font)'));
  });

  group('backup', () {
    testWidgets('Back up library saves a zip to Downloads', (tester) async {
      usePhoneSize(tester);
      final source = FakeDocumentSource();
      final db = AppDatabase(NativeDatabase.memory());
      await tester.runAsync(() => recordAt(db, 'a' * 64, '/a.pdf'));
      await pumpApp(tester, source: source, db: db);
      await openSettings(tester);

      await tapSetting(tester, 'Back up library');
      await pumpUntilFound(tester, find.textContaining('Saved to Downloads'));

      final name = source.downloads.keys.single;
      expect(name, startsWith('PageWick-backup-'));
      final zip = ZipDecoder().decodeBytes(source.downloads[name]!);
      expect(zip.findFile('manifest.json'), isNotNull);
      expect(zip.findFile('library.sqlite'), isNotNull);
    });

    testWidgets('Restore asks first, then adds the documents', (tester) async {
      usePhoneSize(tester);
      // A backup made on "another phone".
      final other = Directory.systemTemp.createTempSync('pagewick_other');
      final otherDb = AppDatabase(NativeDatabase.memory());
      addTearDown(otherDb.close);
      final zip = await tester.runAsync(() async {
        await recordAt(otherDb, 'b' * 64, '/b.pdf');
        final made = await LibraryBackup(
          db: otherDb,
          thumbnails: ThumbnailCache(other),
          workDir: Directory(p.join(other.path, 'work')),
        ).create();
        return made.copy(p.join(other.path, 'picked.zip'));
      });
      final source = FakeDocumentSource()..pickedFile = zip!.path;
      final db = AppDatabase(NativeDatabase.memory());
      await pumpApp(tester, source: source, db: db);
      await openSettings(tester);

      await tapSetting(tester, 'Restore from backup');
      await pumpUntilFound(tester, find.text('Restore this backup?'));
      expect(find.textContaining('with 1 document'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Restore'));
      await pumpUntilFound(tester, find.text('Restored 1 document'));

      expect(
        await tester.runAsync(() => LibraryRepository(db).findByHash('b' * 64)),
        isNotNull,
      );
      expect(source.pickedMimeTypes, contains('application/zip'));
      // The picker's copy is deleted just after the message appears.
      await pumpUntil(tester, () => !zip.existsSync());
      expect(zip.existsSync(), isFalse);
    });

    testWidgets('Restore says so when the file is not a backup', (
      tester,
    ) async {
      usePhoneSize(tester);
      final file = File(
        p.join(
          Directory.systemTemp.createTempSync('pagewick_pick').path,
          'x.zip',
        ),
      )..writeAsStringSync('not a zip');
      await pumpApp(
        tester,
        source: FakeDocumentSource()..pickedFile = file.path,
      );
      await openSettings(tester);

      await tapSetting(tester, 'Restore from backup');
      await pumpUntilFound(
        tester,
        find.text("That file isn't a PageWick backup."),
      );

      expect(find.text("That file isn't a PageWick backup."), findsOneWidget);
    });
  });
}
