import 'package:flutter/widgets.dart' show Matrix4;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pagewick/core/pdf/pdf_service.dart';
import 'package:pagewick/core/storage/settings_store.dart';
import 'package:pagewick/core/storage/tables.dart';
import 'package:pagewick/features/opening/open_document.dart';
import 'package:pagewick/features/reader/reader_controller.dart';
import 'package:pagewick/features/reader/reader_viewer.dart';

import '../helpers.dart';

void main() {
  final document = OpenedDocument(
    hash: 'h',
    path: '/a.pdf',
    displayName: 'a.pdf',
    pdf: OpenedPdf(
      FakePdfDocument(),
      pageCount: 240,
      isEncrypted: false,
      hasTextLayer: true,
    ),
  );

  /// A container whose settings start as [prefs] (the reading defaults
  /// live there).
  Future<ProviderContainer> containerWith([
    Map<String, Object> prefs = const {},
  ]) async {
    SharedPreferences.setMockInitialValues(prefs);
    final store = SettingsStore(await SharedPreferences.getInstance());
    final container = ProviderContainer(
      overrides: [settingsStoreProvider.overrideWithValue(store)],
    );
    addTearDown(container.dispose);
    return container;
  }

  late ProviderContainer container;
  setUp(() async => container = await containerWith());

  ReaderState state() => container.read(readerProvider(document));
  ReaderController controller() =>
      container.read(readerProvider(document).notifier);

  // autoDispose providers need a listener to stay alive between reads.
  setUp(() => container.listen(readerProvider(document), (_, _) {}));

  test('starts on page 1 of the document, scrolling, fit to width', () {
    expect(state().pageNumber, 1);
    expect(state().pageCount, 240);
    expect(state().mode, ScrollMode.continuous);
    expect(state().effectiveFit, ReaderFit.width);
    expect(state().barsVisible, isTrue);
  });

  test(
    'a new document opens with the reading defaults from Settings',
    () async {
      final custom = await containerWith({
        'defaultScrollMode': 'paged',
        'defaultFitWidth': false,
      });
      final opened = custom.read(readerProvider(document));
      expect(opened.mode, ScrollMode.paged);
      expect(opened.fit, ReaderFit.page);
    },
  );

  test("a document's own saved mode beats the default", () async {
    final custom = await containerWith({'defaultScrollMode': 'paged'});
    final reopened = OpenedDocument(
      hash: 'h2',
      path: '/b.pdf',
      displayName: 'b.pdf',
      pdf: document.pdf,
      position: const ReadingPosition(mode: ScrollMode.continuous),
    );
    expect(custom.read(readerProvider(reopened)).mode, ScrollMode.continuous);
  });

  test('page changes stay within the document', () {
    controller().setPage(12);
    expect(state().pageNumber, 12);

    controller().setPage(999);
    expect(state().pageNumber, 240);

    controller().setPage(0);
    expect(state().pageNumber, 1);
  });

  test('one-page mode always fits the whole page', () {
    controller().setFit(ReaderFit.width);
    controller().setMode(ScrollMode.paged);

    expect(state().effectiveFit, ReaderFit.page);

    controller().setMode(ScrollMode.continuous);
    expect(state().effectiveFit, ReaderFit.width); // the choice is kept
  });

  test('tapping toggles the bars', () {
    controller().toggleBars();
    expect(state().barsVisible, isFalse);
    controller().toggleBars();
    expect(state().barsVisible, isTrue);
  });

  test('rotation turns clockwise and wraps after four turns', () {
    for (final expected in [1, 2, 3, 0]) {
      controller().rotateClockwise();
      expect(state().rotationTurns, expected);
    }
  });

  group('jump history', () {
    ReaderJump jumpFrom(int page) => ReaderJump(
      pageNumber: page,
      viewMatrix: Matrix4.identity(),
      layout: state().layoutWith(twoPages: false),
    );

    test('Back returns through jumps, newest first', () {
      controller().recordJump(jumpFrom(1));
      controller().recordJump(jumpFrom(10));
      expect(state().historyDepth, 2);

      expect(controller().popJump()?.pageNumber, 10);
      expect(controller().popJump()?.pageNumber, 1);
      expect(controller().popJump(), isNull);
      expect(state().historyDepth, 0);
    });

    test('keeps only the most recent jumps', () {
      for (var i = 1; i <= ReaderController.maxHistory + 5; i++) {
        controller().recordJump(jumpFrom(i));
      }
      expect(state().historyDepth, ReaderController.maxHistory);
    });

    test('a jump remembers the layout it was made in', () {
      controller().recordJump(jumpFrom(5));
      controller().rotateClockwise();

      expect(
        controller().popJump()!.layout,
        isNot(state().layoutWith(twoPages: false)),
      );
    });
  });

  test('opening search shows the bars; closing keeps them', () {
    controller().toggleBars(); // hidden
    controller().setSearchOpen(true);
    expect(state().searchOpen, isTrue);
    expect(state().barsVisible, isTrue);

    controller().setSearchOpen(false);
    expect(state().searchOpen, isFalse);
  });

  test('placing a note shows the bars until it is placed or cancelled', () {
    controller().toggleBars(); // hidden
    controller().setPlacingNote(true);
    expect(state().placingNote, isTrue);
    expect(state().barsVisible, isTrue);

    controller().toggleBars();
    controller().setPlacingNote(false);
    expect(state().placingNote, isFalse);
    expect(state().barsVisible, isFalse, reason: 'cancelling leaves them');
  });

  test('the pen shows the bars, and replaces placing a note', () {
    controller().setPlacingNote(true);
    controller().toggleBars(); // hidden
    controller().setDrawing(true);
    expect(state().drawing, isTrue);
    expect(state().placingNote, isFalse);
    expect(state().barsVisible, isTrue);

    controller().setPlacingNote(true);
    expect(state().drawing, isFalse, reason: 'one or the other');
    controller().setDrawing(false);
    expect(state().placingNote, isTrue, reason: 'putting it away leaves it');
  });

  test('selecting shows the bars; the pen or a new note lets go of it', () {
    controller().toggleBars(); // hidden
    controller().select(7);
    expect(state().selected, 7);
    expect(state().barsVisible, isTrue);

    controller().setDrawing(true);
    expect(state().selected, isNull);
    controller().setDrawing(false);

    controller().select(7);
    controller().setPlacingNote(true);
    expect(state().selected, isNull);
    controller().setPlacingNote(false);

    controller().select(7);
    controller().select(null);
    expect(state().selected, isNull);
  });

  test('only web and mail links may leave the app', () {
    expect(isOpenableLink(Uri.parse('https://example.com')), isTrue);
    expect(isOpenableLink(Uri.parse('HTTP://example.com')), isTrue);
    expect(isOpenableLink(Uri.parse('mailto:a@example.com')), isTrue);
    expect(isOpenableLink(Uri.parse('javascript:alert(1)')), isFalse);
    expect(isOpenableLink(Uri.parse('file:///sdcard/secret.txt')), isFalse);
    expect(isOpenableLink(Uri.parse('intent://scan/#Intent;end')), isFalse);
  });

  test('Highlight, the pen and a note are never on together', () {
    controller().setDrawing(true);
    controller().setMarking(true);
    expect((state().marking, state().drawing), (true, false));
    controller().setPlacingNote(true);
    expect((state().marking, state().placingNote), (false, true));
    controller().setMarking(true);
    expect((state().marking, state().placingNote), (true, false));
    controller().clearForSigning();
    expect(state().marking, isFalse);
  });

  group('parsePageNumber', () {
    test('accepts pages within the document', () {
      expect(parsePageNumber('1', 240), 1);
      expect(parsePageNumber(' 240 ', 240), 240);
    });

    test('rejects everything else', () {
      expect(parsePageNumber('0', 240), isNull);
      expect(parsePageNumber('241', 240), isNull);
      expect(parsePageNumber('', 240), isNull);
      expect(parsePageNumber('12a', 240), isNull);
    });
  });

  test('a file opened again shows its new pages while the old reader is '
      'still there', () async {
    final before = ownDocumentRef(FakePdfDocument());
    final after = ownDocumentRef(FakePdfDocument(pageCount: 2));
    final old = before.resolveListenable();
    final stopListening = old.addListener(() {});
    await old.load();
    final saved = after.resolveListenable();
    await saved.load();
    expect(old.document!.pages, hasLength(3));
    expect(saved.document!.pages, hasLength(2));
    stopListening();
  });
}
