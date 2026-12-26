import 'dart:math' as math;

import 'package:drift/native.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pagewick/app/parts/floating_dock.dart';
import 'package:pagewick/app/parts/turning_dock.dart';
import 'package:pagewick/app/theme/page_colour.dart';
import 'package:pagewick/features/settings/reading_defaults_provider.dart';
import 'package:pagewick/core/pdf/pdf_service.dart';
import 'package:pagewick/core/storage/database.dart';
import 'package:pagewick/core/storage/tables.dart';
import 'package:pagewick/features/annotations/annotation_history.dart';
import 'package:pagewick/features/annotations/annotations_repository.dart';
import 'package:pagewick/features/annotations/pen.dart';
import 'package:pagewick/features/ocr/ocr_repository.dart';
import 'package:pagewick/features/opening/open_document.dart';
import 'package:pagewick/features/outline/outline_list.dart';
import 'package:pagewick/features/outline/outline_sheet.dart';
import 'package:pagewick/features/reader/draw_tools.dart';
import 'package:pagewick/features/reader/floating_bars.dart';
import 'package:pagewick/features/reader/page_colour_sheet.dart';
import 'package:pagewick/features/reader/reader_bars.dart';
import 'package:pagewick/features/reader/reader_controller.dart';
import 'package:pagewick/features/reader/reader_menu.dart';
import 'package:pagewick/features/reader/selection_menu.dart';
import 'package:pagewick/features/search/search_status.dart';
import 'package:pdfrx/pdfrx.dart' show PdfDest, PdfDestCommand, PdfOutlineNode;

import '../helpers.dart';

/// The reader where bars float: the Expressive style's layout. The viewer
/// needs a real PDF, so the bars are shown over an empty page.

const _phone = Size(411, 914);

final _document = OpenedDocument(
  hash: 'guide',
  path: '/storage/emulated/0/Download/field-guide.pdf',
  displayName: 'field-guide.pdf',
  pdf: OpenedPdf(
    FakePdfDocument(pageCount: 120),
    pageCount: 120,
    isEncrypted: false,
    hasTextLayer: true,
  ),
);

final _row = Document(
  hash: 'guide',
  path: _document.path,
  sourceKind: SourceKind.path,
  displayName: _document.displayName,
  sizeBytes: 2048,
  mtime: DateTime(2026, 11, 20),
  pageCount: 120,
  isEncrypted: false,
  lastOpenedAt: DateTime(2026, 12, 1),
  lastPage: 1,
  isFavorite: false,
);

final _highlight = Annotation(
  id: 7,
  hash: 'guide',
  page: 1,
  kind: AnnotationKind.highlight,
  color: 0xFFFFD54F,
  geometry: '[]',
  createdAt: DateTime(2026),
  updatedAt: DateTime(2026),
);

/// The bars, and what was tapped on them.
class _Reader {
  _Reader(this.controller, this.tapped, this.penOptions, this.menuActions);

  final ReaderController controller;
  final List<String> tapped;
  final ValueNotifier<bool> penOptions;
  final ReaderMenuActions menuActions;
}

Future<_Reader> _open(
  WidgetTester tester, {
  Size screen = _phone,
  double textScale = 1,
  String theme = 'light',
  Widget Function(GlobalKey dock)? searchDock,
  List<Document> recent = const [],
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = screen;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final db = AppDatabase(NativeDatabase.memory());
  final history = AnnotationHistory(AnnotationsRepository(db));
  final penOptions = ValueNotifier(false);
  addTearDown(() async {
    history.dispose();
    penOptions.dispose();
    await db.close();
  });
  await pumpApp(
    tester,
    recent: recent,
    prefsValues: {
      'onboardingDone': true,
      'appStyle': 'expressive',
      'themeMode': theme,
    },
    overrides: [
      annotationsProvider.overrideWith(
        (ref, hash) => Stream.value([_highlight]),
      ),
      // The menu follows these, and drift's live queries never close on the
      // test clock: the test would hang at its end.
      recognisedPageCountProvider.overrideWith((ref, hash) => Stream.value(0)),
      recognisedTextCountProvider.overrideWith((ref, hash) => Stream.value(0)),
    ],
  );
  final dock = GlobalKey();
  final tapped = <String>[];
  VoidCallback log(String name) =>
      () => tapped.add(name);
  final menuActions = ReaderMenuActions(
    onUndo: log('undo'),
    onRedo: log('redo'),
    onShowInfo: log('info'),
    onRecogniseText: log('recognise'),
    onFillIn: log('fill in'),
    onSign: log('sign'),
    onOrganise: log('organise'),
    onExtract: log('extract'),
    onCombine: log('combine'),
    onEarlierVersions: log('earlier'),
    onShare: log('share'),
    onCompress: log('compress'),
    onPrint: log('print'),
    onSavePageImage: log('image'),
    onSaveAnnotated: log('annotated'),
    onSaveSearchable: log('searchable'),
  );
  Navigator.of(tester.element(find.byType(Scaffold).first)).push(
    MaterialPageRoute<void>(
      builder: (_) => Scaffold(
        body: Stack(
          children: [
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: ReaderTopBar(
                document: _document,
                onOpenSearch: log('open search'),
                onCloseSearch: log('close search'),
                onCancelEdit: log('cancel'),
                history: history,
                menuActions: menuActions,
                searchBar: const Text('the search box'),
              ),
            ),
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: ReaderBottomBar(
                dockKey: dock,
                document: _document,
                onGoToPage: log('go to page'),
                onShowContents: log('contents'),
                onShowThumbnails: log('pages'),
                onAddNote: log('note'),
                onDraw: log('draw'),
                history: history,
                onUndo: log('undo'),
                onRedo: log('redo'),
                selectionTools: (id) => SelectionTools(
                  dockKey: dock,
                  documentHash: _document.hash,
                  id: id,
                  onColour: (_, colour) =>
                      tapped.add('colour ${colour.toARGB32()}'),
                  onComment: (_) => tapped.add('comment'),
                  onDelete: (_) => tapped.add('delete'),
                  onDone: log('done'),
                ),
                penOptions: penOptions,
                searchDock: searchDock?.call(dock) ?? const Text('the matches'),
              ),
            ),
          ],
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  final container = ProviderScope.containerOf(
    tester.element(find.byType(ReaderBottomBar)),
  );
  return _Reader(
    container.read(readerProvider(_document).notifier),
    tapped,
    penOptions,
    menuActions,
  );
}

MatchesDock _matches(
  SearchStatus status, {
  GlobalKey? dock,
  int? page,
  void Function(String)? onTap,
}) => MatchesDock(
  dockKey: dock,
  status: status,
  page: page,
  onPrevious: () => onTap?.call('previous'),
  onNext: () => onTap?.call('next'),
);

PdfOutlineNode _node(
  String title,
  int? page, [
  List<PdfOutlineNode> children = const [],
]) => PdfOutlineNode(
  title: title,
  dest: page == null ? null : PdfDest(page, PdfDestCommand.xyz, null),
  children: children,
);

void main() {
  group('the reading dock', () {
    testWidgets('every tool has its name and runs its command', (tester) async {
      final reader = await _open(tester);
      for (final name in ['Contents', 'Pages', '1 / 120', 'Note', 'Draw']) {
        await tester.tap(find.text(name));
      }
      expect(reader.tapped, [
        'contents',
        'pages',
        'go to page',
        'note',
        'draw',
      ]);
    });

    testWidgets('the page number follows the page, read as words', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final reader = await _open(tester);
      reader.controller.setPage(42);
      await tester.pump();
      expect(find.text('42 / 120'), findsOneWidget);
      expect(find.bySemanticsLabel('Page 42 of 120'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('Note is on while the note is being placed, and cancels it', (
      tester,
    ) async {
      final reader = await _open(tester);
      reader.controller.setPlacingNote(true);
      await tester.pump();
      expect(find.byIcon(Icons.sticky_note_2), findsOneWidget);
      await tester.tap(find.text('Note'));
      await tester.pump();
      expect(find.byIcon(Icons.sticky_note_2), findsNothing);
      expect(reader.tapped, isEmpty);
    });

    testWidgets('Colour opens the page colours over the dock', (tester) async {
      await _open(tester);
      await tester.tap(find.text('Colour'));
      await tester.pumpAndSettle();
      final panel = tester.getRect(find.byType(PageColourPanel));
      expect(
        panel.bottom,
        lessThanOrEqualTo(tester.getRect(find.text('Contents')).top),
      );
      await tester.tap(find.text('Sepia'));
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(
        tester.element(find.byType(PageColourPanel)),
      );
      expect(container.read(pageColourProvider), PageColour.sepia);

      await tester.tapAt(const Offset(200, 300));
      await tester.pumpAndSettle();
      expect(find.byType(PageColourPanel), findsNothing);
    });

    for (final (width, scale) in [(320.0, 1.0), (360.0, 1.3)]) {
      testWidgets('colour names stay whole on $width dp at ${scale}x', (
        tester,
      ) async {
        await _open(tester, screen: Size(width, 800), textScale: scale);
        await tester.tap(find.text('Colour'));
        await tester.pumpAndSettle();
        for (final name in ['Normal', 'Grey', 'Sepia', 'Green', 'Night']) {
          final text = tester.renderObject<RenderParagraph>(find.text(name));
          expect(
            text.size.width,
            greaterThanOrEqualTo(text.getMaxIntrinsicWidth(double.infinity)),
            reason: name,
          );
        }
      });
    }
  });

  group('the top bar', () {
    testWidgets('leaves the page free between and under the pills', (
      tester,
    ) async {
      final reader = await _open(tester);
      final height = tester.getSize(find.byType(ReaderTopBar)).height;
      final insets = ReaderInsets.of(
        tester.element(find.byType(ReaderBottomBar)),
      );
      expect(height, insets.top, reason: 'the page starts under the bar');

      for (final change in [
        () => reader.controller.setDrawing(true),
        () => reader.controller.select(7),
        () => reader.controller.setSearchOpen(true),
      ]) {
        change();
        await tester.pumpAndSettle();
        expect(tester.getSize(find.byType(ReaderTopBar)).height, height);
      }
    });

    testWidgets('says which page is drawn on, with a ✕ to cancel', (
      tester,
    ) async {
      final reader = await _open(tester);
      reader.controller.setPage(14);
      reader.controller.setDrawing(true);
      await tester.pumpAndSettle();
      expect(find.text('Draw on page 14'), findsOneWidget);
      expect(find.byTooltip('Search'), findsNothing);
      await tester.tap(find.byTooltip('Cancel drawing'));
      expect(reader.tapped, ['cancel']);
    });

    testWidgets('searching: the box at the top, the matches at the bottom', (
      tester,
    ) async {
      final reader = await _open(tester);
      reader.controller.setSearchOpen(true);
      await tester.pumpAndSettle();
      expect(find.text('the search box'), findsOneWidget);
      expect(find.text('the matches'), findsOneWidget);
      expect(find.text('Contents'), findsNothing);
      await tester.tap(find.byTooltip('Close search'));
      expect(reader.tapped, ['close search']);
    });
  });

  group('drawing', () {
    testWidgets('Pen shows and hides its colours and widths', (tester) async {
      final reader = await _open(tester);
      reader.controller.setDrawing(true);
      reader.penOptions.value = true;
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Pen colour: Red'));
      await tester.tap(find.byTooltip('Line width: Bold'));
      await tester.pump();
      final container = ProviderScope.containerOf(
        tester.element(find.byType(DrawTools)),
      );
      expect(container.read(penProvider).colour, PenColour.red);
      expect(container.read(penProvider).width, PenWidth.bold);

      await tester.tap(find.text('Pen'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Pen colour: Red'), findsNothing);
      await tester.tap(find.text('Pen'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Pen colour: Red'), findsOneWidget);

      await tester.tap(find.text('Eraser'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Pen colour: Red'), findsNothing);
      expect(container.read(penProvider).tool, PenTool.eraser);

      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.text('Contents'), findsOneWidget, reason: 'reading again');
    });

    for (final width in [411.0, 320.0]) {
      testWidgets('its options fit a split screen $width wide', (tester) async {
        final reader = await _open(tester, screen: Size(width, 420));
        reader.controller.setDrawing(true);
        reader.penOptions.value = true;
        await tester.pumpAndSettle();
        for (final option in ['Pen colour: Orange', 'Line width: Bold']) {
          final rect = tester.getRect(find.byTooltip(option));
          expect(rect.left, greaterThanOrEqualTo(0));
          expect(rect.right, lessThanOrEqualTo(width));
        }
      });
    }
  });

  group('a selected mark', () {
    testWidgets('is recoloured, commented and deleted', (tester) async {
      final reader = await _open(tester);
      reader.controller.select(7);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Colour'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Colour: Green'));
      await tester.pumpAndSettle();
      expect(reader.tapped.single, startsWith('colour '));
      expect(find.byTooltip('Colour: Green'), findsNothing);
      reader.tapped.clear();

      for (final name in ['Comment', 'Delete', 'Done']) {
        await tester.tap(find.text(name));
      }
      expect(reader.tapped, ['comment', 'delete', 'done']);
    });
  });

  group('the matches', () {
    Future<List<String>> show(
      WidgetTester tester,
      SearchStatus status, {
      int? page,
    }) async {
      final tapped = <String>[];
      final reader = await _open(
        tester,
        searchDock: (dock) =>
            _matches(status, dock: dock, page: page, onTap: tapped.add),
      );
      reader.controller.setSearchOpen(true);
      await tester.pumpAndSettle();
      return tapped;
    }

    testWidgets('nothing before a search', (tester) async {
      await show(tester, const SearchIdle());
      expect(find.text('Next'), findsNothing);
    });

    testWidgets('where the match is, with Previous and Next', (tester) async {
      final tapped = await show(tester, const SearchMatches(3, 12), page: 9);
      expect(find.text('3 of 12'), findsOneWidget);
      expect(find.text('on page 9'), findsOneWidget);
      await tester.tap(find.text('Previous'));
      await tester.tap(find.text('Next'));
      expect(tapped, ['previous', 'next']);
    });

    testWidgets('no stepping with one match or none', (tester) async {
      final one = await show(tester, const SearchMatches(1, 1), page: 9);
      await tester.tap(find.text('Next'), warnIfMissed: false);
      expect(one, isEmpty);
      final none = await show(tester, const SearchNoMatches());
      await tester.tap(find.text('Next'), warnIfMissed: false);
      expect(none, isEmpty);
    });
  });

  group('from one dock to another', () {
    double pill(WidgetTester tester) => tester
        .getSize(
          find.descendant(
            of: find.byType(TurningDock),
            matching: find.byWidgetPredicate(
              (w) => w is Material && w.shape is StadiumBorder,
            ),
          ),
        )
        .width;
    OutlinedBorder button(WidgetTester tester) =>
        tester
                .widget<Material>(
                  find.descendant(
                    of: find.byType(MainButton),
                    matching: find.byType(Material),
                  ),
                )
                .shape!
            as OutlinedBorder;

    testWidgets('it stays one dock, which grows or shrinks to its tools', (
      tester,
    ) async {
      final reader = await _open(tester);
      final dock = tester.state(find.byType(TurningDock));
      final reading = pill(tester);
      final square = button(tester);
      reader.controller.setDrawing(true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 20));
      final between = pill(tester);
      expect(tester.state(find.byType(TurningDock)), same(dock));
      expect(find.text('Note'), findsOneWidget, reason: 'on its way out');
      expect(find.text('Eraser'), findsOneWidget);
      final clip = find.ancestor(
        of: find.text('Note'),
        matching: find.byType(ClipRect),
      );
      expect(tester.getSize(clip).width, lessThan(between));
      await tester.pumpAndSettle();
      final drawing = pill(tester);
      expect(drawing, isNot(closeTo(reading, 1)));
      expect(
        between,
        inExclusiveRange(
          math.min(reading, drawing),
          math.max(reading, drawing),
        ),
      );
      expect(find.text('Note'), findsNothing);
      expect(button(tester), isNot(square), reason: 'Done is round');

      reader.controller.setDrawing(false);
      await tester.pumpAndSettle();
      expect(pill(tester), reading);
      expect(tester.state(find.byType(TurningDock)), same(dock));
    });

    testWidgets("tools on their way out can't be tapped or read out", (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final reader = await _open(tester);
      reader.controller.setDrawing(true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 20));
      await tester.tap(find.text('Note'), warnIfMissed: false);
      expect(reader.tapped, isEmpty);
      expect(find.semantics.byLabel('Note'), findsNothing);
      expect(find.semantics.byLabel('Eraser'), findsOne);
      await tester.pumpAndSettle();
      semantics.dispose();
    });

    testWidgets('back and forth quickly ends with the right tools', (
      tester,
    ) async {
      final reader = await _open(tester);
      for (final drawing in [true, false, true, false]) {
        reader.controller.setDrawing(drawing);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 30));
      }
      await tester.pumpAndSettle();
      expect(find.text('Note'), findsOneWidget);
      expect(find.text('Eraser'), findsNothing);
      await tester.tap(find.text('Note'));
      expect(reader.tapped, ['note']);
    });

    testWidgets('opening a search slides the dock away', (tester) async {
      final reader = await _open(
        tester,
        searchDock: (dock) => _matches(const SearchIdle(), dock: dock),
      );
      double top() => tester.getTopLeft(find.text('Note')).dy;
      final before = top();
      reader.controller.setSearchOpen(true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(top(), greaterThan(before));
      await tester.tap(find.text('Note'), warnIfMissed: false);
      expect(reader.tapped, isEmpty);
      await tester.pumpAndSettle();
      expect(find.text('Note'), findsNothing);

      reader.controller.setSearchOpen(false);
      await tester.pumpAndSettle();
      expect(top(), before);
    });

    testWidgets('at once when the phone asks for less motion', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      final reader = await _open(
        tester,
        searchDock: (dock) => _matches(const SearchIdle(), dock: dock),
      );
      reader.controller.setDrawing(true);
      await tester.pump();
      final width = pill(tester);
      await tester.pump(const Duration(milliseconds: 1));
      expect(find.text('Note'), findsNothing);
      await tester.pumpAndSettle();
      expect(pill(tester), width);

      reader.controller.setDrawing(false);
      reader.controller.setSearchOpen(true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1));
      expect(find.byType(DockTool), findsNothing);
      await tester.pumpAndSettle();
    });

    for (final (width, scale) in [(320.0, 2.0), (411.0, 1.0), (914.0, 1.0)]) {
      testWidgets('fits all the way on $width dp at ${scale}x text', (
        tester,
      ) async {
        final reader = await _open(
          tester,
          screen: Size(width, 700),
          textScale: scale,
          searchDock: (dock) =>
              _matches(const SearchMatches(3, 12), dock: dock, page: 9),
        );
        for (final change in [
          () => reader.controller.setDrawing(true),
          () => reader.controller.setDrawing(false),
          () => reader.controller.select(7),
          () => reader.controller.select(null),
          () => reader.controller.setSearchOpen(true),
          () => reader.controller.setSearchOpen(false),
        ]) {
          change();
          for (var i = 0; i < 12; i++) {
            await tester.pump(const Duration(milliseconds: 20));
            expect(tester.takeException(), isNull);
          }
          await tester.pumpAndSettle();
        }
      });
    }
  });

  group('selected text', () {
    Future<List<String>> show(
      WidgetTester tester, {
      bool hasSelection = true,
      bool allowsCopying = true,
      Offset start = const Offset(60, 500),
      Offset end = const Offset(200, 530),
      Size screen = _phone,
    }) async {
      await _open(tester, screen: screen);
      final ran = <String>[];
      Navigator.of(tester.element(find.byType(ReaderBottomBar))).push(
        MaterialPageRoute<void>(
          builder: (_) => Material(
            child: ReaderSelectionMenu(
              document: _document,
              start: start,
              end: end,
              dock: SelectionDock(
                hasSelection: hasSelection,
                allowsCopying: allowsCopying,
                onSelectAll: () => ran.add('select all'),
                onCopy: () => ran.add('copy'),
                onShare: () => ran.add('share'),
                onMark: (kind, {comment = false}) =>
                    ran.add(comment ? 'comment' : kind.name),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return ran;
    }

    testWidgets('each tool runs its command, two of them behind More', (
      tester,
    ) async {
      final ran = await show(tester);
      for (final name in [
        'Copy',
        'Highlight',
        'Underline',
        'Strike',
        'Comment',
      ]) {
        await tester.tap(find.text(name));
      }
      for (final name in ['Share', 'Select all']) {
        await tester.tap(find.text('More'));
        await tester.pumpAndSettle();
        await tester.tap(find.text(name));
        await tester.pumpAndSettle();
      }
      expect(ran, [
        'copy',
        'highlight',
        'underline',
        'strikeout',
        'comment',
        'share',
        'select all',
      ]);
    });

    testWidgets('no Copy or Share when the PDF forbids copying', (
      tester,
    ) async {
      await show(tester, allowsCopying: false);
      expect(find.text('Highlight'), findsOneWidget);
      expect(find.text('Copy'), findsNothing);
      expect(find.text('More'), findsNothing);
      expect(find.text('Select all'), findsOneWidget);
    });

    testWidgets('only Select all when nothing is selected', (tester) async {
      await show(tester, hasSelection: false);
      expect(find.text('Select all'), findsOneWidget);
      expect(find.text('Highlight'), findsNothing);
    });

    testWidgets('sits above the text', (tester) async {
      await show(tester);
      expect(tester.getRect(find.text('Highlight')).bottom, lessThan(500));
      expect(tester.getRect(find.text('Highlight')).top, greaterThan(400));
    });

    testWidgets('sits over the text on a tablet', (tester) async {
      await show(
        tester,
        start: const Offset(900, 500),
        end: const Offset(1000, 530),
        screen: const Size(1280, 800),
      );
      final copy = tester.getCenter(find.text('Copy')).dx;
      final more = tester.getCenter(find.text('More')).dx;
      expect((copy + more) / 2, closeTo(950, 30));
    });

    testWidgets('sits below text near the top', (tester) async {
      await show(
        tester,
        start: const Offset(60, 100),
        end: const Offset(200, 130),
      );
      expect(tester.getRect(find.text('Highlight')).top, greaterThan(130));
    });
  });

  group('Contents', () {
    final outline = [
      _node('Introduction', 1),
      _node('Birds', 10, [_node('Herons', 12), _node('Owls', 30)]),
      _node('No page', null),
      _node('Index', 100),
    ];

    test('the section being read', () {
      List<String> at(int page) => [
        for (final node in outlinePathTo(outline, page)) node.title,
      ];
      expect(at(1), ['Introduction']);
      expect(at(9), ['Introduction']);
      expect(at(10), ['Birds']);
      expect(at(29), ['Birds', 'Herons']);
      expect(at(120), ['Index']);
      expect(outlinePathTo([_node('Later', 5)], 2), isEmpty);
    });

    testWidgets('marks it, or the closed one it is in', (tester) async {
      await _open(tester);
      showContentsSheet(
        tester.element(find.byType(ReaderBottomBar)),
        document: _document,
        outline: Future.value(outline),
        opened: Set.identity(),
        currentPage: 31,
      );
      await tester.pumpAndSettle();
      Finder marked(String title) => find.ancestor(
        of: find.text(title),
        matching: find.byWidgetPredicate((w) => w is ListTile && w.selected),
      );
      const line = "You're on page 31, 68 pages left";
      expect(find.text('field-guide'), findsWidgets, reason: 'the heading');
      expect(marked('Birds'), findsNothing);
      expect(marked('Owls'), findsOneWidget);
      expect(find.text(line), findsOneWidget);

      await tester.tap(find.byTooltip('Hide sections'));
      await tester.pumpAndSettle();
      expect(marked('Birds'), findsOneWidget);
      expect(find.text(line), findsOneWidget);

      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.text('Birds'), findsNothing);
    });
  });

  group('the menu', () {
    testWidgets('tools are tiles, each closing the menu and running', (
      tester,
    ) async {
      final reader = await _open(tester);
      for (final (name, ran) in [
        ('Sign', 'sign'),
        ('Fill in form', 'fill in'),
        ('Print', 'print'),
        ('Page as image', 'image'),
      ]) {
        await tester.tap(find.byTooltip('More options'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text(name));
        await tester.pumpAndSettle();
        await tester.tap(find.text(name));
        await tester.pumpAndSettle();
        expect(find.byType(ReaderMenuSheet), findsNothing);
        expect(reader.tapped, [ran]);
        reader.tapped.clear();
      }
    });

    testWidgets('no star for a PDF not in the library', (tester) async {
      await _open(tester);
      await tester.tap(find.byTooltip('More options'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Document info'), findsOneWidget);
      expect(find.byTooltip('Add to favourites'), findsNothing);
    });

    testWidgets('a star for a PDF in the library', (tester) async {
      await _open(tester, recent: [_row]);
      await tester.tap(find.byTooltip('More options'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Add to favourites'), findsOneWidget);
    });
  });

  // The accessibility test can't reach the reader, so check its bars here.
  final states = <String, Future<void> Function(WidgetTester, _Reader)>{
    'reading': (_, _) async {},
    'page colours': (tester, _) async {
      await tester.tap(find.text('Colour'));
    },
    'drawing': (_, reader) async {
      reader.controller.setDrawing(true);
      reader.penOptions.value = true;
    },
    'a selected mark': (_, reader) async => reader.controller.select(7),
    'searching': (_, reader) async => reader.controller.setSearchOpen(true),
  };
  for (final MapEntry(key: name, value: show) in states.entries) {
    group('$name, usable:', () {
      for (final theme in ['light', 'dark']) {
        testWidgets('labels, 48 dp targets, contrast: $theme', (tester) async {
          final semantics = tester.ensureSemantics();
          final reader = await _open(
            tester,
            theme: theme,
            searchDock: (dock) =>
                _matches(dock: dock, const SearchMatches(3, 12), page: 9),
          );
          await show(tester, reader);
          await tester.pumpAndSettle();
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          await expectLater(tester, meetsGuideline(textContrastGuideline));
          semantics.dispose();
        });
      }
      for (final screen in const [Size(320, 640), _phone, Size(914, 411)]) {
        testWidgets('fits at 200% text on ${screen.width.round()} wide', (
          tester,
        ) async {
          final reader = await _open(
            tester,
            screen: screen,
            textScale: 2,
            searchDock: (dock) => _matches(
              dock: dock,
              const SearchMatches(987, 1000, more: true),
              page: 120,
            ),
          );
          await show(tester, reader);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        });
      }
    });
  }
}
