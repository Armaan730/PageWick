import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pagewick/app/parts/floating_dock.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:pagewick/app/theme/app_theme.dart';
import 'package:pagewick/app/theme/tokens.dart';
import 'package:pagewick/core/storage/database.dart';
import 'package:pagewick/core/storage/tables.dart';
import 'package:pagewick/features/annotations/annotation_geometry.dart';
import 'package:pagewick/features/annotations/annotation_history.dart';
import 'package:pagewick/features/annotations/annotation_list.dart';
import 'package:pagewick/features/annotations/annotations_panel.dart';
import 'package:pagewick/features/annotations/annotations_repository.dart';
import 'package:pagewick/features/annotations/ink.dart';
import 'package:pagewick/features/annotations/mark_colours.dart';
import 'package:pagewick/features/annotations/notes.dart';
import 'package:pagewick/features/annotations/pen.dart';
import 'package:pagewick/features/annotations/selection.dart';
import 'package:pagewick/features/annotations/text_marks.dart';
import 'package:pagewick/core/pdf/pdf_service.dart';
import 'package:pagewick/features/opening/open_document.dart';
import 'package:pagewick/features/reader/draw_tools.dart';
import 'package:pagewick/features/reader/reader_bars.dart';
import 'package:pagewick/features/reader/reader_controller.dart';
import 'package:pagewick/features/reader/reader_menu.dart';
import 'package:pagewick/l10n/app_localizations.dart';

import '../helpers.dart';

const _hash = 'book';
final _at = DateTime(2026, 12, 6);
const _yellow = 0xFFFFDD55;
const _lightGreen = 0xFF9BE07A;

Annotation _row(
  int id,
  AnnotationKind kind, {
  int page = 1,
  int color = _yellow,
  String? geometry,
  String? note,
}) => Annotation(
  id: id,
  hash: _hash,
  page: page,
  kind: kind,
  color: color,
  geometry:
      geometry ??
      (kind == AnnotationKind.ink
          ? encodeInk(3, const [PdfPoint(100, 500), PdfPoint(200, 500)])
          : encodeLines(const [TextLine(PdfRect(72, 700, 300, 688))])),
  quote: kind == AnnotationKind.ink ? null : 'Marked',
  note: note,
  createdAt: _at,
  updatedAt: _at,
);

void main() {
  group('undo and redo', () {
    late AnnotationsRepository repository;
    late AnnotationHistory history;

    setUp(() {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      repository = AnnotationsRepository(db);
      history = AnnotationHistory(repository);
      addTearDown(history.dispose);
    });

    Future<int> addNote(String text) async => (await history.add(
      () async => [
        await repository.addNote(
          _hash,
          page: 1,
          point: const PdfPoint(10, 10),
          text: text,
          color: 0xFFFFD54F,
          at: _at,
        ),
      ],
    )).single;

    Future<List<Annotation>> all() => repository.watch(_hash).first;

    test(
      'an added one goes on undo and comes back, same id, on redo',
      () async {
        final id = await addNote('First');
        expect(history.canUndo, isTrue);
        expect(history.canRedo, isFalse);

        expect(await history.undo(), isNotNull);
        expect(await all(), isEmpty);
        expect(history.canRedo, isTrue);

        expect(await history.redo(), isNotNull);
        final [back] = await all();
        expect(back.id, id);
        expect(back.note, 'First');
      },
    );

    test('a change goes back to exactly how it was', () async {
      final id = await addNote('First');
      await history.change([
        id,
      ], () => repository.setNote(id, 'Second', at: _at));
      await history.change([
        id,
      ], () => repository.setColor([id], _lightGreen, at: _at));
      await history.undo();
      expect((await all()).single.color, 0xFFFFD54F);
      await history.undo();
      expect((await all()).single.note, 'First');
      await history.redo();
      await history.redo();
      final now = (await all()).single;
      expect((now.note, now.color), ('Second', _lightGreen));
    });

    test('a deleted one comes back whole', () async {
      final id = await addNote('Keep me');
      final before = (await all()).single;
      await history.change([id], () => repository.delete(id));
      expect(await all(), isEmpty);
      await history.undo();
      expect((await all()).single, before);
    });

    test('one eraser sweep undoes in one go', () async {
      final a = await addNote('a');
      final b = await addNote('b');
      await history.change([a, b], () => repository.deleteAll([a, b]));
      expect(await all(), isEmpty);
      await history.undo();
      expect((await all()).map((r) => r.id), unorderedEquals([a, b]));
    });

    test('a change that touched no rows is not one to undo', () async {
      final id = await addNote('a');
      await history.undo();
      expect(history.canRedo, isTrue);

      // Marked text with no boxes: addTextMark saves no rows.
      final ids = await history.add(
        () => repository.addTextMark(
          _hash,
          kind: AnnotationKind.highlight,
          color: _yellow,
          pieces: const [MarkedText(page: 1, lines: [])],
          at: _at,
        ),
      );
      expect(ids, isEmpty);
      // A change to a row that's gone.
      await history.change([id], () => repository.delete(id));

      expect(history.canUndo, isFalse);
      expect(history.canRedo, isTrue, reason: 'redo is kept');
    });

    test('a new change ends what can be redone', () async {
      await addNote('a');
      await history.undo();
      expect(history.canRedo, isTrue);
      await addNote('b');
      expect(history.canRedo, isFalse);
      expect(await history.redo(), isNull);
    });

    test('keeps only the newest changes', () async {
      final short = AnnotationHistory(repository, limit: 2);
      addTearDown(short.dispose);
      for (final text in ['a', 'b', 'c']) {
        await short.add(
          () async => [
            await repository.addNote(
              _hash,
              page: 1,
              point: const PdfPoint(1, 1),
              text: text,
              color: 0xFFFFD54F,
              at: _at,
            ),
          ],
        );
      }
      await short.undo();
      await short.undo();
      expect(await short.undo(), isNull);
      expect((await all()).single.note, 'a');
    });

    test('a change still saves after the reader has closed', () async {
      final short = AnnotationHistory(repository);
      var notified = 0;
      short.addListener(() => notified++);
      // Queued while the reader is open, finished after it closed.
      final saving = short.add(
        () async => [
          await repository.addNote(
            _hash,
            page: 1,
            point: const PdfPoint(1, 1),
            text: 'Kept',
            color: 0xFFFFD54F,
            at: _at,
          ),
        ],
      );
      short.dispose();
      await saving;
      expect((await all()).single.note, 'Kept');
      expect(notified, 0, reason: 'nobody to tell');
      expect(await short.undo(), isNull, reason: 'nothing undone after close');
      expect(await all(), hasLength(1));
    });

    test('changes run in order, even when not awaited', () async {
      final id = await addNote('First');
      final changes = [
        history.change([id], () => repository.setNote(id, 'Second', at: _at)),
        history.undo(),
      ];
      await Future.wait(changes);
      expect((await all()).single.note, 'First');
    });

    group('Cancel', () {
      final undone = <AnnotationChange>[];
      setUp(undone.clear);

      test('takes back what the edit changed, and nothing older', () async {
        final old = await addNote('Old');
        history.startEdit();
        expect(history.edited, isFalse);
        await addNote('New');
        await history.change([old], () => repository.delete(old));
        expect(history.edited, isTrue);

        await history.undoEdit(undone.add);
        expect((await all()).single.note, 'Old');
        expect(undone, hasLength(2));
        expect(undone.first.before.single.id, old, reason: 'newest first');
        expect(history.edited, isFalse);
        expect(history.canUndo, isTrue, reason: 'the old one still can be');
      });

      test('has nothing to ask about once it was all undone', () async {
        await addNote('Old');
        history.startEdit();
        await addNote('New');
        await history.undo();
        expect(history.edited, isFalse);
        await history.undoEdit(undone.add);
        expect(undone, isEmpty);
        expect((await all()).single.note, 'Old');
      });

      test('leaves an older change that Undo and Redo went over', () async {
        await addNote('Old');
        history.startEdit();
        await history.undo();
        await history.redo();
        expect(history.edited, isFalse);
        await history.undoEdit(undone.add);
        expect((await all()).single.note, 'Old');
      });

      test('waits for a stroke that is still being saved', () async {
        history.startEdit();
        final saving = addNote('New');
        expect(history.edited, isTrue);
        await history.undoEdit(undone.add);
        await saving;
        expect(await all(), isEmpty);
      });

      test(
        'a change still saving belongs to the edit it was made in',
        () async {
          final saving = addNote('Before');
          history.startEdit();
          await saving;
          expect(history.edited, isFalse);
          await history.undoEdit(undone.add);
          expect((await all()).single.note, 'Before');
        },
      );

      test('can be made again with Redo', () async {
        history.startEdit();
        await addNote('a');
        await addNote('b');
        await history.undoEdit(undone.add);
        await history.redo();
        await history.redo();
        expect((await all()).map((r) => r.note), unorderedEquals(['a', 'b']));
      });
    });
  });

  group('the top bar', () {
    final document = OpenedDocument(
      hash: _hash,
      path: '/storage/emulated/0/Download/Book.pdf',
      displayName: 'Book.pdf',
      pdf: OpenedPdf(
        FakePdfDocument(pageCount: 3),
        pageCount: 3,
        isEncrypted: false,
        hasTextLayer: true,
      ),
    );

    Future<({ReaderController reader, List<String> tapped})> pump(
      WidgetTester tester,
    ) async {
      final db = AppDatabase(NativeDatabase.memory());
      final history = AnnotationHistory(AnnotationsRepository(db));
      addTearDown(() async {
        history.dispose();
        await db.close();
      });
      final tapped = <String>[];
      void nothing() {}
      await pumpApp(tester);
      final context = tester.element(find.byType(Scaffold).first);
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => Scaffold(
            body: Stack(
              children: [
                // As the reader places it: no height given.
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: ReaderTopBar(
                    document: document,
                    onOpenSearch: nothing,
                    onCloseSearch: nothing,
                    onCancelEdit: () => tapped.add('cancel'),
                    history: history,
                    menuActions: ReaderMenuActions(
                      onUndo: nothing,
                      onRedo: nothing,
                      onShowInfo: nothing,
                      onRecogniseText: nothing,
                      onFillIn: nothing,
                      onSign: nothing,
                      onOrganise: nothing,
                      onExtract: nothing,
                      onCombine: nothing,
                      onEarlierVersions: nothing,
                      onShare: nothing,
                      onCompress: nothing,
                      onPrint: nothing,
                      onSavePageImage: nothing,
                      onSaveAnnotated: nothing,
                      onSaveSearchable: nothing,
                    ),
                    searchBar: const TextField(key: Key('search')),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(
        tester.element(find.byType(ReaderTopBar)),
      );
      return (
        reader: container.read(readerProvider(document).notifier),
        tapped: tapped,
      );
    }

    testWidgets('has a ✕ to cancel while drawing', (tester) async {
      final (:reader, :tapped) = await pump(tester);
      final height = tester.getSize(find.byType(ReaderTopBar)).height;
      expect(find.byTooltip('Search'), findsOneWidget);
      expect(find.byTooltip('Cancel drawing'), findsNothing);

      reader.setDrawing(true);
      await tester.pumpAndSettle();
      expect(find.textContaining('Draw on page'), findsOneWidget);
      expect(find.byTooltip('Search'), findsNothing);
      expect(
        tester.getSize(find.byType(ReaderTopBar)).height,
        height,
        reason: 'the pages must not move',
      );
      await tester.tap(find.byTooltip('Cancel drawing'));
      expect(tapped, ['cancel']);

      reader.setDrawing(false);
      await tester.pumpAndSettle();
      expect(find.byTooltip('Cancel drawing'), findsNothing);
      expect(find.byTooltip('Search'), findsOneWidget);
    });

    testWidgets('has a ✕ to cancel while a mark is selected', (tester) async {
      final (:reader, :tapped) = await pump(tester);
      reader.select(7);
      await tester.pumpAndSettle();
      expect(find.text('Edit annotation'), findsOneWidget);
      await tester.tap(find.byTooltip('Cancel changes'));
      expect(tapped, ['cancel']);
    });

    testWidgets('keeps a search that was open', (tester) async {
      final (:reader, tapped: _) = await pump(tester);
      reader.setSearchOpen(true);
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('search')), 'heron');

      reader.setDrawing(true);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('search')), findsNothing);
      expect(tester.testTextInput.isVisible, isFalse, reason: 'no keyboard');

      reader.setDrawing(false);
      await tester.pumpAndSettle();
      expect(find.text('heron'), findsOneWidget);
    });
  });

  group('tapping a mark', () {
    final highlight = TextMark(
      id: 1,
      kind: AnnotationKind.highlight,
      color: const Color(_yellow),
      lines: const [
        TextLine(PdfRect(72, 700, 300, 688)),
        TextLine(PdfRect(72, 686, 200, 674)),
      ],
    );
    final stroke = InkStroke(
      id: 2,
      color: PenColour.red.color,
      width: 4,
      points: const [PdfPoint(100, 694), PdfPoint(250, 694)],
    );

    test('finds a stroke before the highlight under it', () {
      expect(
        annotationAt(
          const PdfPoint(150, 694),
          marks: [highlight],
          strokes: [stroke],
          reach: 2,
        ),
        2,
      );
    });

    test('reaches a little past the marked text, no further', () {
      int? at(PdfPoint p) =>
          annotationAt(p, marks: [highlight], strokes: const [], reach: 6);
      expect(at(const PdfPoint(150, 680)), 1);
      expect(at(const PdfPoint(305, 695)), 1, reason: 'within reach');
      expect(at(const PdfPoint(315, 695)), isNull);
      expect(at(const PdfPoint(150, 600)), isNull);
    });

    test('a stroke reaches half its width plus the reach, no further', () {
      // The red stroke is 4 wide along y = 694: 2 for its edge, 2 of reach.
      int? at(PdfPoint p) =>
          annotationAt(p, marks: const [], strokes: [stroke], reach: 2);
      expect(at(const PdfPoint(150, 698)), 2);
      expect(at(const PdfPoint(150, 699)), isNull);
    });

    test('the newest of two overlapping strokes wins', () {
      final newer = InkStroke(
        id: 3,
        color: PenColour.blue.color,
        width: 4,
        points: const [PdfPoint(150, 600), PdfPoint(150, 800)],
      );
      expect(
        annotationAt(
          const PdfPoint(150, 694),
          marks: const [],
          strokes: [stroke, newer],
          reach: 2,
        ),
        3,
      );
    });

    test('the outline goes round every line, or the whole stroke', () {
      expect(
        selectionBounds(1, marks: [highlight], strokes: [stroke]),
        const PdfRect(72, 700, 300, 674),
      );
      expect(
        selectionBounds(2, marks: [highlight], strokes: [stroke]),
        const PdfRect(98, 696, 252, 692),
      );
      expect(selectionBounds(9, marks: [highlight], strokes: []), isNull);
    });
  });

  group('the selection tools', () {
    Future<({List<Color> coloured, List<int> commented, List<int> deleted})>
    pump(WidgetTester tester, Annotation row) async {
      final coloured = <Color>[];
      final commented = <int>[];
      final deleted = <int>[];
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            annotationsProvider.overrideWith(
              (ref, hash) => Stream.value([row]),
            ),
          ],
          child: MaterialApp(
            theme: buildTheme(AppStyle.expressive, Brightness.light),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: Scaffold(
              bottomNavigationBar: SelectionTools(
                documentHash: _hash,
                id: row.id,
                onColour: (_, colour) => coloured.add(colour),
                onComment: (row) => commented.add(row.id),
                onDelete: (row) => deleted.add(row.id),
                onDone: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      return (coloured: coloured, commented: commented, deleted: deleted);
    }

    testWidgets('a highlight is recoloured from the highlight colours', (
      tester,
    ) async {
      final calls = await pump(tester, _row(1, AnnotationKind.highlight));
      await pumpUntilFound(tester, find.text('Highlight'));
      await tester.tap(find.text('Colour'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Colour: Pink'), findsOneWidget);
      await tester.tap(find.byTooltip('Colour: Green'));
      await tester.pumpAndSettle();
      expect(calls.coloured.single.toARGB32(), _lightGreen);
    });

    testWidgets('marked text can have a comment; it can be deleted', (
      tester,
    ) async {
      final calls = await pump(tester, _row(4, AnnotationKind.underline));
      await pumpUntilFound(tester, find.text('Comment'));
      expect(find.byIcon(Icons.add_comment_outlined), findsOneWidget);
      await tester.tap(find.text('Comment'));
      await tester.tap(find.text('Delete'));
      expect(calls.commented, [4]);
      expect(calls.deleted, [4]);
    });

    testWidgets('an existing comment is edited', (tester) async {
      await pump(tester, _row(1, AnnotationKind.highlight, note: 'Why?'));
      await pumpUntilFound(tester, find.byIcon(Icons.comment_outlined));
    });

    testWidgets('a stroke has the pen colours and no comment', (tester) async {
      await pump(
        tester,
        _row(2, AnnotationKind.ink, color: PenColour.red.color.toARGB32()),
      );
      await pumpUntilFound(tester, find.text('Colour'));
      expect(find.text('Comment'), findsNothing);
      await tester.tap(find.text('Colour'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Colour: Red'), findsOneWidget);
      expect(find.byTooltip('Colour: Black'), findsOneWidget);
    });

    testWidgets('a colour not on the list is named and kept on it', (
      tester,
    ) async {
      await pump(tester, _row(1, AnnotationKind.highlight, color: 0xFF123456));
      await pumpUntilFound(tester, find.text('Colour'));
      await tester.tap(find.text('Colour'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Colour: Other colour'), findsOneWidget);
    });
  });

  testWidgets('Undo and Redo light up when there is something to take back', (
    tester,
  ) async {
    final db = AppDatabase(NativeDatabase.memory());
    final history = AnnotationHistory(AnnotationsRepository(db));
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: buildTheme(AppStyle.expressive, Brightness.light),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Scaffold(
            body: DrawTools(
              history: history,
              optionsOpen: ValueNotifier(false),
              onUndo: () {},
              onRedo: () {},
              onDone: () {},
            ),
          ),
        ),
      ),
    );
    DockTool button(String label) =>
        tester.widget<DockTool>(find.widgetWithText(DockTool, label));
    expect(button('Undo').onPressed, isNull);
    expect(button('Redo').onPressed, isNull);

    await tester.runAsync(
      () => history.add(
        () async => [
          await AnnotationsRepository(db).addNote(
            _hash,
            page: 1,
            point: const PdfPoint(1, 1),
            text: 'a',
            color: 0xFFFFD54F,
            at: _at,
          ),
        ],
      ),
    );
    await tester.pump();
    expect(button('Undo').onPressed, isNotNull);

    await tester.runAsync(history.undo);
    await tester.pump();
    expect(button('Undo').onPressed, isNull);
    expect(button('Redo').onPressed, isNotNull);
    await tester.runAsync(() async {
      history.dispose();
      await db.close();
    });
  });

  group('the colour filter', () {
    Future<List<List<AnnotationEntry>>> pump(
      WidgetTester tester,
      List<Annotation> rows,
    ) async {
      final exported = <List<AnnotationEntry>>[];
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            annotationsProvider.overrideWith((ref, hash) => Stream.value(rows)),
          ],
          child: MaterialApp(
            theme: buildTheme(AppStyle.expressive, Brightness.light),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: Scaffold(
              body: AnnotationsList(
                documentHash: _hash,
                onSelect: (_) {},
                onExport: (_, entries) => exported.add(entries),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      return exported;
    }

    testWidgets('shows one colour, by name, across kinds', (tester) async {
      final exported = await pump(tester, [
        _row(1, AnnotationKind.highlight),
        _row(2, AnnotationKind.highlight, color: _lightGreen),
        _row(3, AnnotationKind.ink, color: PenColour.green.color.toARGB32()),
      ]);
      await pumpUntilFound(tester, find.widgetWithText(ChoiceChip, 'Green'));
      expect(find.widgetWithText(ChoiceChip, 'Yellow'), findsOneWidget);

      await tester.tap(find.widgetWithText(ChoiceChip, 'Green'));
      await tester.pump();
      await tester.tap(find.text('Export'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Share as text'));
      await tester.pumpAndSettle();
      expect(exported.single.map((e) => e.id), unorderedEquals([2, 3]));

      // Tapping it again shows them all.
      await tester.tap(find.widgetWithText(ChoiceChip, 'Green'));
      await tester.pump();
      expect(find.text('“Marked”'), findsNWidgets(2));
    });

    testWidgets('isn\'t there when everything is one colour', (tester) async {
      await pump(tester, [
        _row(1, AnnotationKind.highlight),
        _row(2, AnnotationKind.highlight, page: 2),
      ]);
      await pumpUntilFound(tester, find.text('Page 2'));
      expect(find.widgetWithText(ChoiceChip, 'Yellow'), findsNothing);
    });

    testWidgets('leaves out notes, whose colour is always the same', (
      tester,
    ) async {
      final note = defaultNoteColor.toARGB32();
      final rows = [
        _row(1, AnnotationKind.highlight),
        _row(
          2,
          AnnotationKind.note,
          color: note,
          geometry: encodePoint(const PdfPoint(10, 10)),
          note: 'A thought',
        ),
      ];
      // A note isn't a second colour.
      await pump(tester, rows);
      await pumpUntilFound(tester, find.text('A thought'));
      expect(find.widgetWithText(ChoiceChip, 'Yellow'), findsNothing);
      expect(find.widgetWithText(ChoiceChip, 'Other colour'), findsNothing);

      // With two colours there are chips, for those two only.
      await tester.pumpWidget(const SizedBox());
      await pump(tester, [
        ...rows,
        _row(3, AnnotationKind.highlight, color: _lightGreen),
      ]);
      await pumpUntilFound(tester, find.widgetWithText(ChoiceChip, 'Green'));
      expect(find.widgetWithText(ChoiceChip, 'Yellow'), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, 'Other colour'), findsNothing);
      expect(find.text('A thought'), findsOneWidget);

      await tester.tap(find.widgetWithText(ChoiceChip, 'Green'));
      await tester.pump();
      expect(find.text('A thought'), findsNothing);
    });

    test('drawings of different colours are listed apart', () {
      final entries = annotationEntries([
        _row(1, AnnotationKind.ink, color: PenColour.red.color.toARGB32()),
        _row(2, AnnotationKind.ink, color: PenColour.blue.color.toARGB32()),
        _row(3, AnnotationKind.ink, color: PenColour.red.color.toARGB32()),
      ]);
      expect(entries.map((e) => e.id), unorderedEquals([1, 2]));
    });
  });

  test('every colour has a name', () {
    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(colourName(l10n, const Color(_yellow)), 'Yellow');
    expect(colourName(l10n, PenColour.blue.color), 'Blue');
    expect(colourName(l10n, const Color(0xFF123456)), 'Other colour');
    expect(coloursFor(AnnotationKind.note), isEmpty);
  });
}
