import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pagewick/app/windows_icons.dart';
import 'package:pagewick/core/pdf/pdf_service.dart';
import 'package:pagewick/core/storage/database.dart';
import 'package:pagewick/core/storage/settings_store.dart';
import 'package:pagewick/core/storage/tables.dart';
import 'package:pagewick/features/annotations/annotation_history.dart';
import 'package:pagewick/features/annotations/annotations_repository.dart';
import 'package:pagewick/features/annotations/pen.dart';
import 'package:pagewick/features/ocr/ocr_repository.dart';
import 'package:pagewick/features/opening/open_document.dart';
import 'package:pagewick/features/reader/reader_controller.dart';
import 'package:pagewick/features/reader/reader_menu.dart';
import 'package:pagewick/features/reader/selection_menu.dart';
import 'package:pagewick/features/reader/windows_panels.dart';
import 'package:pagewick/features/reader/windows_reader.dart';
import 'package:pagewick/features/reader/windows_toolbar.dart';
import 'package:pagewick/features/search/search_status.dart';
import 'package:pagewick/features/sign/signing.dart';
import 'package:pagewick/features/sign/stamps.dart';
import 'package:pdfrx/pdfrx.dart' show PdfDest, PdfDestCommand, PdfOutlineNode;

import '../helpers.dart';

/// The reader in the Windows app. The viewer needs a real PDF, so what's
/// round the pages is shown round an empty box.

final _document = OpenedDocument(
  hash: 'guide',
  path: '/pc/Books/field-guide.pdf',
  displayName: 'field-guide.pdf',
  pdf: OpenedPdf(
    FakePdfDocument(pageCount: 120),
    pageCount: 120,
    isEncrypted: false,
    hasTextLayer: true,
  ),
);

Annotation _mark(
  int id,
  AnnotationKind kind, {
  int page = 1,
  int color = 0xFFFFD54F,
  String geometry = '[[10,20,110,8]]',
  String? quote,
  String? note,
}) => Annotation(
  id: id,
  hash: 'guide',
  page: page,
  kind: kind,
  color: color,
  geometry: geometry,
  quote: quote,
  note: note,
  createdAt: DateTime(2026),
  updatedAt: DateTime(2026),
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

final _outline = [
  _node('Birds', 3, [_node('Owls', 5), _node('Swifts', 9)]),
  _node('Trees', 20),
];

/// How often the box in the pages' place was built.
int _built = 0;

class _Pages extends StatelessWidget {
  const _Pages();

  @override
  Widget build(BuildContext context) {
    _built++;
    return const SizedBox.expand();
  }
}

class _Reader {
  _Reader(this.container, this.tapped, this.zoom, this.fitsWidth);

  final ProviderContainer container;

  /// The commands run.
  final List<String> tapped;
  final ValueNotifier<int?> zoom;
  final ValueNotifier<bool> fitsWidth;

  ReaderController get controller =>
      container.read(readerProvider(_document).notifier);
  SettingsStore get settings => container.read(settingsStoreProvider);
}

Future<_Reader> _open(
  WidgetTester tester, {
  Size window = const Size(1280, 720),
  double textScale = 1,
  String theme = 'light',
  List<PdfOutlineNode>? outline,
  List<Annotation> annotations = const [],
  Map<String, Object> prefs = const {},
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = window;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final db = AppDatabase(NativeDatabase.memory());
  final history = AnnotationHistory(AnnotationsRepository(db));
  final zoom = ValueNotifier<int?>(100);
  final fitsWidth = ValueNotifier(false);
  addTearDown(() async {
    history.dispose();
    zoom.dispose();
    fitsWidth.dispose();
    await db.close();
  });
  await pumpApp(
    tester,
    startOnFolders: false,
    prefsValues: {'onboardingDone': true, 'themeMode': theme, ...prefs},
    overrides: [
      annotationsProvider.overrideWith(
        (ref, hash) => Stream.value(annotations),
      ),
      // The menu follows these, and drift's live queries never close on the
      // test clock: the test would hang at its end.
      recognisedPageCountProvider.overrideWith((ref, hash) => Stream.value(0)),
      recognisedTextCountProvider.overrideWith((ref, hash) => Stream.value(0)),
    ],
  );
  final tapped = <String>[];
  VoidCallback log(String name) =>
      () => tapped.add(name);
  final context = tester.element(find.byType(Scaffold).first);
  final container = ProviderScope.containerOf(context, listen: false);
  _built = 0;
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => Scaffold(
        body: WindowsReader(
          document: _document,
          history: history,
          zoom: zoom,
          fitsWidth: fitsWidth,
          loadOutline: () async => outline ?? _outline,
          openedSections: Set.identity(),
          onDest: (dest) => tapped.add('dest ${dest.pageNumber}'),
          onPage: (page) => tapped.add('page $page'),
          findPanel: const Text('the find panel'),
          onAnnotation: (entry) => tapped.add('annotation ${entry.id}'),
          onExport: (format, entries) =>
              tapped.add('export ${format.name} ${entries.length}'),
          pages: const _Pages(),
          actions: WindowsReaderActions(
            onBack: log('back'),
            onGoToPage: (page) => tapped.add('go to $page'),
            onZoom: ({required up}) => tapped.add(up ? 'zoom in' : 'zoom out'),
            onFit: log('fit'),
            onHighlight: log('highlight'),
            onNote: log('note'),
            onDraw: log('draw'),
            onFind: log('find'),
            onCancelEdit: log('cancel'),
            onDone: log('done'),
            onColour: (row, colour) => tapped.add('colour of ${row.id}'),
            onComment: (row) => tapped.add('comment on ${row.id}'),
            onDelete: (row) => tapped.add('delete ${row.id}'),
            onAddSignature: (kind) => tapped.add('add ${kind.name}'),
            onAddDate: log('date'),
            onStopSigning: log('stop signing'),
            onSaveSigned: log('save signed'),
            onStopForm: log('stop form'),
            onSaveForm: log('save form'),
            menu: ReaderMenuActions(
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
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return _Reader(container, tapped, zoom, fitsWidth);
}

void main() {
  final windows = TargetPlatformVariant.only(TargetPlatform.windows);

  group('the toolbar', () {
    testWidgets('has the tools for reading, each with its command', (
      tester,
    ) async {
      final reader = await _open(tester);
      expect(find.text('field-guide'), findsOneWidget);
      expect(find.text('of 120'), findsOneWidget);
      expect(find.text('100%'), findsOneWidget);
      for (final name in ['Highlight', 'Note', 'Draw', 'Sign']) {
        await tester.tap(find.text(name));
      }
      for (final name in ['Back', 'Zoom out', 'Zoom in', 'Find (Ctrl+F)']) {
        await tester.tap(find.byTooltip(name));
      }
      expect(reader.tapped, [
        ...['highlight', 'note', 'draw', 'sign'],
        ...['back', 'zoom out', 'zoom in', 'find'],
      ]);
    }, variant: windows);

    testWidgets('the page box goes to the page typed', (tester) async {
      final reader = await _open(tester);
      final box = find.descendant(
        of: find.byType(WindowsToolbar),
        matching: find.byType(TextField),
      );
      String shown() => tester.widget<TextField>(box).controller!.text;
      expect(shown(), '1');
      await tester.enterText(box, '61');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(reader.tapped, ['go to 61']);

      // It follows the page being read; a page there isn't is not gone to.
      reader.controller.setPage(61);
      await tester.pump();
      expect(shown(), '61');
      await tester.enterText(box, '500');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(reader.tapped, hasLength(1));
      expect(shown(), '61');
    }, variant: windows);

    testWidgets('the fit button is for the other fit', (tester) async {
      final reader = await _open(tester);
      expect(find.byTooltip('Fit width'), findsOneWidget);
      reader.fitsWidth.value = true;
      reader.zoom.value = 173;
      await tester.pump();
      expect(find.byTooltip('Fit page'), findsOneWidget);
      expect(find.text('173%'), findsOneWidget);
    }, variant: windows);

    testWidgets('drawing has its own tools, with Done', (tester) async {
      final reader = await _open(tester);
      reader.controller.setDrawing(true);
      await tester.pumpAndSettle();
      expect(find.text('of 120'), findsNothing);
      expect(find.text('Highlight'), findsNothing);
      await tester.tap(find.text('Eraser'));
      await tester.pump();
      expect(reader.container.read(penProvider).tool, PenTool.eraser);
      await tester.tap(find.text('Done'));
      expect(reader.tapped, ['done']);
    }, variant: windows);

    testWidgets('a clicked mark can be changed there', (tester) async {
      final reader = await _open(
        tester,
        annotations: [_mark(7, AnnotationKind.highlight, quote: 'owls')],
      );
      reader.controller.select(7);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Comment'));
      await tester.tap(find.text('Delete'));
      await tester.tap(find.text('Done'));
      expect(reader.tapped, ['comment on 7', 'delete 7', 'done']);
    }, variant: windows);

    testWidgets('signing: Save waits for something to be added', (
      tester,
    ) async {
      final reader = await _open(tester);
      final signing = signingProvider(_document);
      reader.container.read(signing.notifier).hold(DateStamp('1 May'));
      await tester.pumpAndSettle();
      FilledButton save() => tester.widget(find.byType(FilledButton));
      expect(save().onPressed, isNull);
      reader.container
          .read(signing.notifier)
          .place(1, const Size(595, 842), const Offset(100, 100));
      await tester.pumpAndSettle();
      expect(save().onPressed, isNotNull);
      await tester.tap(find.text('Initials'));
      await tester.tap(find.byType(FilledButton));
      expect(reader.tapped, ['add initials', 'save signed']);
    }, variant: windows);

    testWidgets('the ⋯ menu has the rest', (tester) async {
      final reader = await _open(tester);
      Future<void> choose(String name) async {
        await tester.tap(find.byIcon(WindowsIcons.more));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(MenuItemButton, name));
        await tester.pumpAndSettle();
      }

      for (final name in ['Fill in form', 'Organise pages', 'Compress PDF']) {
        await choose(name);
      }
      expect(reader.tapped, ['fill in', 'organise', 'compress']);
      await choose('One page at a time');
      ReaderState state() => reader.container.read(readerProvider(_document));
      expect(state().mode, ScrollMode.paged);
      await choose('One page at a time');
      expect(state().mode, ScrollMode.continuous);
      // Not on Windows yet.
      await tester.tap(find.byIcon(WindowsIcons.more));
      await tester.pumpAndSettle();
      expect(find.text('Print'), findsNothing);
    }, variant: windows);
  });

  group('the lists', () {
    testWidgets('the contents follow the page, and go to a section', (
      tester,
    ) async {
      final reader = await _open(tester);
      expect(find.text('Birds'), findsOneWidget);
      expect(find.text('Owls'), findsNothing);
      await tester.tap(find.byIcon(WindowsIcons.chevronRight));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Owls'));
      expect(reader.tapped, ['dest 5']);

      final semantics = tester.ensureSemantics();
      reader.controller.setPage(6);
      await tester.pumpAndSettle();
      expect(
        tester.getSemantics(find.text('Owls')),
        isSemantics(isSelected: true),
      );
      reader.controller.setPage(30);
      await tester.pumpAndSettle();
      expect(
        tester.getSemantics(find.text('Trees')),
        isSemantics(isSelected: true),
      );
      semantics.dispose();
    }, variant: windows);

    testWidgets('a PDF without contents opens on its pages', (tester) async {
      final reader = await _open(tester, outline: const []);
      await tester.tap(
        find.descendant(of: find.byType(GridView), matching: find.text('2')),
      );
      expect(reader.tapped, ['page 2']);
      await tester.tap(find.text('Contents'));
      await tester.pumpAndSettle();
      expect(find.byType(GridView), findsNothing);
      expect(find.text('Show pages'), findsOneWidget);
    }, variant: windows);

    testWidgets('opening and closing them never rebuilds the pages', (
      tester,
    ) async {
      final reader = await _open(tester);
      final built = _built;
      await tester.tap(find.byTooltip('Annotations'));
      await tester.pumpAndSettle();
      expect(find.byType(WindowsAnnotations), findsOneWidget);
      await tester.tap(find.byIcon(WindowsIcons.sidePanel));
      await tester.pumpAndSettle();
      expect(find.byType(WindowsSidePanel), findsNothing);
      expect(_built, built);
      // As they were for the next PDF.
      expect(reader.settings.readerSide, '');
      expect(reader.settings.readerAnnotations, isTrue);
    }, variant: windows);

    testWidgets('Find takes the place of the contents', (tester) async {
      final reader = await _open(tester);
      reader.controller.setSearchOpen(true);
      await tester.pumpAndSettle();
      expect(find.text('the find panel'), findsOneWidget);
      expect(find.byType(WindowsSidePanel), findsNothing);
      reader.controller.setSearchOpen(false);
      await tester.pumpAndSettle();
      expect(find.byType(WindowsSidePanel), findsOneWidget);
    }, variant: windows);

    testWidgets('a narrower window has room for one of them', (tester) async {
      await _open(tester, window: const Size(900, 640));
      expect(find.byType(WindowsSidePanel), findsOneWidget);
      await tester.tap(find.byTooltip('Annotations'));
      await tester.pumpAndSettle();
      expect(find.byType(WindowsAnnotations), findsOneWidget);
      expect(find.byType(WindowsSidePanel), findsNothing);
    }, variant: windows);

    testWidgets('in a very narrow one they lie over the pages', (tester) async {
      final reader = await _open(tester, window: const Size(640, 560));
      expect(find.byType(WindowsSidePanel), findsNothing);
      final pages = tester.getRect(find.byType(_Pages));
      await tester.tap(find.byIcon(WindowsIcons.sidePanel));
      await tester.pumpAndSettle();
      expect(tester.getRect(find.byType(_Pages)), pages);
      await tester.tap(find.text('Trees'));
      await tester.pumpAndSettle();
      expect(reader.tapped, ['dest 20']);
      expect(find.byType(WindowsSidePanel), findsNothing);
      // The next PDF still opens with its contents.
      expect(reader.settings.readerSide, isNull);
    }, variant: windows);

    testWidgets('the annotations are listed, picked out and exported', (
      tester,
    ) async {
      final reader = await _open(
        tester,
        prefs: {'readerAnnotations': true},
        annotations: [
          _mark(1, AnnotationKind.highlight, page: 61, quote: 'tawny owl'),
          _mark(2, AnnotationKind.underline, page: 70, quote: 'barn owl'),
        ],
      );
      expect(find.text('Highlight, page 61'), findsOneWidget);
      await tester.tap(find.text('Highlight, page 61'));
      expect(reader.tapped, ['annotation 1']);
      await tester.tap(find.byTooltip('Show only some'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(MenuItemButton, 'Underlines'));
      await tester.pumpAndSettle();
      expect(find.text('Highlight, page 61'), findsNothing);
      await tester.tap(find.byTooltip('Export'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(MenuItemButton).first);
      await tester.pumpAndSettle();
      expect(reader.tapped.last, 'export markdown 1');
    }, variant: windows);
  });

  group('the look', () {
    final marks = [
      _mark(1, AnnotationKind.highlight, page: 61, quote: 'the tawny owl'),
      _mark(2, AnnotationKind.underline, page: 70, note: 'Look this up again'),
    ];
    for (final (name, window) in [
      ('wide', const Size(1280, 720)),
      ('narrower', const Size(900, 640)),
      ('very narrow', const Size(520, 500)),
    ]) {
      for (final scale in [1.0, 2.0]) {
        for (final theme in ['light', 'dark']) {
          testWidgets('fits a $name window at ${scale * 100}% text, $theme', (
            tester,
          ) async {
            final semantics = tester.ensureSemantics();
            final reader = await _open(
              tester,
              window: window,
              textScale: scale,
              theme: theme,
              annotations: marks,
              prefs: {'readerAnnotations': true},
            );
            Future<void> check() async {
              await tester.pumpAndSettle();
              expect(tester.takeException(), isNull);
              await expectLater(
                tester,
                meetsGuideline(labeledTapTargetGuideline),
              );
              await expectLater(tester, meetsGuideline(textContrastGuideline));
            }

            await check();
            reader.controller.setDrawing(true);
            await check();
            reader.controller
              ..setDrawing(false)
              ..select(1);
            await check();
            reader.controller.select(null);
            final signing = reader.container.read(
              signingProvider(_document).notifier,
            );
            signing.hold(DateStamp('1 May 2026'));
            await check();
            signing.place(1, const Size(595, 842), const Offset(100, 100));
            await check();
            signing.stop();
            signing.startTyping();
            await check();
            signing.stop();
            await check();
            semantics.dispose();
          }, variant: windows);
        }
      }
    }
  });

  group('the flyout for selected text', () {
    Future<List<String>> show(
      WidgetTester tester, {
      bool copying = true,
    }) async {
      final done = <String>[];
      await _open(tester);
      Navigator.of(tester.element(find.byType(WindowsReader))).push(
        MaterialPageRoute<void>(
          builder: (_) => Material(
            child: SelectionFlyout(
              onClose: () {},
              at: const Offset(1270, 700),
              hasSelection: true,
              allowsCopying: copying,
              onSelectAll: () async => done.add('all'),
              onCopy: () => done.add('copy'),
              onShare: () => done.add('share'),
              onMark: (kind, {comment = false}) =>
                  done.add(comment ? 'comment' : kind.name),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return done;
    }

    testWidgets('stays in the window and runs its commands', (tester) async {
      final done = await show(tester);
      for (final name in ['Copy', 'Highlight', 'Underline', 'Comment']) {
        final button = find.text(name).last;
        expect(tester.getRect(button).right, lessThan(1280));
        expect(tester.getRect(button).bottom, lessThan(720));
        await tester.tap(button);
      }
      expect(done, ['copy', 'highlight', 'underline', 'comment']);
    }, variant: windows);

    testWidgets("offers no Copy when the PDF doesn't allow it", (tester) async {
      await show(tester, copying: false);
      expect(find.text('Copy'), findsNothing);
      expect(find.text('Underline'), findsOneWidget);
    }, variant: windows);
  });

  test('a match is shown with a few words round it', () {
    const text = 'One day the quick brown fox\njumps over the lazy dog.';
    final fox = text.indexOf('fox');
    expect(matchInContext(text, fox, fox + 3), (
      before: 'One day the quick brown ',
      found: 'fox',
      after: ' jumps over the lazy dog.',
    ));
    // From a whole word on, when there's a lot before it.
    final long = '${'word ' * 20}fox';
    final (:before, :found, :after) = matchInContext(long, 100, 103);
    expect(before, startsWith('…word '));
    expect(before.length, lessThan(35));
    expect((found, after), ('fox', ''));
  });
}
