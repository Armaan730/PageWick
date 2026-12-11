import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:pagewick/features/combine/combine_screen.dart';
import 'package:pagewick/features/new_pdf/crop_screen.dart';
import 'package:pagewick/features/new_pdf/page_setup.dart';
import 'package:pagewick/features/new_pdf/photos_to_pdf_screen.dart';
import 'package:pagewick/core/pdf/pdf_service.dart';
import 'package:pagewick/core/platform/document_source.dart';
import 'package:pagewick/core/storage/database.dart';
import 'package:pagewick/core/storage/tables.dart';
import 'package:pagewick/features/opening/open_document.dart';
import 'package:pagewick/features/opening/password_dialog.dart';
import 'package:pagewick/features/organise/organise_pages_screen.dart';
import 'package:pagewick/features/reader/document_info_sheet.dart';
import 'package:pagewick/features/reader/go_to_page_dialog.dart';
import 'package:pagewick/features/reader/page_colour_sheet.dart';
import 'package:pagewick/features/split/extract_pages_screen.dart';
import 'package:pagewick/features/updates/update_ui.dart';
import 'package:path/path.dart' as p;

import '../helpers.dart';

/// A screen size, as Android reports it (logical pixels).
class Screen {
  const Screen(this.name, this.width, this.height);
  final String name;
  final double width;
  final double height;
}

const phone = Screen('phone', 411, 914);
const phoneLandscape = Screen('phone landscape', 914, 411);
const tablet = Screen('tablet', 800, 1280);
const tabletLandscape = Screen('tablet landscape', 1280, 800);

Document _doc(String name, {int lastPage = 3, bool favourite = false}) =>
    Document(
      hash: name,
      path: '/storage/emulated/0/Download/$name',
      sourceKind: SourceKind.path,
      displayName: name,
      sizeBytes: 1,
      mtime: DateTime(2026),
      pageCount: 120,
      isEncrypted: false,
      lastOpenedAt: DateTime(2026, 12, 1),
      lastPage: lastPage,
      isFavorite: favourite,
    );

final _recent = [
  // A favourite, so the section headings and stars are checked too.
  _doc('Cookbook.pdf', lastPage: 12, favourite: true),
  _doc('A field guide to the birds of the eastern seaboard.pdf', lastPage: 67),
  _doc('Invoice 2026-11.pdf', lastPage: 1),
];

PdfFileInfo _file(String name) => PdfFileInfo(
  path: '/storage/emulated/0/Download/$name',
  name: name,
  sizeBytes: 2048,
  modified: DateTime(2026, 11, 20),
);

/// The document the reader's tools work on.
final _opened = OpenedDocument(
  hash: 'Cookbook.pdf',
  path: '/storage/emulated/0/Download/Cookbook.pdf',
  displayName: 'Cookbook.pdf',
  pdf: OpenedPdf(
    FakePdfDocument(pageCount: 12),
    pageCount: 12,
    isEncrypted: false,
    hasTextLayer: true,
  ),
);

/// App storage with one earlier version of a PDF kept, as after a save.
Directory _storageWithAVersion() {
  final storage = Directory.systemTemp.createTempSync('pagewick_a11y');
  final folder = Directory(
    p.join(storage.path, 'backups', '20261207-113000-000000'),
  )..createSync(recursive: true);
  File(p.join(folder.path, 'Cookbook.pdf')).writeAsStringSync('%PDF v1');
  File(p.join(folder.path, 'backup.json')).writeAsStringSync(
    jsonEncode({
      'originalPath': '/storage/emulated/0/Download/Cookbook.pdf',
      'name': 'Cookbook.pdf',
      'savedAt': '2026-12-07T11:30:00.000',
      'hash': 'Cookbook.pdf',
      'library': {'document': null, 'bookmarks': [], 'annotations': []},
    }),
  );
  return storage;
}

void _push(WidgetTester tester, Widget screen) =>
    Navigator.of(_context(tester))
        .push(MaterialPageRoute<void>(builder: (_) => screen));

Future<void> _openEarlierVersions(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Settings'));
  await tester.pumpAndSettle();
  final versions = find.text('Earlier versions of PDFs');
  await tester.scrollUntilVisible(versions, 200);
  await tester.ensureVisible(versions);
  await tester.pumpAndSettle();
  await tester.tap(versions);
  await pumpUntilFound(tester, find.text('Cookbook.pdf'));
  await tester.pumpAndSettle();
}

/// How to reach each screen from a fresh start.
final Map<String, Future<void> Function(WidgetTester)> screens = {
  'Home': (tester) async {},
  'Recent, See all': (tester) async {
    await tester.tap(find.bySemanticsLabel('See all recent PDFs'));
    await tester.pumpAndSettle();
  },
  'All PDFs': (tester) async {
    await tester.tap(find.text('All PDFs'));
    await tester.pumpAndSettle();
  },
  'Folders': (tester) async {
    await tester.tap(find.text('Folders'));
    await tester.pumpAndSettle();
  },
  'a folder': (tester) async {
    await tester.tap(find.text('Folders'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Download'));
    await tester.pumpAndSettle();
  },
  'Settings': (tester) async {
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
  },
  'About': (tester) async {
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    final about = find.text('About');
    await tester.scrollUntilVisible(about, 200);
    await tester.tap(about);
    await tester.pumpAndSettle();
  },
  'New PDF': (tester) async {
    // Straight in: the photo picker is Android's own screen. Enough photos
    // for the page grid to scroll.
    Navigator.of(_context(tester)).push(
      MaterialPageRoute<void>(
        builder: (_) => PhotosToPdfScreen(
          photos: [for (var i = 1; i <= 9; i++) '/cache/photos/$i.jpg'],
        ),
      ),
    );
    await tester.pumpAndSettle();
  },
  'New PDF, a page selected': (tester) async {
    await screens['New PDF']!(tester);
    // At 200% text in landscape the pages start below the fold.
    final page = find.bySemanticsLabel(RegExp('^Page 2 of'));
    await tester.scrollUntilVisible(
      page,
      100,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(page);
    await tester.pumpAndSettle();
  },
  'Crop photo': (tester) async {
    // A real photo: the frame and its edges only show once it's read.
    final photo = File('${Directory.systemTemp.path}/pagewick_a11y_crop.png')
      ..writeAsBytesSync(img.encodePng(img.Image(width: 400, height: 300)));
    Navigator.of(_context(tester)).push(
      MaterialPageRoute<void>(
        builder: (_) => CropScreen(page: PhotoPage(photo.path)),
      ),
    );
    await tester.pumpAndSettle();
    await pumpUntilFound(tester, find.bySemanticsLabel('Top edge'));
    await tester.pumpAndSettle();
  },
  'Organise pages': (tester) async {
    _push(tester, OrganisePagesScreen(document: _opened));
    await pumpUntilFound(tester, find.bySemanticsLabel(RegExp('^Page 1')));
    await tester.pumpAndSettle();
  },
  'Organise pages, a page selected': (tester) async {
    await screens['Organise pages']!(tester);
    await tester.tap(find.bySemanticsLabel(RegExp('^Page 1')).first);
    await tester.pumpAndSettle();
  },
  'Extract pages': (tester) async {
    _push(tester, ExtractPagesScreen(document: _opened));
    await tester.pumpAndSettle();
    // At 200% text in landscape the field starts below the fold.
    await tester.scrollUntilVisible(
      find.byType(TextField),
      100,
      scrollable: find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.enterText(find.byType(TextField), '1-3, 99');
    await tester.pumpAndSettle();
  },
  'Split': (tester) async {
    _push(tester, ExtractPagesScreen(document: _opened));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Split'));
    await tester.pumpAndSettle();
  },
  'Combine PDFs': (tester) async {
    _push(tester, CombineScreen(first: _opened));
    await tester.pumpAndSettle();
  },
  'Earlier versions': _openEarlierVersions,
};

/// Dialogs and sheets, opened over the home screen. The reader's own ones
/// are opened directly (the reader needs PDFium).
final overlays = <String, Future<void> Function(WidgetTester)>{
  "an earlier version's actions": (tester) async {
    await _openEarlierVersions(tester);
    await tester.tap(find.text('Cookbook.pdf'));
    await tester.pumpAndSettle();
  },
  'the New PDF menu': (tester) async {
    await tester.tap(find.text('All PDFs'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('New PDF'));
    await tester.pumpAndSettle();
  },
  'the missing-file sheet': (tester) async {
    final missing = find.bySemanticsLabel(RegExp('^Invoice 2026-11.pdf'));
    await tester.ensureVisible(missing);
    await tester.pumpAndSettle();
    await tester.tap(missing);
    await tester.pumpAndSettle();
  },
  "a card's menu": (tester) async {
    await tester.longPress(
      find.bySemanticsLabel(RegExp('^Cookbook.pdf')).first,
    );
    await tester.pumpAndSettle();
  },
  'the PDF picker': (tester) async {
    await _openTool(tester, 'Print');
  },
  'the scanned PDF picker, empty': (tester) async {
    await _openTool(tester, 'Recognise text');
  },
  'the sort menu': (tester) async {
    await tester.tap(find.text('All PDFs'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Sort'));
    await tester.pumpAndSettle();
  },
  'Go to page': (tester) async {
    showGoToPageDialog(_context(tester), pageCount: 120);
    await tester.pumpAndSettle();
  },
  'the password dialog': (tester) async {
    showPasswordDialog(
      _context(tester),
      fileName: 'Statement 2026-11.pdf',
      wrongPassword: true,
    );
    await tester.pumpAndSettle();
  },
  'the page colour sheet': (tester) async {
    showPageColourSheet(_context(tester));
    await tester.pumpAndSettle();
  },
  'the update question': (tester) async {
    showUpdateQuestion(_context(tester));
    await tester.pumpAndSettle();
  },
  'the update sheet': (tester) async {
    await _checkForUpdates(tester);
  },
  'the update bar': (tester) async {
    await _checkForUpdates(tester);
    Navigator.of(_context(tester)).pop(); // the sheet
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
  },
  'the document info sheet': (tester) async {
    showDocumentInfoSheet(
      _context(tester),
      DocumentInfo(
        name: 'Statement 2026-11.pdf',
        pageCount: 5,
        path: '/data/imported/Statement 2026-11.pdf',
        sourceKind: SourceKind.imported,
        isEncrypted: true,
        hasTextLayer: true,
        sizeBytes: 8350,
        modified: DateTime(2026, 12, 1, 9, 30),
      ),
    );
    await tester.pumpAndSettle();
  },
};

/// Taps a tool on Home, below the fold at 200% text.
Future<void> _openTool(WidgetTester tester, String name) async {
  final tool = find.text(name);
  await tester.scrollUntilVisible(
    tool,
    200,
    scrollable: find
        .byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
        )
        .first,
  );
  await tester.pumpAndSettle();
  await tester.tap(tool);
  await tester.pumpAndSettle();
}

/// Settings → Check for updates, which finds 1.2.0 and opens its sheet.
Future<void> _checkForUpdates(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Settings'));
  await tester.pumpAndSettle();
  final check = find.text('Check for updates');
  await tester.scrollUntilVisible(check, 200);
  await tester.ensureVisible(check);
  await tester.pumpAndSettle();
  await tester.tap(check);
  await tester.pumpAndSettle();
}

BuildContext _context(WidgetTester tester) =>
    tester.element(find.byType(Scaffold).first);

Future<void> _start(
  WidgetTester tester, {
  required Screen screen,
  required double textScale,
  String style = 'blotter',
  String theme = 'light',
  bool onboarding = false,
}) async {
  tester.view.devicePixelRatio = 2.625;
  tester.view.physicalSize = Size(screen.width, screen.height) * 2.625;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await pumpApp(
    tester,
    source: FakeDocumentSource(access: !onboarding)
      ..pdfsOnDevice = [
        _file('Quarterly report, final version (signed).pdf'),
        _file('menu.pdf'),
      ],
    startOnFolders: false,
    recent: _recent,
    missingPaths: {_recent.last.path},
    // The updater on, as in the release app, but not checking by itself.
    updater: enabledUpdater(),
    updateSource: FakeUpdateSource(release: testRelease()),
    // A phone with Google Play services: New PDF is a menu, and the New PDF
    // screen has Scan more pages.
    scanner: FakeScanner(available: true),
    storage: _storageWithAVersion(),
    // As many pages as the document the reader's tools are given.
    pdf: FakePdfService(pageCount: 12),
    prefsValues: {
      'updateChecks': false,
      'onboardingDone': !onboarding,
      'appStyle': style,
      'themeMode': theme,
    },
  );
}

/// Scrolls the screen's main list to the end, a viewport at a time, and
/// runs [check] at each stop, so lazily built rows are checked too.
Future<void> _throughList(
  WidgetTester tester,
  Future<void> Function() check,
) async {
  await check();
  // The screen's own list, not a row that slides sideways.
  final lists = find.byWidgetPredicate(
    (w) =>
        w is Scrollable &&
        axisDirectionToAxis(w.axisDirection) == Axis.vertical,
  );
  if (lists.evaluate().isEmpty) return;
  final list = lists.last;
  for (var i = 0; i < 10; i++) {
    final position = tester.state<ScrollableState>(list).position;
    if (position.pixels >= position.maxScrollExtent) break;
    await tester.drag(list, Offset(0, -position.viewportDimension * 0.8));
    await tester.pumpAndSettle();
    await check();
  }
}

void main() {
  final all = {
    for (final e in screens.entries) e.key: (open: e.value, scrolls: true),
    for (final e in overlays.entries) e.key: (open: e.value, scrolls: false),
  };
  for (final MapEntry(key: name, value: (:open, :scrolls)) in all.entries) {
    Future<void> check(WidgetTester tester, Future<void> Function() body) =>
        scrolls ? _throughList(tester, body) : body();

    group(name, () {
      for (final style in ['blotter', 'material']) {
        for (final theme in ['light', 'dark']) {
          testWidgets('$style $theme: labels, 48 dp targets, contrast', (
            tester,
          ) async {
            final semantics = tester.ensureSemantics();
            await _start(
              tester,
              screen: phone,
              textScale: 1,
              style: style,
              theme: theme,
            );
            await open(tester);
            await check(tester, () async {
              await expectLater(
                tester,
                meetsGuideline(androidTapTargetGuideline),
              );
              await expectLater(
                tester,
                meetsGuideline(labeledTapTargetGuideline),
              );
              await expectLater(tester, meetsGuideline(textContrastGuideline));
            });
            semantics.dispose();
          });
        }
      }

      for (final screen in [phone, phoneLandscape, tablet, tabletLandscape]) {
        testWidgets('fits at 200% text on a ${screen.name}', (tester) async {
          await _start(tester, screen: screen, textScale: 2);
          await open(tester);
          await check(tester, () async {
            expect(tester.takeException(), isNull);
          });
        });
      }
    });
  }

  for (final screen in [phone, phoneLandscape, tabletLandscape]) {
    testWidgets('onboarding fits at 200% text on a ${screen.name}', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await _start(tester, screen: screen, textScale: 2, onboarding: true);
      expect(find.text('Allow access'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      semantics.dispose();
    });
  }
}
