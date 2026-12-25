import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:pagewick/app/parts/floating_dock.dart';
import 'package:pagewick/app/parts/joined_buttons.dart';
import 'package:pagewick/app/parts/shape_badge.dart';
import 'package:pagewick/core/pdf/pdf_service.dart';
import 'package:pagewick/core/saving/document_saver.dart';
import 'package:pagewick/features/combine/combine_screen.dart';
import 'package:pagewick/features/library/library_repository.dart';
import 'package:pagewick/features/new_pdf/crop_screen.dart';
import 'package:pagewick/features/new_pdf/page_setup.dart';
import 'package:pagewick/features/new_pdf/photos_to_pdf_screen.dart';
import 'package:pagewick/features/opening/open_document.dart';
import 'package:pagewick/features/organise/organise_pages_screen.dart';
import 'package:pagewick/features/split/extract_pages_screen.dart';
import 'package:pagewick/features/tools/floating_tool.dart';
import 'package:pagewick/features/tools/page_tile.dart';
import 'package:pagewick/features/tools/tool_bar.dart';
import 'package:path/path.dart' as p;

import '../helpers.dart';

/// The page tools and Settings where bars float: the Expressive style's
/// layout.

const _phone = Size(411, 914);
const _sideways = Size(914, 411);

late Directory _dir;
late File _file;
late FakePdfService _pdf;

OpenedDocument _book({int pages = 12}) => OpenedDocument(
  hash: 'old',
  path: _file.path,
  displayName: 'Book.pdf',
  pdf: OpenedPdf(
    FakePdfDocument(pageCount: pages),
    pageCount: pages,
    isEncrypted: false,
    hasTextLayer: true,
  ),
);

Future<void> _pump(
  WidgetTester tester, {
  Size screen = _phone,
  double textScale = 1,
  String style = 'expressive',
  FakeScanner? scanner,
  FakeDocumentSource? source,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = screen;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final files = source ?? FakeDocumentSource();
  await pumpApp(
    tester,
    pdf: _pdf,
    source: files,
    scanner: scanner,
    startOnFolders: false,
    overrides: [
      documentSaverProvider.overrideWith(
        (ref) => DocumentSaver(
          pdf: _pdf,
          library: ref.watch(libraryRepositoryProvider),
          source: files,
          hashFile: (path) async => File(path).readAsStringSync(),
          backupsDir: Directory(p.join(_dir.path, 'backups')),
          workDir: Directory(p.join(_dir.path, 'work')),
        ),
      ),
    ],
    prefsValues: {'onboardingDone': true, 'appStyle': style},
  );
}

Future<void> _open(WidgetTester tester, Widget screen) async {
  Navigator.of(tester.element(find.byType(Scaffold).first))
      .push(MaterialPageRoute<void>(builder: (_) => screen));
  await tester.pumpAndSettle();
}

Future<void> _settings(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Settings'));
  await tester.pumpAndSettle();
}

/// Scrolls Settings to [row] and taps it.
Future<void> _tapRow(WidgetTester tester, String row) async {
  final found = find.text(row);
  await tester.scrollUntilVisible(
    found,
    150,
    scrollable: find.byType(Scrollable).last,
  );
  await tester.ensureVisible(found);
  await tester.pumpAndSettle();
  await tester.tap(found);
  await tester.pumpAndSettle();
}

Finder _page(int number) => find.byWidgetPredicate(
  (widget) => widget is PageTile<int> && widget.number == number,
);

Finder _tool(String name) =>
    find.descendant(of: find.byType(FloatingDock), matching: find.text(name));

MainButton _button(WidgetTester tester) =>
    tester.widget<MainButton>(find.byType(MainButton));

void main() {
  setUp(() {
    _dir = Directory.systemTemp.createTempSync('pagewick_floating_tools');
    _file = File(p.join(_dir.path, 'Book.pdf'))..writeAsStringSync('%PDF v1');
    _pdf = FakePdfService(pageCount: 12);
  });
  tearDown(() => _dir.deleteSync(recursive: true));

  group('Organise pages', () {
    Finder tile(int number) =>
        find.bySemanticsLabel(RegExp('^Page $number\\b'));

    testWidgets('the dock waits for a page; Save asks which way', (
      tester,
    ) async {
      await _pump(tester);
      await _open(tester, OrganisePagesScreen(document: _book()));
      expect(find.byType(ToolHeader), findsOneWidget);
      expect(find.text('Book.pdf, 12 pages'), findsOneWidget);
      for (final name in ['Rotate', 'Move', 'Duplicate', 'Delete']) {
        expect(_tool(name), findsOneWidget);
      }
      expect([
        for (final tool in tester.widgetList<DockTool>(find.byType(DockTool)))
          tool.offReason,
      ], everyElement('Select a page first.'));
      expect(_button(tester).onPressed, isNull, reason: 'nothing changed');

      await tester.tap(tile(2).first);
      await tester.pumpAndSettle();
      expect(find.text('1 selected'), findsOneWidget);
      await tester.tap(_tool('Rotate'));
      await tester.pumpAndSettle();
      expect(_button(tester).onPressed, isNotNull);

      await tester.tap(find.byType(MainButton));
      await tester.pumpAndSettle();
      expect(find.text('Save as copy'), findsOneWidget);
      expect(find.text('In Documents/PageWick'), findsOneWidget);
      await tester.tap(find.text('Save').last);
      await pumpUntil(
        tester,
        () => find.byType(OrganisePagesScreen).evaluate().isEmpty,
      );
      expect(_pdf.arranged, hasLength(1));
    });

    testWidgets('✕ lets go of the pages first, then closes', (tester) async {
      await _pump(tester);
      await _open(tester, OrganisePagesScreen(document: _book()));
      await tester.tap(tile(1).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Stop selecting'));
      await tester.pumpAndSettle();
      expect(find.text('1 selected'), findsNothing);
      await tester.tap(find.byType(CloseButton));
      await tester.pumpAndSettle();
      expect(find.byType(OrganisePagesScreen), findsNothing);
    });

    testWidgets('the last pages scroll clear of the dock', (tester) async {
      await _pump(tester);
      await _open(tester, OrganisePagesScreen(document: _book()));
      await tester.fling(
        find.byType(CustomScrollView).last,
        const Offset(0, -3000),
        5000,
      );
      await tester.pumpAndSettle();
      expect(
        tester.getRect(tile(12).first).bottom,
        lessThanOrEqualTo(tester.getRect(find.byType(FloatingDock)).top),
      );
    });
  });

  group('Extract or split', () {
    testWidgets('three ways side by side, and the button says what it does', (
      tester,
    ) async {
      await _pump(tester);
      await _open(tester, ExtractPagesScreen(document: _book()));
      expect(find.text('Extract'), findsOneWidget);
      expect(_button(tester).onPressed, isNull);

      await tester.enterText(find.byType(TextField), '1-3');
      await tester.pumpAndSettle();
      expect(find.text('Extract 3 pages'), findsOneWidget);
      expect(find.textContaining('3 pages, in Documents'), findsOneWidget);
      expect(tester.widget<PageTile<int>>(_page(2)).selected, isTrue);

      await tester.tap(find.text('Every few pages'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '5');
      await tester.pumpAndSettle();
      expect(find.text('pages in each'), findsOneWidget);
      expect(find.text('Split into 3'), findsOneWidget);
      expect(find.text('Pages 1-5'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.remove));
      await tester.pumpAndSettle();
      expect(find.text('Pages 1-4'), findsOneWidget);

      await tester.tap(find.text('By ranges'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);
    });

    testWidgets('saves what the button says', (tester) async {
      await _pump(tester);
      await _open(tester, ExtractPagesScreen(document: _book()));
      await tester.enterText(find.byType(TextField), '2, 4');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Extract 2 pages'));
      await pumpUntil(
        tester,
        () => find.byType(ExtractPagesScreen).evaluate().isEmpty,
      );
      expect(_pdf.arranged, hasLength(1));
    });

    testWidgets('the button stays above the keyboard', (tester) async {
      await _pump(tester);
      await _open(tester, ExtractPagesScreen(document: _book()));
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pumpAndSettle();
      expect(
        tester.getRect(find.byType(MainButton)).bottom,
        lessThanOrEqualTo(_phone.height - 300),
      );
    });
  });

  group('New PDF', () {
    const photos = ['/cache/photos/1.jpg', '/cache/photos/2.jpg'];

    testWidgets('the dock adds pages, and changes them once one is selected', (
      tester,
    ) async {
      await _pump(tester, scanner: FakeScanner(available: true));
      await _open(tester, const PhotosToPdfScreen(photos: photos));
      expect(_tool('Add photos'), findsOneWidget);
      expect(_tool('Scan more'), findsOneWidget);
      expect(find.byType(ToolNameCard), findsOneWidget);
      expect(find.text('Letter pages, standard quality'), findsOneWidget);
      expect(_button(tester).label, 'Create');

      await tester.tap(find.bySemanticsLabel(RegExp('^Page 1 of')));
      await tester.pumpAndSettle();
      expect(find.text('1 selected'), findsOneWidget);
      expect(_tool('Add photos'), findsNothing);
      for (final name in ['Crop', 'Rotate', 'Move', 'Remove']) {
        expect(_tool(name), findsOneWidget);
      }
      await tester.tap(_tool('Remove'));
      await tester.pumpAndSettle();
      expect(find.text('1 photo'), findsOneWidget);
    });

    testWidgets('no Scan more without the scanner', (tester) async {
      await _pump(tester);
      await _open(tester, const PhotosToPdfScreen(photos: photos));
      expect(_tool('Add photos'), findsOneWidget);
      expect(_tool('Scan more'), findsNothing);
    });

    testWidgets('the pill at the top opens page size and quality', (
      tester,
    ) async {
      await _pump(tester);
      await _open(tester, const PhotosToPdfScreen(photos: photos));
      await tester.tap(find.text('Letter pages, standard quality'));
      await tester.pumpAndSettle();
      expect(find.text('Page size'), findsOneWidget);
    });
  });

  group('Combine PDFs', () {
    testWidgets('Add PDFs is what to do until there are two', (tester) async {
      await _pump(tester);
      await _open(tester, CombineScreen(first: _book()));
      expect(tester.widget<DockTool>(find.byType(DockTool)).first, isTrue);
      expect(_button(tester).onPressed, isNull);
      expect(find.byType(ToolNameCard), findsNothing);
    });

    testWidgets('with two: a name to change, and Combine', (tester) async {
      final other = File(p.join(_dir.path, 'Other.pdf'))
        ..writeAsStringSync('%PDF other');
      final source = FakeDocumentSource();
      source.pickedFile = other.path;
      await _pump(tester, source: source);
      await _open(tester, CombineScreen(first: _book()));
      await tester.tap(_tool('Add PDFs'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Browse folders'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await pumpUntil(
        tester,
        () => find.byType(CombineRow).evaluate().length == 2,
      );
      await tester.pumpAndSettle();
      expect(find.byType(ToolNameCard), findsOneWidget);
      expect(tester.widget<DockTool>(find.byType(DockTool)).first, isFalse);
      expect(_button(tester).onPressed, isNotNull);

      await tester.tap(find.byType(ToolNameCard));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);
    });
  });

  testWidgets('saving shows how far it is, and Cancel stops it', (
    tester,
  ) async {
    var cancelled = false;
    await _pump(tester, textScale: 2);
    await _open(
      tester,
      Scaffold(
        bottomNavigationBar: ToolBarProgress(
          label: 'Page 2 of 5',
          value: 0.4,
          canCancel: true,
          onCancel: () => cancelled = true,
        ),
      ),
    );
    expect(find.byType(DockProgress), findsOneWidget);
    expect(
      tester
          .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
          .value,
      0.4,
    );
    await tester.tap(find.text('Cancel'));
    expect(cancelled, isTrue);
  });

  group('Settings', () {
    testWidgets('each icon on a shape, what is chosen under the name', (
      tester,
    ) async {
      await _pump(tester);
      await _settings(tester);
      expect(find.byType(ShapeBadge), findsWidgets);
      final name = tester.getRect(find.text('Style'));
      final value = tester.getRect(find.text('Expressive'));
      expect(value.top, greaterThanOrEqualTo(name.bottom));
      expect(value.left, name.left);
    });

    testWidgets('style and theme are joined buttons on a floating sheet', (
      tester,
    ) async {
      await _pump(tester);
      await _settings(tester);
      await _tapRow(tester, 'Theme');
      final choice = find.byType(JoinedButtons<ThemeMode>);
      expect(choice, findsOneWidget);
      await tester.tap(
        find.descendant(of: choice, matching: find.text('Dark')),
      );
      await tester.pumpAndSettle();
      expect(
        Theme.of(tester.element(choice)).brightness,
        Brightness.dark,
        reason: 'shown at once, behind the sheet too',
      );
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();

      // Away and back: the sheet changes its shape under the finger.
      await _tapRow(tester, 'Style');
      await tester.tap(find.text('Desk blotter').last);
      await tester.pumpAndSettle();
      expect(find.byType(ShapeBadge), findsNothing);
      await tester.tap(find.text('Expressive').last);
      await tester.pumpAndSettle();
      expect(find.byType(ShapeBadge), findsWidgets);
    });
  });

  testWidgets('the other styles keep their bars', (tester) async {
    for (final screen in [
      OrganisePagesScreen(document: _book()),
      ExtractPagesScreen(document: _book()),
      CombineScreen(first: _book()),
      const PhotosToPdfScreen(photos: ['/cache/photos/1.jpg']),
    ]) {
      if (find.byType(Scaffold).evaluate().isEmpty) {
        await _pump(tester, style: 'material');
      }
      await _open(tester, screen);
      expect(find.byType(FloatingDock), findsNothing);
      expect(find.byType(MainButton), findsNothing);
      expect(find.byType(ToolHeader), findsNothing);
      expect(find.byType(ToolBar), findsOneWidget);
      Navigator.of(tester.element(find.byType(ToolBar))).pop();
      await tester.pumpAndSettle();
    }
  });

  // States the accessibility test doesn't open. Anything too wide or tall
  // fails the test by itself.
  final states = <String, Future<void> Function(WidgetTester)>{
    'Organise pages, saving choices': (tester) async {
      await _open(tester, OrganisePagesScreen(document: _book()));
      await tester.tap(find.byTooltip('Select all'));
      await tester.pumpAndSettle();
      await tester.tap(_tool('Rotate'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(MainButton));
      await tester.pumpAndSettle();
      expect(find.text('Save as copy'), findsOneWidget);
    },
    'Split every few pages, four digits': (tester) async {
      _pdf.pageCount = 2000;
      await _open(tester, ExtractPagesScreen(document: _book(pages: 2000)));
      await tester.tap(find.text('Every few pages'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '1000');
      await tester.pumpAndSettle();
    },
    'Split by ranges': (tester) async {
      await _open(tester, ExtractPagesScreen(document: _book()));
      await tester.tap(find.text('By ranges'));
      await tester.pumpAndSettle();
    },
    'Page size and quality': (tester) async {
      await _open(tester, const PhotosToPdfScreen(photos: ['/cache/1.jpg']));
      await tester.tap(find.textContaining('Letter pages'));
      await tester.pumpAndSettle();
    },
    'Crop': (tester) async =>
        _open(tester, CropScreen(page: PhotoPage('/cache/1.jpg'))),
    for (final row in ['Style', 'Theme', 'PDFs open with', 'Page colour'])
      row: (tester) async {
        await _settings(tester);
        await _tapRow(tester, row);
      },
    "What's new": (tester) async {
      PackageInfo.setMockInitialValues(
        appName: 'PageWick',
        packageName: 'com.armaan730.pagewick',
        version: '1.7.0',
        buildNumber: '1',
        buildSignature: '',
      );
      await _settings(tester);
      // The changelog is read from a real file.
      await pumpUntilFound(tester, find.text('1.7.0', skipOffstage: false));
      await _tapRow(tester, "What's new");
      expect(find.text("What's new in 1.7.0"), findsOneWidget);
    },
  };
  for (final MapEntry(key: name, value: show) in states.entries) {
    for (final (where, screen) in [
      ('on a phone', _phone),
      ('sideways', _sideways),
    ]) {
      testWidgets('$name fits at 200% text $where', (tester) async {
        await _pump(tester, screen: screen, textScale: 2);
        await show(tester);
      });
    }
  }
}
