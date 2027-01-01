import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:pagewick/app/parts/windows_parts.dart';
import 'package:pagewick/core/pdf/pdf_service.dart';
import 'package:pagewick/core/platform/document_source.dart';
import 'package:pagewick/core/saving/document_saver.dart';
import 'package:pagewick/core/saving/page_map.dart';
import 'package:pagewick/features/combine/combine_screen.dart';
import 'package:pagewick/features/compress/compress_screen.dart';
import 'package:pagewick/features/earlier_versions/earlier_versions_screen.dart';
import 'package:pagewick/features/library/library_repository.dart';
import 'package:pagewick/features/library/choose_pdf_windows.dart';
import 'package:pagewick/features/library/library_window.dart';
import 'package:pagewick/features/library/move_to_screen.dart';
import 'package:pagewick/features/new_pdf/crop_screen.dart';
import 'package:pagewick/features/new_pdf/page_setup.dart';
import 'package:pagewick/features/new_pdf/photo_pdf_maker.dart';
import 'package:pagewick/features/new_pdf/photos_to_pdf_screen.dart';
import 'package:pagewick/features/opening/open_document.dart';
import 'package:pagewick/features/organise/organise_pages_screen.dart';
import 'package:pagewick/features/sign/draw_signature_screen.dart';
import 'package:pagewick/features/sign/signature.dart';
import 'package:pagewick/features/sign/signature_pad.dart';
import 'package:pagewick/features/split/extract_pages_screen.dart';
import 'package:pagewick/features/tabs/pdf_tabs.dart';
import 'package:pagewick/features/tools/windows_page_grid.dart';
import 'package:pagewick/features/tools/windows_tool.dart';
import 'package:path/path.dart' as p;

import '../helpers.dart';

/// The page tools in the Windows app.

const _photos = ['/cache/1.jpg', '/cache/2.jpg', '/cache/3.jpg'];

late Directory _dir;
late File _file;
late FakePdfService _pdf;
late FakeDocumentSource _source;
late DocumentSaver _saver;

/// What the photos were made into: each page, its size and its quality.
late List<(PhotoPage, PageSize, PhotoQuality)> _drawn;

OpenedDocument _book({int pages = 12}) => OpenedDocument(
  hash: '%PDF v1',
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
  // The tests' letters are wide, and the commands say their names here.
  Size window = const Size(1600, 900),
  double textScale = 1,
  String theme = 'light',
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = window;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await pumpApp(
    tester,
    pdf: _pdf,
    source: _source,
    startOnFolders: false,
    photoPdfMaker: PhotoPdfMaker(
      pdf: _pdf,
      source: _source,
      workDir: Directory(p.join(_dir.path, 'photos')),
      render: (page, size, quality) async {
        _drawn.add((page, size, quality));
        return JpegPage(Uint8List.fromList([1]), width: 100, height: 200);
      },
    ),
    overrides: [
      documentSaverProvider.overrideWith(
        (ref) => _saver = DocumentSaver(
          pdf: _pdf,
          library: ref.watch(libraryRepositoryProvider),
          source: _source,
          hashFile: (path) async => File(path).readAsStringSync(),
          backupsDir: Directory(p.join(_dir.path, 'backups')),
          workDir: Directory(p.join(_dir.path, 'work')),
        ),
      ),
    ],
    prefsValues: {
      'onboardingDone': true,
      'themeMode': theme,
      'libraryFolders': ['/pc/Books'],
    },
  );
}

/// Opens [screen] over the library, in its tab. Gives what it closed with.
Future<Object? Function()> _open(
  WidgetTester tester,
  Widget screen, {
  Finder? until,
}) async {
  Object? result;
  Navigator.of(tester.element(find.byType(LibraryWindow)))
      .push<Object?>(MaterialPageRoute(builder: (_) => screen))
      .then((value) => result = value);
  await tester.pump();
  if (until != null) await pumpUntilFound(tester, until);
  await tester.pumpAndSettle();
  return () => result;
}

Future<void> _press(
  WidgetTester tester,
  LogicalKeyboardKey key, {
  bool control = false,
  bool shift = false,
}) async {
  final held = [
    if (control) LogicalKeyboardKey.controlLeft,
    if (shift) LogicalKeyboardKey.shiftLeft,
  ];
  for (final key in held) {
    await tester.sendKeyDownEvent(key);
  }
  await tester.sendKeyEvent(key);
  for (final key in held.reversed) {
    await tester.sendKeyUpEvent(key);
  }
  await tester.pumpAndSettle();
}

WindowsPageGrid<T> _grid<T extends Object>(WidgetTester tester) =>
    tester.widget(find.byType(WindowsPageGrid<T>));

/// The page at [place], counted from 1.
Finder _at<T extends Object>(WidgetTester tester, int place) => find.descendant(
  of: find.byType(WindowsPageGrid<T>),
  matching: find.byKey(ValueKey<T>(_grid<T>(tester).ids[place - 1])),
);

/// The places selected, counted from 1.
List<int> _selected<T extends Object>(WidgetTester tester) {
  final grid = _grid<T>(tester);
  return [
    for (final (i, id) in grid.ids.indexed)
      if (grid.selected.contains(id)) i + 1,
  ];
}

Future<void> _click<T extends Object>(
  WidgetTester tester,
  int place, {
  LogicalKeyboardKey? holding,
}) async {
  if (holding != null) await tester.sendKeyDownEvent(holding);
  await tester.tap(_at<T>(tester, place), kind: PointerDeviceKind.mouse);
  if (holding != null) await tester.sendKeyUpEvent(holding);
  await tester.pumpAndSettle();
}

/// Drags the page at [place] to the gap before the one at [before].
Future<void> _drag<T extends Object>(
  WidgetTester tester,
  int place,
  int before,
) async {
  final to = tester.getRect(_at<T>(tester, before)).centerLeft;
  final mouse = await tester.startGesture(
    tester.getCenter(_at<T>(tester, place)),
    kind: PointerDeviceKind.mouse,
  );
  await mouse.moveBy(const Offset(10, 0));
  await tester.pump();
  await mouse.moveTo(to);
  await tester.pump();
  await mouse.up();
  await tester.pumpAndSettle();
}

Finder _button(String label) => find.ancestor(
  of: find.text(label),
  matching: find.byWidgetPredicate((widget) => widget is ButtonStyleButton),
);

bool _on(WidgetTester tester, String label) =>
    tester.widget<ButtonStyleButton>(_button(label)).onPressed != null;

Future<void> _tap(WidgetTester tester, Finder what) async {
  await tester.tap(what);
  await tester.pumpAndSettle();
}

/// Taps [button] and waits for what it saves, on the real disk. What was
/// saved may then open, whose spinner never settles.
Future<void> _save(
  WidgetTester tester,
  String button,
  bool Function() done,
) async {
  await tester.tap(_button(button));
  await tester.pump();
  await pumpUntil(tester, done);
  await tester.pump(const Duration(seconds: 1));
}

ProviderContainer _container(WidgetTester tester) => ProviderScope.containerOf(
  tester.element(find.byType(LibraryWindow, skipOffstage: false)),
);

void main() {
  final windows = TargetPlatformVariant.only(TargetPlatform.windows);

  setUp(() {
    _dir = Directory.systemTemp.createTempSync('pagewick_windows_tools');
    _file = File(p.join(_dir.path, 'Book.pdf'))..writeAsStringSync('%PDF v1');
    _pdf = FakePdfService(pageCount: 12);
    _source = FakeDocumentSource()
      ..roots = const [StorageRoot('/pc/Books', StorageKind.folder)];
    _drawn = [];
  });
  tearDown(() => _dir.deleteSync(recursive: true));

  group('Organise pages', () {
    /// The pages' order, by the place each had at first.
    late List<int> first;
    List<int> order(WidgetTester tester) => [
      for (final id in _grid<int>(tester).ids) first.indexOf(id) + 1,
    ];

    Future<Object? Function()> open(WidgetTester tester) async {
      await _pump(tester);
      final result = await _open(
        tester,
        OrganisePagesScreen(document: _book()),
      );
      first = [..._grid<int>(tester).ids];
      return result;
    }

    testWidgets('pages are selected as in Explorer', (tester) async {
      await open(tester);
      await _click<int>(tester, 2);
      await _click<int>(tester, 4);
      expect(_selected<int>(tester), [4]);
      expect(find.text('1 of 12 selected'), findsOneWidget);
      await _click<int>(tester, 2, holding: LogicalKeyboardKey.controlLeft);
      expect(_selected<int>(tester), [2, 4]);
      await _click<int>(tester, 5, holding: LogicalKeyboardKey.shiftLeft);
      expect(_selected<int>(tester), [2, 3, 4, 5]);
      // The tick box adds and takes off, without a key.
      await tester.tapAt(
        tester.getRect(_at<int>(tester, 3)).topRight + const Offset(-14, 14),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();
      expect(_selected<int>(tester), [2, 4, 5]);
      await _press(tester, LogicalKeyboardKey.keyA, control: true);
      expect(_selected<int>(tester), hasLength(12));
      expect(_on(tester, 'Delete'), isFalse, reason: 'one page has to stay');
    }, variant: windows);

    testWidgets('a finger adds pages', (tester) async {
      await open(tester);
      await _tap(tester, _at<int>(tester, 2));
      await _tap(tester, _at<int>(tester, 4));
      expect(_selected<int>(tester), [2, 4]);
    }, variant: windows);

    testWidgets('Escape unselects, then closes', (tester) async {
      await open(tester);
      await _click<int>(tester, 2);
      await _press(tester, LogicalKeyboardKey.escape);
      expect(_selected<int>(tester), isEmpty);
      await _press(tester, LogicalKeyboardKey.escape);
      expect(find.byType(WindowsTool), findsNothing);
    }, variant: windows);

    testWidgets('a selected page alone keeps nothing open', (tester) async {
      await open(tester);
      await _click<int>(tester, 2);
      final may = _container(tester).read(pdfTabsProvider.notifier).mayQuit();
      await tester.pumpAndSettle();
      expect(await may, isTrue);
    }, variant: windows);

    testWidgets('a change is asked about', (tester) async {
      await open(tester);
      await _click<int>(tester, 2);
      await _tap(tester, _button('Rotate'));
      final asks = _container(tester).read(pdfTabsProvider.notifier).mayQuit();
      await tester.pumpAndSettle();
      expect(find.text('Discard changes?'), findsOneWidget);
      await _tap(tester, find.text('Cancel'));
      expect(await asks, isFalse);
      expect(_selected<int>(tester), [2]);
    }, variant: windows);

    testWidgets('the arrow keys walk, Shift selects', (tester) async {
      await open(tester);
      await _press(tester, LogicalKeyboardKey.arrowRight);
      expect(_selected<int>(tester), [1]);
      await _press(tester, LogicalKeyboardKey.arrowRight);
      expect(_selected<int>(tester), [2]);
      await _press(tester, LogicalKeyboardKey.arrowRight, shift: true);
      expect(_selected<int>(tester), [2, 3]);
      // Ctrl walks on without selecting, and Space selects.
      await _press(tester, LogicalKeyboardKey.arrowRight, control: true);
      await _press(tester, LogicalKeyboardKey.arrowRight, control: true);
      expect(_selected<int>(tester), [2, 3]);
      await _press(tester, LogicalKeyboardKey.space);
      expect(_selected<int>(tester), [2, 3, 5]);
      await _press(tester, LogicalKeyboardKey.end);
      expect(_selected<int>(tester), [12]);
      expect(_at<int>(tester, 12).hitTestable(), findsOneWidget);
      await _press(tester, LogicalKeyboardKey.home);
      expect(_selected<int>(tester), [1]);
      // One row down.
      await _press(tester, LogicalKeyboardKey.arrowDown);
      final [down] = _selected<int>(tester);
      expect(
        tester.getTopLeft(_at<int>(tester, down)).dx,
        tester.getTopLeft(_at<int>(tester, 1)).dx,
      );
    }, variant: windows);

    testWidgets('the mouse drags what is selected', (tester) async {
      await open(tester);
      await _drag<int>(tester, 1, 4);
      expect(order(tester).take(5), [2, 3, 1, 4, 5]);
      // It stays selected, and goes with another.
      expect(_selected<int>(tester), [3]);
      await _click<int>(tester, 5, holding: LogicalKeyboardKey.controlLeft);
      await _drag<int>(tester, 5, 1);
      expect(order(tester).take(5), [1, 5, 2, 3, 4]);

      await _press(tester, LogicalKeyboardKey.keyZ, control: true);
      expect(order(tester).take(5), [2, 3, 1, 4, 5]);
      await _press(tester, LogicalKeyboardKey.keyY, control: true);
      expect(order(tester).take(5), [1, 5, 2, 3, 4]);
    }, variant: windows);

    testWidgets('dropped off the pages, nothing moves', (tester) async {
      await open(tester);
      final mouse = await tester.startGesture(
        tester.getCenter(_at<int>(tester, 1)),
        kind: PointerDeviceKind.mouse,
      );
      await mouse.moveBy(const Offset(10, 0));
      await tester.pump();
      await mouse.moveTo(tester.getCenter(find.text('Changes')));
      await tester.pump();
      await mouse.up();
      await tester.pumpAndSettle();
      expect(order(tester).first, 1);
      expect(find.text('No changes yet'), findsOneWidget);
    }, variant: windows);

    testWidgets('the right button is about the page under it', (tester) async {
      await open(tester);
      await _click<int>(tester, 2);
      await tester.tap(_at<int>(tester, 4), buttons: kSecondaryButton);
      await tester.pumpAndSettle();
      expect(_selected<int>(tester), [4]);
      expect(find.byType(MenuItemButton), findsNWidgets(4));
      await _tap(tester, find.widgetWithText(MenuItemButton, 'Duplicate'));
      // Beside it, a new one.
      expect(order(tester).take(6), [1, 2, 3, 4, 0, 5]);
      expect(find.text('1 duplicated'), findsOneWidget);
    }, variant: windows);

    testWidgets('Delete, and what changed', (tester) async {
      await open(tester);
      await _click<int>(tester, 2);
      await _press(tester, LogicalKeyboardKey.delete);
      expect(order(tester).take(3), [1, 3, 4]);
      expect(find.text('1 deleted'), findsOneWidget);
      expect(_on(tester, 'Rotate'), isFalse);
    }, variant: windows);

    testWidgets('Move asks where', (tester) async {
      await open(tester);
      await _click<int>(tester, 1);
      await _tap(tester, _button('Move'));
      expect(find.text('Move 1 page'), findsOneWidget);
      Finder move() => find.descendant(
        of: find.byType(WindowsDialog),
        matching: find.widgetWithText(FilledButton, 'Move'),
      );
      bool ready() => tester.widget<FilledButton>(move()).onPressed != null;
      expect(ready(), isFalse);
      await tester.enterText(find.byType(TextField), '13');
      await tester.pumpAndSettle();
      expect(ready(), isFalse);
      await tester.enterText(find.byType(TextField), '2');
      await tester.pumpAndSettle();
      // Up is one more.
      await _press(tester, LogicalKeyboardKey.arrowUp);
      await _tap(tester, move());
      expect(order(tester).take(4), [2, 3, 1, 4]);

      await _tap(tester, _button('Move'));
      await _tap(tester, find.text('To the end'));
      await _tap(tester, move());
      expect(order(tester).last, 1);
    }, variant: windows);

    testWidgets('Save and Save as copy', (tester) async {
      var result = await open(tester);
      expect(_on(tester, 'Save'), isFalse);
      await _click<int>(tester, 2);
      await _press(tester, LogicalKeyboardKey.delete);
      await _save(tester, 'Save as copy', () => result() != null);
      expect(_source.documents, hasLength(1));
      expect(_file.readAsStringSync(), '%PDF v1');

      result = await open(tester);
      await _click<int>(tester, 2);
      await _press(tester, LogicalKeyboardKey.delete);
      await _save(tester, 'Save', () => result() != null);
      expect(_file.readAsStringSync(), contains('arranged'));
    }, variant: windows);
  });

  group('Extract or split', () {
    String typed(WidgetTester tester) =>
        tester.widget<TextField>(find.byType(TextField)).controller!.text;

    testWidgets('clicks and typing are the same pages', (tester) async {
      await _pump(tester);
      await _open(tester, ExtractPagesScreen(document: _book()));
      await _click<int>(tester, 2);
      await _click<int>(tester, 5);
      expect(typed(tester), '2, 5');
      await _click<int>(tester, 7, holding: LogicalKeyboardKey.shiftLeft);
      expect(typed(tester), '2, 5-7');
      await _click<int>(tester, 2);
      expect(typed(tester), '5-7');
      expect(find.text('Extract 3 pages'), findsOneWidget);

      await tester.enterText(find.byType(TextField), '1, 3-4');
      await tester.pumpAndSettle();
      expect(_selected<int>(tester), [1, 3, 4]);
      await tester.enterText(find.byType(TextField), '40');
      await tester.pumpAndSettle();
      expect(find.text('Pages go from 1 to 12.'), findsOneWidget);
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
    }, variant: windows);

    testWidgets('makes the new PDF', (tester) async {
      await _pump(tester);
      await _open(tester, ExtractPagesScreen(document: _book()));
      await _click<int>(tester, 2);
      await _save(tester, 'Extract 1 page', () => _source.documents.isNotEmpty);
      expect(_source.documents, hasLength(1));
    }, variant: windows);

    testWidgets('split every few pages, and by ranges', (tester) async {
      await _pump(tester);
      await _open(tester, ExtractPagesScreen(document: _book()));
      await _tap(tester, find.text('Every few pages'));
      await tester.enterText(find.byType(TextField), '5');
      await tester.pumpAndSettle();
      expect(find.text('Split into 3'), findsOneWidget);
      expect(find.text('Pages 11-12'), findsOneWidget);
      await _press(tester, LogicalKeyboardKey.arrowUp);
      expect(typed(tester), '6');
      expect(find.text('Split into 2'), findsOneWidget);

      await _tap(tester, find.text('By ranges'));
      await tester.enterText(find.byType(TextField), '1-3, 4-12');
      await tester.pumpAndSettle();
      await _save(tester, 'Split into 2', () => _source.documents.length == 2);
    }, variant: windows);
  });

  group('Combine PDFs', () {
    late List<String> paths;

    Future<Object? Function()> open(WidgetTester tester) async {
      paths = [
        for (final name in ['a', 'b', 'c'])
          (File(
            p.join(_dir.path, '$name.pdf'),
          )..writeAsStringSync('%PDF')).path,
      ];
      await _pump(tester);
      return _open(
        tester,
        CombineScreen(paths: paths),
        until: find.byTooltip('Move c up'),
      );
    }

    List<String> order(WidgetTester tester) => ['a', 'b', 'c']
      ..sort(
        (x, y) => tester
            .getTopLeft(find.text(x))
            .dy
            .compareTo(tester.getTopLeft(find.text(y)).dy),
      );

    testWidgets('the order, by buttons and by dragging', (tester) async {
      await open(tester);
      expect(find.text('3 PDFs, 36 pages'), findsOneWidget);
      expect(find.text('Become pages 13 to 24'), findsOneWidget);
      await _tap(tester, find.byTooltip('Move c up'));
      expect(order(tester), ['a', 'c', 'b']);
      await _tap(tester, find.byTooltip('Move a down'));
      expect(order(tester), ['c', 'a', 'b']);

      final mouse = await tester.startGesture(
        tester.getCenter(find.text('b')),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump();
      for (var i = 0; i < 10; i++) {
        await mouse.moveBy(const Offset(0, -20));
        await tester.pump(const Duration(milliseconds: 50));
      }
      await mouse.up();
      await tester.pumpAndSettle();
      expect(order(tester), ['b', 'c', 'a']);
    }, variant: windows);

    testWidgets('named, and combined', (tester) async {
      final result = await open(tester);
      await tester.enterText(find.byType(TextField), '');
      await tester.pumpAndSettle();
      expect(_on(tester, 'Combine'), isFalse);
      await tester.enterText(find.byType(TextField), 'All of it');
      await tester.pumpAndSettle();
      // Delete is the box's while typing in it.
      await _press(tester, LogicalKeyboardKey.delete);
      expect(order(tester), ['a', 'b', 'c']);
      await _save(tester, 'Combine', () => _source.documents.isNotEmpty);
      expect(_source.documents.keys.single, contains('All of it.pdf'));
      expect([for (final s in _pdf.combined.single) s.path], paths);
      result();
    }, variant: windows);

    testWidgets('Add PDFs is a dialog', (tester) async {
      _source.pdfsOnDevice = [
        for (final name in ['one', 'two'])
          PdfFileInfo(
            path: '/pc/Books/$name.pdf',
            name: '$name.pdf',
            sizeBytes: 2048,
            modified: DateTime(2026, 1, 2),
          ),
      ];
      await _pump(tester);
      await _open(tester, const CombineScreen());
      expect(_on(tester, 'Combine'), isFalse);
      await _tap(tester, _button('Add PDFs'));
      expect(find.byType(WindowsDialog), findsOneWidget);
      await _tap(tester, find.text('two'));
      await _tap(tester, find.text('one'));
      await _tap(tester, find.text('Add 2 PDFs'));
      await pumpUntilFound(tester, find.byTooltip('Move one up'));
      await tester.pumpAndSettle();
      expect(find.text('2 PDFs, 24 pages'), findsOneWidget);
      expect(_on(tester, 'Combine'), isTrue);
    }, variant: windows);
  });

  group('New PDF from photos', () {
    testWidgets('its pages, size, quality and name', (tester) async {
      await _pump(tester);
      await _open(tester, const PhotosToPdfScreen(photos: _photos));
      await _click<String>(tester, 1);
      await _tap(tester, _button('Rotate'));
      await _drag<String>(tester, 1, 3);
      await _click<String>(tester, 3);
      await _press(tester, LogicalKeyboardKey.delete);
      await _tap(tester, find.text('Fit photo'));
      await _tap(tester, find.text('Best'));
      await tester.enterText(find.byType(TextField), 'Garden');
      await tester.pumpAndSettle();
      expect(find.text(r'2 pages, in Documents\PageWick'), findsOneWidget);
      await _save(tester, 'Create', () => _source.documents.isNotEmpty);

      expect(_source.documents.keys.single, contains('Garden.pdf'));
      expect(
        [for (final (page, _, _) in _drawn) (page.path, page.quarterTurns)],
        [(_photos[1], 0), (_photos[0], 1)],
      );
      final (_, size, quality) = _drawn.first;
      expect((size, quality), (PageSize.values.last, PhotoQuality.values.last));
    }, variant: windows);

    testWidgets('Crop needs one photo', (tester) async {
      await _pump(tester);
      await _open(tester, const PhotosToPdfScreen(photos: _photos));
      expect(_on(tester, 'Crop'), isFalse);
      await _click<String>(tester, 1);
      expect(_on(tester, 'Crop'), isTrue);
      await _click<String>(tester, 2, holding: LogicalKeyboardKey.controlLeft);
      expect(_on(tester, 'Crop'), isFalse);
    }, variant: windows);
  });

  group('Crop photo', () {
    Future<Object? Function()> open(WidgetTester tester) async {
      final photo = File(p.join(_dir.path, 'photo.png'))
        ..writeAsBytesSync(img.encodePng(img.Image(width: 400, height: 300)));
      await _pump(tester);
      final result = await _open(
        tester,
        CropScreen(page: PhotoPage(photo.path), number: 2, total: 3),
      );
      await pumpUntil(tester, () => _on(tester, 'Done'));
      await tester.pumpAndSettle();
      return result;
    }

    testWidgets('how much each edge cuts off is typed', (tester) async {
      final result = await open(tester);
      expect(find.text('Photo 2 of 3'), findsOneWidget);
      expect(_on(tester, 'Reset'), isFalse);
      final boxes = find.byType(TextField);
      await tester.enterText(boxes.at(0), '10');
      await tester.pumpAndSettle();
      await tester.enterText(boxes.at(3), '25');
      await tester.pumpAndSettle();
      await _press(tester, LogicalKeyboardKey.arrowDown);
      // Emptied and left: what it was.
      await tester.enterText(boxes.at(1), '');
      await _tap(tester, boxes.at(0));
      expect(tester.widget<TextField>(boxes.at(1)).controller!.text, '0');

      await _tap(tester, _button('Done'));
      final crop = result()! as Rect;
      expect(crop.top, closeTo(.1, .001));
      expect(crop.left, closeTo(.24, .001));
      expect((crop.right, crop.bottom), (1, 1));
    }, variant: windows);

    testWidgets('dragging an edge shows in its box', (tester) async {
      await open(tester);
      await tester.dragFrom(
        tester.getRect(find.byType(RawImage)).topCenter,
        const Offset(0, 60),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();
      final typed = tester
          .widget<TextField>(find.byType(TextField).at(0))
          .controller!
          .text;
      expect(int.parse(typed), greaterThan(0));
      await _tap(tester, _button('Reset'));
      expect(_on(tester, 'Reset'), isFalse);
    }, variant: windows);
  });

  group('Compress PDF', () {
    Future<Object? Function()> open(WidgetTester tester) async {
      await _pump(tester);
      return _open(
        tester,
        CompressScreen(document: _book()),
        until: find.text('Balanced'),
      );
    }

    testWidgets('how small, then the copy', (tester) async {
      final result = await open(tester);
      expect(find.text('Now 10.5 MB'), findsOneWidget);
      expect(find.text('About 1.5 MB'), findsOneWidget);
      await _tap(tester, find.text('Small'));
      expect(find.text('About 1.1 MB'), findsOneWidget);
      await _save(
        tester,
        'Save smaller copy',
        () => find.text('Share copy').evaluate().isNotEmpty,
      );
      expect(find.text('Smaller copy saved'), findsOneWidget);
      expect(find.text('Book (smaller).pdf'), findsOneWidget);
      await _tap(tester, _button('Open'));
      expect(result(), isA<CompressOpenCopy>());
    }, variant: windows);

    testWidgets('a size limit is asked for in a dialog', (tester) async {
      await open(tester);
      await _tap(tester, find.text('Fit a size limit'));
      expect(find.byType(WindowsDialog), findsOneWidget);
      await _tap(tester, find.widgetWithText(ChoiceChip, '2 MB'));
      await _tap(tester, _button('Keep it under 2 MB'));
      expect(find.text('Under 2 MB'), findsOneWidget);
    }, variant: windows);

    testWidgets('a PDF that is small already', (tester) async {
      _pdf.shrinker.hasImages = false;
      await _pump(tester);
      await _open(
        tester,
        CompressScreen(document: _book()),
        until: find.text('Already small'),
      );
      expect(find.text('Save smaller copy'), findsNothing);
      expect(find.byTooltip('Back'), findsOneWidget);
    }, variant: windows);
  });

  group('Draw your signature', () {
    testWidgets('drawn with the mouse in a dialog', (tester) async {
      await _pump(tester);
      DrawnSignature? drawn;
      askToDrawSignature(
        tester.element(find.byType(LibraryWindow)),
        SignatureKind.signature,
      ).then((value) => drawn = value).ignore();
      await tester.pumpAndSettle();
      expect(find.byType(WindowsDialog), findsOneWidget);
      expect(_on(tester, 'Use it'), isFalse);
      final mouse = await tester.startGesture(
        tester.getCenter(find.byType(SignaturePad)) - const Offset(60, 0),
        kind: PointerDeviceKind.mouse,
      );
      for (var i = 0; i < 10; i++) {
        await mouse.moveBy(const Offset(10, 4));
      }
      await mouse.up();
      await tester.pumpAndSettle();
      await _tap(tester, _button('Use it'));
      expect(drawn, isNotNull);
      expect(find.byType(WindowsDialog), findsNothing);
    }, variant: windows);
  });

  group('Earlier versions', () {
    Future<void> open(WidgetTester tester) async {
      _container(tester).read(documentSaverProvider);
      await tester.runAsync(
        () => _saver.replace(
          path: _file.path,
          oldHash: '%PDF v1',
          pages: PageMap([for (var page = 1; page <= 12; page++) page]),
          write: (path) => File(path).writeAsString('%PDF v2'),
        ),
      );
      Navigator.of(tester.element(find.byType(LibraryWindow)))
          .push<void>(
            MaterialPageRoute(builder: (_) => const EarlierVersionsScreen()),
          )
          .ignore();
      await tester.pump();
      await pumpUntilFound(tester, find.text('Restore'));
      await tester.pumpAndSettle();
    }

    testWidgets('each has its own buttons', (tester) async {
      await _pump(tester);
      await open(tester);
      expect(find.textContaining('Book', findRichText: true), findsWidgets);
      expect(find.textContaining('Replaced '), findsOneWidget);
      await tester.tap(find.byTooltip('Save as copy'));
      await tester.pump();
      await pumpUntilGone(tester, find.byType(LinearProgressIndicator));
      await tester.pumpAndSettle();
      expect(_source.documents, hasLength(1));

      await _tap(tester, _button('Restore'));
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Restore'),
        ),
      );
      await tester.pump();
      await pumpUntilGone(tester, find.byType(LinearProgressIndicator));
      await tester.pumpAndSettle();
      expect(_file.readAsStringSync(), '%PDF v1');
    }, variant: windows);
  });

  // Every tool and dialog in the smallest window, with large text, and in
  // both themes. Anything too wide or tall fails the test by itself.
  Future<void> compress(WidgetTester tester) => _open(
    tester,
    CompressScreen(document: _book()),
    until: find.text('Balanced', skipOffstage: false),
  );

  void dialog(WidgetTester tester, Widget child) => showDialog<void>(
    context: tester.element(find.byType(LibraryWindow)),
    builder: (_) => child,
  ).ignore();

  final screens = <String, Future<void> Function(WidgetTester)>{
    'Organise pages': (tester) async {
      await _open(tester, OrganisePagesScreen(document: _book()));
      await _click<int>(tester, 1);
      await _press(tester, LogicalKeyboardKey.delete);
      await _click<int>(tester, 1);
    },
    'Extract pages': (tester) async {
      await _open(tester, ExtractPagesScreen(document: _book()));
      await _click<int>(tester, 1);
    },
    'Split': (tester) async {
      await _open(tester, ExtractPagesScreen(document: _book()));
      await _tap(tester, find.text('Every few pages'));
    },
    'Combine PDFs': (tester) async {
      await _open(
        tester,
        CombineScreen(first: _book()),
        until: find.byTooltip('Remove Book'),
      );
    },
    'New PDF': (tester) async {
      await _open(tester, const PhotosToPdfScreen(photos: _photos));
      await _click<String>(tester, 1);
    },
    'Crop photo': (tester) async {
      await _open(
        tester,
        CropScreen(page: PhotoPage(_photos.first), number: 1, total: 3),
      );
    },
    'Compress PDF': compress,
    'Compress PDF, a size limit': (tester) async {
      await compress(tester);
      await tester.ensureVisible(find.text('Fit a size limit'));
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Fit a size limit'));
    },
    'Compress PDF, saved': (tester) async {
      await compress(tester);
      await _save(
        tester,
        'Save smaller copy',
        () => find.text('Share copy').evaluate().isNotEmpty,
      );
    },
    'Move to': (tester) async {
      dialog(tester, const MoveToScreen(count: 2));
      await tester.pumpAndSettle();
    },
    'Choose a PDF': (tester) async {
      dialog(tester, const ChoosePdfDialog(title: 'Choose a PDF to sign'));
      await tester.pumpAndSettle();
      await _press(tester, LogicalKeyboardKey.arrowDown);
    },
    'Draw your signature': (tester) async {
      dialog(tester, const DrawSignatureScreen());
      await tester.pumpAndSettle();
    },
  };
  for (final MapEntry(key: name, value: show) in screens.entries) {
    for (final (window, scale) in [
      (const Size(640, 400), 1.0),
      (const Size(640, 400), 2.0),
      (const Size(1120, 640), 2.0),
    ]) {
      testWidgets(
        '$name fits ${window.width.round()} wide, text ×${scale.round()}',
        (tester) async {
          await _pump(tester, window: window, textScale: scale);
          await show(tester);
        },
        variant: windows,
      );
    }
    for (final theme in ['light', 'dark']) {
      testWidgets('$name can be read and heard, $theme', (tester) async {
        final semantics = tester.ensureSemantics();
        await _pump(tester, theme: theme);
        await show(tester);
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        semantics.dispose();
      }, variant: windows);
    }
  }
}
