// Draws the README's screenshots: the real app, with sample books, run by
// `flutter test` on this PC. No phone or emulator is needed.
//
//     python tool/make_readme_books.py assets/fonts <books>
//     flutter test tool/readme_screens.dart \
//         --dart-define=BOOKS=<books> --dart-define=OUT=<screens>
//     python tool/make_showcase.py <screens> assets/fonts docs/images
//
// The pictures are 1080 x 2400 with an empty status bar, which
// make_showcase.py fills in.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show SizedBox, WidgetsApp;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagewick/app/app.dart';
import 'package:pagewick/core/pdf/pdf_service.dart';
import 'package:pagewick/core/platform/document_source.dart';
import 'package:pagewick/core/platform/ocr_service.dart';
import 'package:pagewick/core/platform/scanner_service.dart';
import 'package:pagewick/core/storage/app_storage.dart';
import 'package:pagewick/core/storage/database.dart';
import 'package:pagewick/core/storage/settings_store.dart';
import 'package:pagewick/core/storage/tables.dart';
import 'package:pagewick/core/util/file_hash.dart';
import 'package:pagewick/core/util/logger.dart';
import 'package:pagewick/features/library/thumbnail_cache.dart';
import 'package:path/path.dart' as p;
import 'package:pdfrx/pdfrx.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test/helpers.dart';

const _books = String.fromEnvironment('BOOKS');
const _out = String.fromEnvironment('OUT');

/// Each book: its folder, pages, the page reached, hours since it was read,
/// and whether it has a star.
const _library = [
  ('Pride and Prejudice', 'Books', 37, 14, 0, true),
  ('Alice in Wonderland', 'Books', 29, 9, 3, true),
  ('Meditations', 'Documents/Philosophy', 25, 18, 26, true),
  ('Frankenstein', 'Books', 37, 24, 74, true),
  ('The Time Machine', 'Books', 25, 12, 98, false),
  ('Moby Dick', 'Download', 25, 5, 146, false),
  ('The Art of War', 'Documents/Philosophy', 37, 37, 170, false),
];

late Directory _storage;
late List<PdfFileInfo> _files;

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    WidgetsApp.debugAllowBannerOverride = false;
    await pdfrxInitialize();
    // Tests draw every letter as a box unless the fonts are loaded.
    final fonts = await rootBundle.loadString('FontManifest.json');
    for (final family in jsonDecode(fonts) as List) {
      final loader = FontLoader(family['family'] as String);
      for (final font in family['fonts'] as List) {
        loader.addFont(rootBundle.load(font['asset'] as String));
      }
      await loader.load();
    }
    Directory(_out).createSync(recursive: true);
    _storage = Directory.systemTemp.createTempSync('pagewick_readme');
    _files = [
      for (final (name, folder, _, _, hours, _) in _library)
        await () async {
          final path = p.join(_storage.path, folder, '$name.pdf');
          Directory(p.dirname(path)).createSync(recursive: true);
          File(p.join(_books, '$name.pdf')).copySync(path);
          final modified = DateTime(2026, 12, 20, 12 - hours ~/ 24);
          File(path).setLastModifiedSync(modified);
          return PdfFileInfo(
            path: path,
            name: '$name.pdf',
            sizeBytes: File(path).lengthSync(),
            modified: modified,
          );
        }(),
    ];
  });
  tearDownAll(() => _storage.deleteSync(recursive: true));

  testWidgets('light', (tester) async {
    await _open(tester, still: true);
    await _shoot(tester, 'home');
    await tester.tap(find.byTooltip('All PDFs'));
    await _wait(tester);
    await _shoot(tester, 'grid');
    await _finish(tester);
  });

  testWidgets('reader', (tester) async {
    await _open(tester, page: 2);
    await tester.tap(find.text('Continue reading'));
    await _wait(tester);
    await _shoot(tester, 'reader');
    await tester.tap(find.text('Contents'));
    await _wait(tester);
    await _shoot(tester, 'contents');
    await tester.tap(find.text('Annotations'));
    await _wait(tester);
    await _shoot(tester, 'annotations');
    await _finish(tester);
  });

  testWidgets('organise', (tester) async {
    await _open(tester, page: 2);
    await tester.tap(find.text('Continue reading'));
    await _wait(tester);
    await _choose(tester, 'Organise pages');
    await tester.tap(find.text('2'));
    await tester.tap(find.text('3'));
    await _wait(tester);
    await tester.tap(find.text('Rotate'));
    await _wait(tester);
    await _shoot(tester, 'organise');
    await _finish(tester);
  });

  testWidgets('dark', (tester) async {
    await _open(
      tester,
      page: 2,
      settings: {'themeMode': 'dark', 'pageColour': 'night'},
    );
    await tester.tap(find.text('Continue reading'));
    await _wait(tester);
    await _shoot(tester, 'night');
    await tester.tap(find.text('Colour'));
    await _wait(tester);
    await _shoot(tester, 'pagecolour');
    await _finish(tester);
  });

  testWidgets('form', (tester) async {
    await _open(tester, sample: 'Rental application');
    await tester.tap(find.text('Continue reading'));
    await _wait(tester);
    await _choose(tester, 'Fill in form');
    await _shoot(tester, 'form');
    await _finish(tester);
  });

  testWidgets('compress', (tester) async {
    await _open(tester, sample: 'Holiday photos');
    await tester.tap(find.text('Continue reading'));
    await _wait(tester);
    await _choose(tester, 'Compress PDF');
    await _wait(tester, 80);
    await _shoot(tester, 'compress');
    await _finish(tester);
  });

  testWidgets('style', (tester) async {
    await _open(tester, settings: {'themeMode': 'dark', 'pageColour': 'night'});
    await tester.tap(find.byTooltip('Settings'));
    await _wait(tester);
    await tester.tap(find.text('Style'));
    await _wait(tester);
    await _shoot(tester, 'style-dark');
    await _finish(tester);
  });

  testWidgets('material', (tester) async {
    await _open(
      tester,
      still: true,
      settings: {'appStyle': 'material', 'materialColour': 'slate'},
    );
    await _shoot(tester, 'home-material');
    await _finish(tester);
  });
}

/// Runs [command] in the reader's ⋮ menu.
Future<void> _choose(WidgetTester tester, String command) async {
  await tester.tap(find.byTooltip('More options'));
  await _wait(tester);
  await tester.ensureVisible(find.text(command));
  await _wait(tester);
  await tester.tap(find.text(command));
  await _wait(tester);
}

/// Starts the app with the sample library, Pride and Prejudice at [page].
/// [still] keeps the light from running along the wick on Home. [sample] is
/// another PDF of make_readme_books.py, to be the last one read instead.
Future<void> _open(
  WidgetTester tester, {
  int page = 14,
  bool still = false,
  String? sample,
  Map<String, Object> settings = const {},
}) async {
  debugDisableShadows = false; // tests draw them as plain outlines
  tester.view
    ..physicalSize = const Size(1080, 2400)
    ..devicePixelRatio = 2.625
    ..padding = const FakeViewPadding(top: 63)
    ..viewPadding = const FakeViewPadding(top: 63);
  addTearDown(tester.view.reset);
  // The reader keeps the screen on; there's none here.
  tester.binding.defaultBinaryMessenger.setMockMessageHandler(
    'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle',
    (_) async => const StandardMessageCodec().encodeMessage([null]),
  );
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      FakeAccessibilityFeatures(disableAnimations: still);
  addTearDown(tester.platformDispatcher.clearAllTestValues);

  // ignore: invalid_use_of_visible_for_testing_member
  SharedPreferences.setMockInitialValues({
    'onboardingDone': true,
    'updatesEnabled': false,
    'allPdfsGrid': true,
    'themeMode': 'light',
    ...settings,
  });
  final prefs = await SharedPreferences.getInstance();
  final db = AppDatabase(NativeDatabase.memory());
  addTearDown(db.close);
  await tester.runAsync(() => _fill(db, page, sample));
  final source = FakeDocumentSource()
    ..pdfsOnDevice = _files
    ..roots = [StorageRoot(_storage.path, StorageKind.internal)];
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        settingsStoreProvider.overrideWithValue(SettingsStore(prefs)),
        loggerProvider.overrideWithValue(
          AppLogger(Directory(p.join(_storage.path, 'logs'))),
        ),
        databaseProvider.overrideWithValue(db),
        appStorageDirProvider.overrideWithValue(
          Directory(p.join(_storage.path, 'app')),
        ),
        documentSourceProvider.overrideWithValue(source),
        scannerServiceProvider.overrideWithValue(FakeScanner(available: true)),
        ocrServiceProvider.overrideWithValue(FakeOcr()),
      ],
      child: const PageWickApp(),
    ),
  );
  await _wait(tester, 80);
}

/// The seven books, and marks on the first chapter of the first.
Future<void> _fill(AppDatabase db, int page, String? sample) async {
  final now = DateTime.now();
  final pdf = PdfrxPdfService();
  final covers = ThumbnailCache(Directory(p.join(_storage.path, 'app')));
  if (sample != null) {
    final file = File(p.join(_books, '$sample.pdf'))
        .copySync(p.join(_storage.path, '$sample.pdf'));
    await db
        .into(db.documents)
        .insert(
          DocumentsCompanion.insert(
            hash: await sha256OfFile(file.path),
            path: file.path,
            sourceKind: SourceKind.path,
            displayName: '$sample.pdf',
            sizeBytes: file.lengthSync(),
            mtime: file.lastModifiedSync(),
            lastOpenedAt: Value(now.add(const Duration(minutes: 1))),
          ),
        );
  }
  for (final (i, (_, _, pages, reached, hours, star)) in _library.indexed) {
    final file = _files[i];
    final hash = await sha256OfFile(file.path);
    final opened = await pdf.open(file.path, () => null);
    final cover = await covers.save(
      hash,
      (await pdf.renderThumbnailPng(opened.document))!,
    );
    await opened.document.dispose();
    await db
        .into(db.documents)
        .insert(
          DocumentsCompanion.insert(
            hash: hash,
            path: file.path,
            sourceKind: SourceKind.path,
            displayName: file.name,
            sizeBytes: file.sizeBytes,
            mtime: file.modified,
            pageCount: Value(pages),
            hasTextLayer: const Value(true),
            lastOpenedAt: Value(now.subtract(Duration(hours: hours))),
            lastPage: Value(i == 0 ? page : reached),
            thumbPath: Value(cover.path),
            isFavorite: Value(star),
          ),
        );
    if (i > 0) continue;
    await db
        .into(db.bookmarks)
        .insert(BookmarksCompanion.insert(hash: hash, page: 2, createdAt: now));
    Future<void> mark(
      AnnotationKind kind,
      int colour,
      Object shape, {
      String? quote,
      String? note,
    }) => db
        .into(db.annotations)
        .insert(
          AnnotationsCompanion.insert(
            hash: hash,
            page: 2,
            kind: kind,
            color: colour,
            geometry: jsonEncode(shape),
            quote: Value(quote),
            note: Value(note),
            createdAt: now,
            updatedAt: now,
          ),
        );
    await mark(
      AnnotationKind.highlight,
      0xFFFFDD55,
      [
        [57.1, 497.9, 339.3, 487.5],
        [56.8, 482.6, 339.6, 472.0],
        [56.5, 467.1, 80.9, 458.7],
      ],
      quote:
          'It is a truth universally acknowledged, that a single man in '
          'possession of a good fortune, must be in want of a wife.',
    );
    await mark(
      AnnotationKind.underline,
      0xFFD93A2B,
      [
        [164.4, 358.6, 310.4, 350.3],
      ],
      quote: 'Netherfield Park is let at last?',
      note: 'Everything starts here',
    );
    await mark(AnnotationKind.note, 0xFFFFDD55, [
      370.0,
      188.1,
    ], note: 'Look up what Michaelmas is');
    await mark(AnnotationKind.ink, 0xFF1E6FD9, {
      'w': 1.8,
      // Round "Michaelmas".
      'p': [
        for (var i = 0; i <= 40; i++) ...[
          87.2 + 37.2 * _circle(i).dx,
          106.4 + 9.1 * _circle(i).dy,
        ],
      ],
    });
  }
}

Offset _circle(int i) => Offset.fromDirection(i * 3.14159265 / 20);

/// Lets the PDF engine and the database, which work in real time, get on
/// with it while the app's own clock runs too.
Future<void> _wait(WidgetTester tester, [int turns = 50]) async {
  for (var i = 0; i < turns; i++) {
    await tester.runAsync(() => Future<void>.delayed(_turn));
    await tester.pump(const Duration(milliseconds: 60));
  }
}

const _turn = Duration(milliseconds: 25);

Future<void> _shoot(WidgetTester tester, String name) async {
  final view = tester.binding.renderViews.first;
  // ignore: invalid_use_of_protected_member
  final layer = view.debugLayer! as OffsetLayer;
  await tester.runAsync(() async {
    final image = await layer.toImage(view.paintBounds);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    await File(p.join(_out, '$name.png'))
        .writeAsBytes(png!.buffer.asUint8List());
  });
}

Future<void> _finish(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await _wait(tester, 10);
  debugDisableShadows = true;
}
