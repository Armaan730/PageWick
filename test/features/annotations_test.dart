import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:pagewick/app/theme/page_colour.dart';
import 'package:pagewick/core/storage/database.dart';
import 'package:pagewick/core/storage/tables.dart';
import 'package:pagewick/features/annotations/annotation_geometry.dart';
import 'package:pagewick/features/annotations/annotations_repository.dart';
import 'package:pagewick/features/annotations/pen.dart';
import 'package:pagewick/features/annotations/text_marks.dart';
import 'package:pagewick/features/library/library_repository.dart';

/// A US Letter page (612 × 792 points), turned by [rotation].
class _Page extends Fake implements PdfPage {
  _Page([this.rotation = PdfPageRotation.none]);

  @override
  final PdfPageRotation rotation;

  bool get _sideways => rotation.index.isOdd;

  @override
  double get width => _sideways ? 792 : 612;

  @override
  double get height => _sideways ? 612 : 792;
}

/// Records what is drawn, instead of drawing it.
class _Canvas extends Fake implements Canvas {
  final rects = <(Rect, Paint)>[];

  @override
  void drawRect(Rect rect, Paint paint) => rects.add((rect, paint));
}

/// A word box on a line of 12-point text whose bottom is at [y].
PdfRect _word(double left, double right, {double y = 700}) =>
    PdfRect(left, y + 12, right, y);

double _contrast(Color a, Color b) {
  final (la, lb) = (a.computeLuminance(), b.computeLuminance());
  final (hi, lo) = la > lb ? (la, lb) : (lb, la);
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  group('mergeLineRects', () {
    test('words on a line become one box', () {
      final lines = mergeLineRects([
        _word(150, 200),
        _word(72, 110),
        _word(114, 146),
      ]);
      expect(lines, [const PdfRect(72, 712, 200, 700)]);
    });

    test('each line keeps its own box, top line first', () {
      final lines = mergeLineRects([
        _word(72, 300, y: 686),
        _word(72, 300, y: 700),
      ]);
      expect(lines.map((l) => l.bottom), [700, 686]);
    });

    test('a little height difference is still the same line', () {
      final lines = mergeLineRects([
        _word(72, 110),
        const PdfRect(114, 714, 140, 699), // a taller word
      ]);
      expect(lines, hasLength(1));
    });

    test('two columns on the same line stay apart', () {
      final lines = mergeLineRects([
        _word(72, 290),
        _word(322, 540), // across a 32-point gutter
      ]);
      expect(lines, hasLength(2));
    });

    test('empty boxes are dropped', () {
      expect(mergeLineRects([const PdfRect(72, 700, 72, 700)]), isEmpty);
      expect(mergeLineRects([]), isEmpty);
    });
  });

  group('geometry', () {
    test('boxes come back as saved, to a hundredth of a point', () {
      const boxes = [
        TextLine(PdfRect(72, 712.123, 200.5, 700)),
        TextLine(PdfRect(1, 2, 3, 0)),
      ];
      final saved = encodeLines(boxes);
      expect(saved, '[[72,712.12,200.5,700],[1,2,3,0]]');
      expect(decodeLines(saved), const [
        TextLine(PdfRect(72, 712.12, 200.5, 700)),
        TextLine(PdfRect(1, 2, 3, 0)),
      ]);
    });

    test('text turned on the page keeps which way it reads', () {
      const lines = [TextLine(PdfRect(130, 200, 142, 100), 1)];
      final saved = encodeLines(lines);
      expect(saved, '[[130,200,142,100,1]]');
      expect(decodeLines(saved), lines);
    });

    test('a line can be turned upright and back', () {
      const box = PdfRect(130, 200, 142, 100);
      for (var turns = 0; turns < 4; turns++) {
        const reason = 'the same box again';
        final upright = TextLine(box, turns).upright;
        expect(upright.width, turns.isEven ? 12 : 100);
        expect(TextLine.fromUpright(upright, turns).box, box, reason: reason);
      }
    });

    test('a damaged value gives no boxes rather than an error', () {
      expect(decodeLines('not json'), isEmpty);
      expect(decodeLines('{"a": 1}'), isEmpty);
      expect(decodeLines('[[1, 2, 3]]'), isEmpty);
      expect(decodeLines('[[1, 2, 3, "x"]]'), isEmpty);
    });
  });

  group('painting', () {
    TextMark mark(
      AnnotationKind kind, [
      PdfRect line = const PdfRect(72, 712, 200, 700),
    ]) => TextMark(
      id: 1,
      kind: kind,
      color: defaultMarkColor(kind),
      lines: [TextLine(line)],
    );

    // The page drawn at its own size, 10 points from the top left.
    const pageRect = Rect.fromLTWH(10, 10, 612, 792);

    test('a highlight covers its line and multiplies with the page', () {
      final canvas = _Canvas();
      paintTextMarks(canvas, pageRect, _Page(), [
        mark(AnnotationKind.highlight),
      ], pageColour: PageColour.normal);
      final (rect, paint) = canvas.rects.single;
      // PDF y counts up from the bottom; the screen counts down from the top.
      expect(rect, const Rect.fromLTRB(82, 10 + 80, 210, 10 + 92));
      expect(paint.blendMode, BlendMode.multiply);
    });

    test('on a Night page a highlight is see-through instead', () {
      final canvas = _Canvas();
      paintTextMarks(canvas, pageRect, _Page(), [
        mark(AnnotationKind.highlight),
      ], pageColour: PageColour.night);
      final (_, paint) = canvas.rects.single;
      expect(paint.blendMode, BlendMode.srcOver);
      expect(paint.color.a, closeTo(0.45, 0.01));
    });

    test(
      'underline at the bottom of the line, strikethrough in the middle',
      () {
        const line = TextLine(PdfRect(72, 712, 200, 700));
        final under = underlineOf(line);
        final strike = strikeoutOf(line);
        expect(under.bottom, line.box.bottom);
        expect(under.height, closeTo(0.84, 0.01)); // 7% of 12 points
        expect((strike.top + strike.bottom) / 2, closeTo(706, 0.001));
        // Capped for tall letters.
        expect(underlineOf(const TextLine(PdfRect(0, 100, 10, 0))).height, 3);
      },
    );

    test('a black line shows on every page colour', () {
      for (final pageColour in PageColour.values) {
        final canvas = _Canvas();
        for (final kind in [
          AnnotationKind.underline,
          AnnotationKind.strikeout,
        ]) {
          paintTextMarks(canvas, pageRect, _Page(), [
            TextMark(
              id: 1,
              kind: kind,
              color: PenColour.black.color,
              lines: const [TextLine(PdfRect(72, 712, 200, 700))],
            ),
          ], pageColour: pageColour);
        }
        final paper = pageColour.apply(Colors.white);
        for (final (_, paint) in canvas.rects) {
          expect(
            _contrast(paint.color, paper),
            greaterThan(4.5),
            reason: pageColour.name,
          );
        }
      }
    });

    test('marks stay on their text when the view is rotated', () {
      // Turned a quarter clockwise, the page is 792 wide and 612 tall, and a
      // line near the top of the page runs downwards along its right side.
      final canvas = _Canvas();
      paintTextMarks(
        canvas,
        const Rect.fromLTWH(0, 0, 792, 612),
        _Page(PdfPageRotation.clockwise90),
        [mark(AnnotationKind.highlight), mark(AnnotationKind.underline)],
        pageColour: PageColour.normal,
      );
      final highlight = canvas.rects[0].$1;
      final underline = canvas.rects[1].$1;
      expect(highlight, const Rect.fromLTRB(700, 72, 712, 200));
      // Under sideways text is to its left, and as long as the line.
      expect(underline.height, highlight.height);
      expect(underline.left, closeTo(700, 0.001));
      expect(underline.width, lessThan(1));
    });

    test('only text marks are grouped by page', () {
      Annotation row(int id, int page, AnnotationKind kind) => Annotation(
        id: id,
        hash: 'a',
        page: page,
        kind: kind,
        color: 0xFFFFDD55,
        geometry: '[[72,712,200,700]]',
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
      );
      final byPage = textMarksByPage([
        row(1, 3, AnnotationKind.highlight),
        row(2, 3, AnnotationKind.strikeout),
        row(3, 5, AnnotationKind.note),
      ]);
      expect(byPage.keys, [3]);
      expect(byPage[3]!.map((m) => m.id), [1, 2]);
      expect(byPage[3]!.first.lines, const [
        TextLine(PdfRect(72, 712, 200, 700)),
      ]);
    });
  });

  group('repository', () {
    late AppDatabase db;
    late AnnotationsRepository annotations;
    late LibraryRepository library;
    final at = DateTime(2026, 12, 6, 10);

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      annotations = AnnotationsRepository(db);
      library = LibraryRepository(db);
    });
    tearDown(() => db.close());

    Future<void> open(String hash, {String? path, int pageCount = 10}) =>
        library.recordOpened(
          hash: hash,
          path: path ?? '/$hash.pdf',
          sourceKind: SourceKind.path,
          displayName: '$hash.pdf',
          sizeBytes: 1,
          mtime: DateTime(2026),
          pageCount: pageCount,
          hasTextLayer: true,
          isEncrypted: false,
          openedAt: at,
        );

    Future<void> highlight(String hash, List<int> pages, {String? quote}) =>
        annotations.addTextMark(
          hash,
          kind: AnnotationKind.highlight,
          color: 0xFFFFDD55,
          pieces: [
            for (final page in pages)
              MarkedText(
                page: page,
                lines: [TextLine(_word(72, 200))],
                quote: quote,
              ),
          ],
          at: at,
        );

    test('a mark over two pages is a row on each, in page order', () async {
      await open('a');
      await highlight('a', [5, 4], quote: '  the end of a sentence\n');

      final rows = await annotations.watch('a').first;
      expect(rows.map((r) => r.page), [4, 5]);
      expect(rows.first.quote, 'the end of a sentence');
      expect(rows.first.kind, AnnotationKind.highlight);
      expect(decodeLines(rows.first.geometry), [TextLine(_word(72, 200))]);
      expect(rows.first.createdAt, at);
    });

    test('pages with nothing marked and empty text are skipped', () async {
      await open('a');
      await annotations.addTextMark(
        'a',
        kind: AnnotationKind.underline,
        color: 0xFF1E6FD9,
        pieces: const [
          MarkedText(page: 1, lines: []),
          MarkedText(
            page: 2,
            lines: [TextLine(PdfRect(1, 2, 3, 0))],
            quote: '   ',
          ),
        ],
        at: at,
      );
      final rows = await annotations.watch('a').first;
      expect(rows.map((r) => r.page), [2]);
      expect(rows.single.quote, isNull);
    });

    test('updates show at once and deleting removes one mark', () async {
      await open('a');
      final seen = annotations.watch('a').map((rows) => rows.length);
      final counts = <int>[];
      final listening = seen.listen(counts.add);
      await highlight('a', [1, 2]);
      await pumpEventQueue();
      final first = (await annotations.watch('a').first).first;
      await annotations.delete(first.id);
      await pumpEventQueue();
      await listening.cancel();
      expect(counts, [0, 2, 1]);
    });

    test('move to the new row when the file at a path changes', () async {
      await open('v1'); // 10 pages
      await highlight('v1', [3, 10]);

      // Edited elsewhere: a new hash at the same path, two pages fewer.
      await open('v2', path: '/v1.pdf', pageCount: 8);

      expect((await annotations.watch('v2').first).map((r) => r.page), [3]);
      expect(await annotations.watch('v1').first, isEmpty);
    });

    test('go with their document', () async {
      await open('a');
      await open('b');
      await highlight('a', [1]);
      await highlight('b', [1]);

      await library.forgetPath('/a.pdf');

      expect(await annotations.watch('a').first, isEmpty);
      expect(await annotations.watch('b').first, hasLength(1));
    });
  });
}
