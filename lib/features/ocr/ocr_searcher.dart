import 'package:pdfrx/pdfrx.dart';

import 'ocr_repository.dart';
import 'ocr_text.dart';

/// Search for a scanned PDF: on the pages whose text has been recognised it
/// searches that text, and elsewhere the PDF's own (if any). Everything else,
/// matching, highlights, previous and next, is pdfrx's [PdfTextSearcher].
class OcrTextSearcher extends PdfTextSearcher {
  OcrTextSearcher(
    super.controller, {
    required this.hash,
    required this.ocr,
    super.onNavigateToMatch,
  });

  final String hash;
  final OcrRepository ocr;

  /// Pages already turned into page text. Recognised text doesn't change, so
  /// they're kept while the reader is open; a page not recognised yet is
  /// looked up again next time, as the job may have read it since.
  final _pages = <int, PdfPageText>{};

  @override
  Future<PdfPageText?> loadText({required int pageNumber}) async {
    if (_pages[pageNumber] case final text?) return text;
    final recognised = await ocr.page(hash, pageNumber);
    if (recognised == null) return super.loadText(pageNumber: pageNumber);
    final page = controller?.document.pages[pageNumber - 1];
    final loaded = page == null || page.isLoaded
        ? page
        : await page.waitForLoaded();
    if (loaded == null) return null;
    return _pages[pageNumber] = ocrPageText(recognised, loaded);
  }
}
