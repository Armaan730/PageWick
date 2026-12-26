import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pagewick/app/parts/joined_buttons.dart';
import 'package:pagewick/core/pdf/pdf_service.dart';
import 'package:pagewick/core/storage/database.dart';
import 'package:pagewick/core/storage/tables.dart';
import 'package:pagewick/features/annotations/annotation_history.dart';
import 'package:pagewick/features/annotations/annotations_repository.dart';
import 'package:pagewick/features/earlier_versions/earlier_versions_screen.dart';
import 'package:pagewick/features/ocr/ocr_repository.dart';
import 'package:pagewick/features/opening/open_document.dart';
import 'package:pagewick/features/reader/reader_controller.dart';
import 'package:pagewick/features/reader/reader_menu.dart';
import 'package:pagewick/features/settings/reading_defaults_provider.dart';
import 'package:pdfrx/pdfrx.dart' show PdfPoint;

import '../helpers.dart';

const _portrait = Size(411, 914);
const _landscape = Size(914, 411);

OpenedDocument _document({bool scanned = false}) => OpenedDocument(
  hash: 'guide',
  path: '/storage/emulated/0/Download/field-guide.pdf',
  displayName: 'field-guide.pdf',
  pdf: OpenedPdf(
    FakePdfDocument(pageCount: 12),
    pageCount: 12,
    isEncrypted: false,
    hasTextLayer: !scanned,
  ),
);

final _highlight = Annotation(
  id: 1,
  hash: 'guide',
  page: 1,
  kind: AnnotationKind.highlight,
  color: 0xFFFFD54F,
  geometry: '[]',
  createdAt: DateTime(2026),
  updatedAt: DateTime(2026),
);

/// Opens the menu for [document]; the returned list collects the names of
/// the commands it ran.
Future<List<String>> _open(
  WidgetTester tester, {
  OpenedDocument? document,
  Size size = _portrait,
  bool annotated = false,
  bool earlierVersions = false,
  bool canRecognise = false,
  int recognisedPages = 0,
  Set<int> typedPages = const {},
  AnnotationHistory? history,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  await pumpApp(
    tester,
    ocr: FakeOcr(available: canRecognise),
    pdf: FakePdfService()..pagesWithText = typedPages,
    overrides: [
      annotationsProvider.overrideWith(
        (ref, hash) => Stream.value([if (annotated) _highlight]),
      ),
      hasEarlierVersionsProvider.overrideWith(
        (ref, path) async => earlierVersions,
      ),
      recognisedPageCountProvider.overrideWith(
        (ref, hash) => Stream.value(recognisedPages),
      ),
      recognisedTextCountProvider.overrideWith(
        (ref, hash) => Stream.value(recognisedPages),
      ),
    ],
  );
  final ran = <String>[];
  VoidCallback log(String name) =>
      () => ran.add(name);
  showReaderMenu(
    tester.element(find.byType(Scaffold).first),
    document: document ?? _document(),
    history: history ?? await _emptyHistory(tester),
    actions: ReaderMenuActions(
      onUndo: log('undo'),
      onRedo: log('redo'),
      onShowInfo: log('info'),
      onRecogniseText: log('recognise'),
      onFillIn: () {},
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
    ),
  );
  await tester.pumpAndSettle();
  return ran;
}

/// A history with nothing in it, and its database, both closed afterwards.
Future<AnnotationHistory> _emptyHistory(WidgetTester tester) async {
  final db = AppDatabase(NativeDatabase.memory());
  final history = AnnotationHistory(AnnotationsRepository(db));
  addTearDown(() async {
    history.dispose();
    await db.close();
  });
  return history;
}

final _sheet = find.byType(ReaderMenuSheet);

Finder _inSheet(String text) =>
    find.descendant(of: _sheet, matching: find.text(text));

void main() {
  ProviderContainer container(WidgetTester tester) =>
      ProviderScope.containerOf(tester.element(_sheet));

  testWidgets('a plain PDF has only the items that always apply', (
    tester,
  ) async {
    await _open(tester);
    for (final label in [
      'field-guide.pdf',
      'Page 1 of 12',
      'View',
      'Pages',
      'Sign',
      'Organise pages',
      'Extract or split',
      'Combine PDFs',
      'Share and save',
      'Share PDF',
      'Compress PDF',
      'Print',
      'Page as image',
    ]) {
      expect(_inSheet(label), findsOneWidget, reason: label);
    }
    for (final label in [
      'Recognise text',
      'Earlier versions',
      'Copy with annotations',
      'Searchable copy',
      'Two pages side by side',
    ]) {
      expect(_inSheet(label), findsNothing, reason: label);
    }
    expect(_inSheet('Undo'), findsNothing);
    expect(_inSheet('Redo'), findsNothing);
  });

  testWidgets('the rest appear when they apply, and nearly fit a phone', (
    tester,
  ) async {
    await _open(
      tester,
      document: _document(scanned: true),
      annotated: true,
      earlierVersions: true,
      canRecognise: true,
      recognisedPages: 3,
    );
    for (final label in [
      'Recognise text',
      'Earlier versions',
      'Copy with annotations',
      'Searchable copy',
    ]) {
      expect(_inSheet(label), findsOneWidget, reason: label);
    }
    final scroll = tester.state<ScrollableState>(
      find.descendant(of: _sheet, matching: find.byType(Scrollable)),
    );
    // With every row there (only while a scanned PDF is part recognised)
    // it scrolls, but by less than a row.
    expect(scroll.position.maxScrollExtent, lessThan(48));
  });

  testWidgets('a PDF with text is offered recognition on a page without any', (
    tester,
  ) async {
    await _open(tester, canRecognise: true, typedPages: {2, 3});
    expect(_inSheet('Recognise text'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());

    await _open(tester, canRecognise: true, typedPages: {1});
    expect(_inSheet('Recognise text'), findsNothing);
  });

  testWidgets('a command closes the sheet and runs once', (tester) async {
    for (final (label, name) in [
      ('Sign', 'sign'),
      ('Organise pages', 'organise'),
      ('Extract or split', 'extract'),
      ('Combine PDFs', 'combine'),
      ('Earlier versions', 'earlier'),
      ('Recognise text', 'recognise'),
      ('Share PDF', 'share'),
      ('Compress PDF', 'compress'),
      ('Print', 'print'),
      ('Page as image', 'image'),
      ('Copy with annotations', 'annotated'),
      ('Searchable copy', 'searchable'),
    ]) {
      final ran = await _open(
        tester,
        document: _document(scanned: true),
        annotated: true,
        earlierVersions: true,
        canRecognise: true,
        recognisedPages: 3,
      );
      await tester.tap(_inSheet(label));
      await tester.pumpAndSettle();
      expect(_sheet, findsNothing, reason: label);
      expect(ran, [name]);
      await tester.pumpWidget(const SizedBox()); // a fresh app each time
    }
  });

  testWidgets('Document info is in the header', (tester) async {
    final ran = await _open(tester);
    await tester.tap(find.byTooltip('Document info'));
    await tester.pumpAndSettle();
    expect(_sheet, findsNothing);
    expect(ran, ['info']);
  });

  testWidgets('Undo is there once something changed, and runs', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    final notes = AnnotationsRepository(db);
    final history = AnnotationHistory(notes);
    await tester.runAsync(
      () => history.add(
        () async => [
          await notes.addNote(
            'guide',
            page: 1,
            point: const PdfPoint(1, 1),
            text: 'a',
            color: 0xFFFFD54F,
            at: DateTime(2026),
          ),
        ],
      ),
    );
    final ran = await _open(tester, history: history);
    final redo = tester.widget<ButtonStyleButton>(
      find.ancestor(
        of: _inSheet('Redo'),
        matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
      ),
    );
    expect(redo.onPressed, isNull); // nothing undone yet
    await tester.tap(_inSheet('Undo'));
    await tester.pumpAndSettle();
    expect(_sheet, findsNothing);
    expect(ran, ['undo']);
    await tester.runAsync(() async {
      history.dispose();
      await db.close();
    });
  });

  testWidgets('view choices change the pages and leave the sheet open', (
    tester,
  ) async {
    final document = _document();
    final ran = await _open(tester, document: document);
    ReaderState state() => container(tester).read(readerProvider(document));
    expect(state().mode, ScrollMode.continuous);
    expect(state().fit, ReaderFit.width);

    await tester.tap(_inSheet('Fit page'));
    await tester.pumpAndSettle();
    expect(state().fit, ReaderFit.page);

    await tester.tap(_inSheet('Fit width'));
    await tester.tap(find.byTooltip('Rotate view'));
    await tester.tap(find.byTooltip('Rotate view'));
    await tester.pumpAndSettle();
    expect(state().fit, ReaderFit.width);
    expect(state().rotationTurns, 2);

    // One page at a time always shows the whole page: the fit can't change,
    // and comes back with Scroll.
    await tester.tap(_inSheet('One page'));
    await tester.pumpAndSettle();
    expect(state().mode, ScrollMode.paged);
    final fit = tester.widget<JoinedButtons<ReaderFit>>(
      find.byType(JoinedButtons<ReaderFit>),
    );
    expect(fit.chosen, ReaderFit.page);
    expect(fit.onChosen, isNull);

    await tester.tap(_inSheet('Scroll'));
    await tester.pumpAndSettle();
    expect(state().mode, ScrollMode.continuous);
    expect(state().effectiveFit, ReaderFit.width);

    expect(_sheet, findsOneWidget);
    expect(ran, isEmpty);
  });

  testWidgets('sideways, two pages can be switched from the sheet', (
    tester,
  ) async {
    await _open(tester, size: _landscape);
    final before = container(tester).read(twoPagesProvider);
    final row = _inSheet('Two pages side by side');
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(container(tester).read(twoPagesProvider), !before);
    expect(_sheet, findsOneWidget);
  });

  testWidgets('a swipe down closes it and runs nothing', (tester) async {
    final ran = await _open(tester);
    await tester.fling(_inSheet('field-guide.pdf'), const Offset(0, 400), 1500);
    await tester.pumpAndSettle();
    expect(_sheet, findsNothing);
    expect(ran, isEmpty);
  });
}
