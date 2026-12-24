import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:pagewick/app/theme/app_theme.dart';
import 'package:pagewick/app/theme/page_colour.dart';
import 'package:pagewick/app/theme/tokens.dart';
import 'package:pagewick/core/storage/database.dart';
import 'package:pagewick/core/storage/tables.dart';
import 'package:pagewick/features/annotations/annotation_history.dart';
import 'package:pagewick/features/annotations/annotation_list.dart';
import 'package:pagewick/features/annotations/annotations_repository.dart';
import 'package:pagewick/features/annotations/ink.dart';
import 'package:pagewick/features/annotations/ink_input.dart';
import 'package:pagewick/features/annotations/pen.dart';
import 'package:pagewick/features/reader/draw_tools.dart';
import 'package:pagewick/l10n/app_localizations.dart';

/// A US Letter page (612 × 792 points).
class _Page extends Fake implements PdfPage {
  _Page([this.pageNumber = 1]);

  @override
  final int pageNumber;

  @override
  PdfPageRotation get rotation => PdfPageRotation.none;

  @override
  double get width => 612;

  @override
  double get height => 792;
}

/// A viewer showing page 1 at its own size from the top left, and page 2
/// below it with a gap; moved only through [goTo].
class _Viewer extends Fake implements PdfViewerController {
  final pagesShown = [_Page(1), _Page(2)];
  final rects = const [
    Rect.fromLTWH(0, 0, 612, 792),
    Rect.fromLTWH(0, 800, 612, 792),
  ];
  Matrix4 matrix = Matrix4.identity();
  final moves = <Matrix4>[];

  @override
  bool get isReady => true;

  @override
  Matrix4 get value => matrix;

  @override
  double get currentZoom => matrix.getMaxScaleOnAxis();

  @override
  double get minScale => 0.5;

  @override
  double get maxScale => 8;

  @override
  PdfPageLayout get layout =>
      PdfPageLayout(pageLayouts: rects, documentSize: const Size(612, 1592));

  @override
  Offset localToDocument(Offset local) =>
      MatrixUtils.transformPoint(Matrix4.inverted(matrix), local);

  @override
  PdfPageHitTestResult? getPdfPageHitTestResult(
    Offset offset, {
    required bool useDocumentLayoutCoordinates,
  }) {
    for (var i = 0; i < rects.length; i++) {
      if (!rects[i].contains(offset)) continue;
      final inPage = offset - rects[i].topLeft;
      return PdfPageHitTestResult(
        page: pagesShown[i],
        offset: PdfPoint(inPage.dx, 792 - inPage.dy),
      );
    }
    return null;
  }

  @override
  Future<void> goTo(
    Matrix4? destination, {
    Duration duration = const Duration(milliseconds: 200),
  }) async {
    matrix = destination!;
    moves.add(destination);
  }
}

Annotation _ink(int id, int page, String geometry) => Annotation(
  id: id,
  hash: 'a',
  page: page,
  kind: AnnotationKind.ink,
  color: PenColour.blue.color.toARGB32(),
  geometry: geometry,
  createdAt: DateTime(2026),
  updatedAt: DateTime(2026),
);

/// Records what a painter draws.
class _Canvas extends Fake implements Canvas {
  final paths = <Paint>[];
  final dots = <(Offset, double)>[];

  @override
  void drawPath(Path path, Paint paint) => paths.add(paint);

  @override
  void drawCircle(Offset c, double radius, Paint paint) =>
      dots.add((c, radius));
}

void main() {
  setUpAll(() => initializeDateFormatting('en'));

  group('a stroke', () {
    test('is saved to a hundredth of a point and read back', () {
      final saved = encodeInk(3, const [
        PdfPoint(10.123, 20),
        PdfPoint(30, 40.456),
      ]);
      expect(saved, '{"w":3,"p":[10.12,20,30,40.46]}');
      final shape = decodeInk(saved)!;
      expect(shape.width, 3);
      expect(shape.points, const [PdfPoint(10.12, 20), PdfPoint(30, 40.46)]);
    });

    test('that cannot be read is left out', () {
      for (final bad in [
        'nonsense',
        '[1,2]',
        '{"w":0,"p":[1,2]}',
        '{"w":2,"p":[1]}',
        '{"w":2,"p":[1,2,3]}',
        '{"w":2,"p":[1,"x"]}',
      ]) {
        expect(decodeInk(bad), isNull, reason: bad);
      }
      final byPage = inkByPage([
        _ink(1, 3, '{"w":2,"p":[1,2,3,4]}'),
        _ink(2, 3, 'nonsense'),
      ]);
      expect(byPage[3]!.map((s) => s.id), [1]);
    });

    test('covers its points and half its width around them', () {
      expect(
        inkBounds(const InkShape(4, [PdfPoint(10, 20), PdfPoint(30, 50)])),
        const PdfRect(8, 52, 32, 18),
      );
    });

    test('is simplified where it runs straight, and keeps its corners', () {
      final straight = [for (var x = 0; x <= 10; x++) PdfPoint(x * 1.0, 0)];
      expect(simplifyStroke(straight, 0.25), const [
        PdfPoint(0, 0),
        PdfPoint(10, 0),
      ]);
      final corner = [
        for (var x = 0; x <= 5; x++) PdfPoint(x * 1.0, 0),
        for (var y = 1; y <= 5; y++) PdfPoint(5, y * 1.0),
      ];
      expect(simplifyStroke(corner, 0.25), const [
        PdfPoint(0, 0),
        PdfPoint(5, 0),
        PdfPoint(5, 5),
      ]);
      const two = [PdfPoint(0, 0), PdfPoint(1, 1)];
      expect(simplifyStroke(two, 0.25), two);
    });

    test('is touched by the eraser near its line, not beyond', () {
      const stroke = InkStroke(
        color: Colors.black,
        width: 2,
        points: [PdfPoint(0, 0), PdfPoint(100, 0)],
      );
      expect(strokeTouches(stroke, const PdfPoint(50, 10), 9.5), isTrue);
      expect(strokeTouches(stroke, const PdfPoint(50, 11), 9.5), isFalse);
      expect(strokeTouches(stroke, const PdfPoint(-5, 0), 4.5), isTrue);
      const dot = InkStroke(
        color: Colors.black,
        width: 2,
        points: [PdfPoint(5, 5)],
      );
      expect(strokeTouches(dot, const PdfPoint(8, 5), 2), isTrue);
    });

    test('is drawn as if printed: through the page colour, scaled with it', () {
      final canvas = _Canvas();
      paintInk(
        canvas,
        const Rect.fromLTWH(0, 0, 306, 396), // the page at half size
        _Page(),
        [
          InkStroke(
            color: PenColour.black.color,
            width: 4,
            points: const [PdfPoint(0, 0), PdfPoint(10, 10), PdfPoint(20, 0)],
          ),
          const InkStroke(
            color: Colors.red,
            width: 4,
            points: [PdfPoint(100, 792)],
          ),
        ],
        pageColour: PageColour.night,
      );
      final line = canvas.paths.single;
      expect(
        line.color.toARGB32(),
        PageColour.night.apply(PenColour.black.color).toARGB32(),
      );
      expect(line.strokeWidth, 2);
      // A tap is a dot where it was: the top of the page, 50 points in.
      expect(canvas.dots.single, (const Offset(50, 0), 1.0));
    });
  });

  test('a page of strokes is one Drawing in the list and the export', () {
    final entries = annotationEntries([
      _ink(4, 2, '{"w":2,"p":[100,700,120,690]}'),
      _ink(3, 2, '{"w":2,"p":[300,200,320,210]}'),
      _ink(5, 3, '{"w":2,"p":[1,2,3,4]}'),
    ]);
    expect(entries.map((e) => (e.page, e.id)), [(2, 3), (3, 5)]);
    expect(entries.first.area, const PdfRect(99, 701, 321, 199));
    final text = exportAnnotations(
      entries,
      documentName: 'a.pdf',
      at: DateTime(2026, 12, 6),
      l10n: lookupAppLocalizations(const Locale('en')),
      markdown: false,
    );
    expect(text, contains('Page 2\n- Drawing\n'));
  });

  test('strokes are saved, and the eraser deletes several at once', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final repository = AnnotationsRepository(db);
    final at = DateTime(2026, 12, 6);
    final ids = [
      for (var i = 0; i < 3; i++)
        await repository.addInk(
          'a',
          page: 1,
          width: 3,
          points: [PdfPoint(i * 10.0, 5)],
          color: PenColour.red.color.toARGB32(),
          at: at,
        ),
    ];
    final rows = await repository.watch('a').first;
    expect(rows.map((r) => r.kind), everyElement(AnnotationKind.ink));
    expect(decodeInk(rows[1].geometry)!.points, const [PdfPoint(10, 5)]);

    await repository.deleteAll([ids[0], ids[2]]);
    expect((await repository.watch('a').first).map((r) => r.id), [ids[1]]);
  });

  test('choosing a colour or width picks the pen up again', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final pen = container.read(penProvider.notifier)..setTool(PenTool.eraser);
    pen.setColour(PenColour.red);
    expect(container.read(penProvider).tool, PenTool.pen);
    pen
      ..setTool(PenTool.eraser)
      ..setWidth(PenWidth.bold);
    expect(container.read(penProvider).tool, PenTool.pen);
    expect(container.read(penProvider).width, PenWidth.bold);
  });

  group('drawing on the page', () {
    late _Viewer viewer;
    late List<(int, InkStroke?)> drawing;
    late List<(int, InkStroke)> drawn;
    late List<(int, PdfPoint, double)> erased;

    /// How each eraser sweep ended: kept or not.
    late List<bool> sweeps;

    Future<void> pump(WidgetTester tester, {Pen pen = const Pen()}) async {
      viewer = _Viewer();
      drawing = [];
      drawn = [];
      erased = [];
      sweeps = [];
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: InkInputLayer(
            controller: ValueNotifier(viewer),
            pen: pen,
            onDrawing: (page, stroke) => drawing.add((page, stroke)),
            onDrawn: (page, stroke) => drawn.add((page, stroke)),
            onErase: (page, point, radius) => erased.add((page, point, radius)),
            onEraseEnd: ({required keep}) => sweeps.add(keep),
            onTouch: () {},
          ),
        ),
      );
    }

    testWidgets('one finger draws a line in PDF points on its page', (
      tester,
    ) async {
      await pump(
        tester,
        pen: const Pen(colour: PenColour.blue, width: PenWidth.bold),
      );
      final finger = await tester.startGesture(const Offset(100, 100));
      await finger.moveTo(const Offset(150, 100));
      await finger.moveTo(const Offset(150.5, 100)); // too small a step
      await finger.moveTo(const Offset(150, 150));
      await finger.up();

      final (page, stroke) = drawn.single;
      expect(page, 1);
      expect(stroke.color, PenColour.blue.color);
      expect(stroke.width, PenWidth.bold.points);
      expect(stroke.points, const [
        PdfPoint(100, 692),
        PdfPoint(150, 692),
        PdfPoint(150, 642),
      ]);
      expect(drawing.last.$2!.points.length, 3, reason: 'shown as it grows');
    });

    testWidgets('a line running off its page stops at the edge', (
      tester,
    ) async {
      await pump(tester);
      viewer.matrix = Matrix4.diagonal3Values(0.5, 0.5, 1); // fits the screen
      final finger = await tester.startGesture(const Offset(300, 390));
      await finger.moveTo(const Offset(325, 450)); // over the gap, onto page 2
      await finger.up();
      expect(drawn.single.$1, 1);
      expect(drawn.single.$2.points.last, const PdfPoint(612, 0));
    });

    testWidgets('a touch between pages draws nothing', (tester) async {
      await pump(tester);
      final finger = await tester.startGesture(const Offset(100, 796));
      await finger.moveTo(const Offset(200, 796));
      await finger.up();
      expect(drawn, isEmpty);
    });

    testWidgets('a second finger drops the stroke; two fingers zoom', (
      tester,
    ) async {
      await pump(tester);
      final a = await tester.startGesture(const Offset(100, 100));
      final b = await tester.startGesture(const Offset(200, 100), pointer: 2);
      expect(drawing.last, (1, null));

      // Spread to twice the distance around the same middle.
      await a.moveTo(const Offset(50, 100));
      await b.moveTo(const Offset(250, 100));
      expect(viewer.currentZoom, closeTo(2, 1e-9));
      // The middle stays where it was.
      expect(
        MatrixUtils.transformPoint(viewer.matrix, const Offset(150, 100)),
        const Offset(150, 100),
      );
      await b.up();
      // The finger left over doesn't start drawing.
      await a.moveTo(const Offset(80, 140));
      await a.up();
      expect(drawn, isEmpty);
    });

    testWidgets('two fingers moving together scroll', (tester) async {
      await pump(tester);
      final a = await tester.startGesture(const Offset(100, 300));
      final b = await tester.startGesture(const Offset(200, 300), pointer: 2);
      await a.moveTo(const Offset(100, 200));
      await b.moveTo(const Offset(200, 200));
      expect(viewer.currentZoom, 1);
      expect(viewer.localToDocument(const Offset(100, 200)).dy, 300);
      await a.up();
      await b.up();
    });

    testWidgets('the eraser reaches the same distance on screen at any zoom', (
      tester,
    ) async {
      await pump(tester, pen: const Pen(tool: PenTool.eraser));
      viewer.matrix = Matrix4.diagonal3Values(2, 2, 1);
      final finger = await tester.startGesture(const Offset(200, 200));
      await finger.moveTo(const Offset(200, 1640)); // page 2, at 2×
      await finger.up();
      expect(drawn, isEmpty);
      final [first, second] = erased;
      expect(first, (
        1,
        const PdfPoint(100, 692),
        InkInputLayer.eraserRadius / 2,
      ));
      expect(second.$1, 2, reason: 'the eraser crosses pages');
      expect(sweeps, [true], reason: 'kept when the finger lifts');
    });

    testWidgets('a second finger takes back what the eraser touched', (
      tester,
    ) async {
      await pump(tester, pen: const Pen(tool: PenTool.eraser));
      final a = await tester.startGesture(const Offset(100, 100));
      expect(erased, hasLength(1), reason: 'touched at once, shown as gone');
      expect(sweeps, isEmpty, reason: 'but nothing is final yet');

      final b = await tester.startGesture(const Offset(200, 100), pointer: 2);
      expect(sweeps, [false], reason: 'it was the start of a pinch');
      await a.moveTo(const Offset(50, 100));
      await b.moveTo(const Offset(250, 100));
      await b.up();
      await a.up();
      expect(sweeps, [false]);
      expect(erased, hasLength(1), reason: 'the pinch erases nothing');
    });

    testWidgets('a cancelled sweep is taken back', (tester) async {
      await pump(tester, pen: const Pen(tool: PenTool.eraser));
      final finger = await tester.startGesture(const Offset(100, 100));
      await finger.cancel();
      expect(sweeps, [false]);
    });

    testWidgets('a stroke keeps the tool it started with', (tester) async {
      Widget layer(Pen pen) => Directionality(
        textDirection: TextDirection.ltr,
        child: InkInputLayer(
          controller: ValueNotifier(viewer),
          pen: pen,
          onDrawing: (page, stroke) => drawing.add((page, stroke)),
          onDrawn: (page, stroke) => drawn.add((page, stroke)),
          onErase: (page, point, radius) => erased.add((page, point, radius)),
          onEraseEnd: ({required keep}) => sweeps.add(keep),
          onTouch: () {},
        ),
      );
      await pump(tester);
      final finger = await tester.startGesture(const Offset(100, 100));
      await finger.moveTo(const Offset(150, 100));
      // Eraser chosen with the other hand, part-way through the line.
      await tester.pumpWidget(layer(const Pen(tool: PenTool.eraser)));
      await finger.moveTo(const Offset(200, 100));
      await finger.up();
      expect(erased, isEmpty);
      expect(sweeps, isEmpty);
      expect(drawn.single.$2.points, hasLength(3), reason: 'still drawing');

      // And the other way round.
      final second = await tester.startGesture(const Offset(100, 300));
      await tester.pumpWidget(layer(const Pen()));
      await second.moveTo(const Offset(200, 300));
      await second.up();
      expect(drawn, hasLength(1), reason: 'the eraser drew nothing');
      expect(erased, hasLength(2));
      expect(sweeps, [true]);
    });

    testWidgets('the pen never ends a sweep', (tester) async {
      await pump(tester);
      final finger = await tester.startGesture(const Offset(100, 100));
      await finger.moveTo(const Offset(150, 100));
      await finger.up();
      expect(sweeps, isEmpty);
    });
  });

  group('the drawing tools', () {
    // Never opened: these tests only look at the buttons.
    late AnnotationHistory history;
    setUp(() {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      history = AnnotationHistory(AnnotationsRepository(db));
    });

    Future<void> pump(
      WidgetTester tester, {
      AppStyle style = AppStyle.blotter,
      Brightness brightness = Brightness.light,
    }) => tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: buildTheme(style, brightness),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Builder(
            builder: (context) {
              final decor = PageWickDecor.of(context);
              return Scaffold(
                bottomNavigationBar: Material(
                  color: decor.barBackground,
                  child: IconButtonTheme(
                    data: IconButtonThemeData(
                      style: IconButton.styleFrom(foregroundColor: decor.onBar),
                    ),
                    child: SizedBox(
                      // A dock is as tall as it needs.
                      height: decor.floatingBars ? null : 56,
                      child: DrawTools(
                        optionsOpen: ValueNotifier(false),
                        history: history,
                        onUndo: () {},
                        onRedo: () {},
                        onDone: () {},
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );

    testWidgets('a colour is chosen from its menu', (tester) async {
      await pump(tester);
      await tester.tap(find.byTooltip('Pen colour: Black'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Red'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Pen colour: Red'), findsOneWidget);

      await tester.tap(find.byTooltip('Eraser'));
      await tester.pump();
      await tester.tap(find.byTooltip('Line width: Medium'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bold'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Line width: Bold'), findsOneWidget);
      final context = tester.element(find.byType(DrawTools));
      final pen = ProviderScope.containerOf(context).read(penProvider);
      expect(pen.tool, PenTool.pen, reason: 'choosing a width picks it up');
    });

    for (final width in [240.0, 320.0]) {
      testWidgets('fits a screen $width wide', (tester) async {
        tester.view.physicalSize = Size(width, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await pump(tester);
        expect(tester.takeException(), isNull);
        // Done is always there; the rest slides.
        expect(find.byTooltip('Done drawing').hitTestable(), findsOneWidget);
        await tester.scrollUntilVisible(
          find.byTooltip('Redo'),
          48,
          scrollable: find.byType(Scrollable),
        );
        expect(find.byTooltip('Redo').hitTestable(), findsOneWidget);
      });
    }

    for (final style in AppStyle.values) {
      for (final brightness in Brightness.values) {
        testWidgets('usable: ${style.name} ${brightness.name}', (tester) async {
          final semantics = tester.ensureSemantics();
          await pump(tester, style: style, brightness: brightness);
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          semantics.dispose();
        });
      }
    }
  });
}
