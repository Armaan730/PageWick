import 'package:flutter_test/flutter_test.dart';
import 'package:pagewick/core/pdf/pdf_service.dart';

void main() {
  group('the pages checked for text', () {
    test('a short document: every page', () {
      expect(PdfrxPdfService.textSamplePages(1), [0]);
      expect(PdfrxPdfService.textSamplePages(3), [0, 1, 2]);
      expect(PdfrxPdfService.textSamplePages(0), isEmpty);
    });

    test('a book: the first three, then spread through to the last', () {
      final pages = PdfrxPdfService.textSamplePages(300);
      expect(pages.take(3), [0, 1, 2]);
      expect(pages.last, 299);
      expect(pages, hasLength(9));
      // Past the front matter: a scanned cover and title pages don't decide.
      expect(pages.where((i) => i > 10), hasLength(6));
    });
  });
}
