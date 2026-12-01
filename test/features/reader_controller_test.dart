import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xpdf/core/pdf/pdf_service.dart';
import 'package:xpdf/core/storage/tables.dart';
import 'package:xpdf/features/opening/open_document.dart';
import 'package:xpdf/features/reader/reader_controller.dart';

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

  late ProviderContainer container;
  setUp(() => container = ProviderContainer());
  tearDown(() => container.dispose());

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
}
