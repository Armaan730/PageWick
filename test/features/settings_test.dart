import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:xpdf/app/licenses.dart';
import 'package:xpdf/core/storage/database.dart';
import 'package:xpdf/core/storage/tables.dart';
import 'package:xpdf/core/util/logger.dart';
import 'package:xpdf/features/library/library_repository.dart';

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

  testWidgets('reading defaults are saved', (tester) async {
    usePhoneSize(tester);
    final prefs = await pumpApp(tester);
    await openSettings(tester);

    await tester.tap(find.text('Page by page'));
    await tester.tap(find.text('Whole page'));
    await tester.pumpAndSettle();

    expect(prefs.getString('defaultScrollMode'), 'paged');
    expect(prefs.getBool('defaultFitWidth'), isFalse);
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

    await tester.tap(find.text('Clear the Recent list'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(await openedAt(), isNotNull);

    await tester.tap(find.text('Clear the Recent list'));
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
      final storage = Directory.systemTemp.createTempSync('xpdf_imported');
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
      await tester.tap(find.text('Imported copies'));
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
    });

    testWidgets('says so when there are none', (tester) async {
      usePhoneSize(tester);
      await pumpApp(tester);
      await openSettings(tester);
      await tester.tap(find.text('Imported copies'));
      await pumpUntilFound(tester, find.textContaining('No imported copies'));

      expect(find.textContaining('No imported copies'), findsOneWidget);
    });
  });

  group('about', () {
    setUp(
      () => PackageInfo.setMockInitialValues(
        appName: 'Pagewick',
        packageName: 'app.xpdf.xpdf',
        version: '1.2.3',
        buildNumber: '4',
        buildSignature: '',
      ),
    );

    Future<void> openAbout(WidgetTester tester) async {
      usePhoneSize(tester);
      await pumpApp(tester);
      await openSettings(tester);
      await tester.scrollUntilVisible(find.text('About'), 200);
      await tester.tap(find.text('About'));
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
  });
}
