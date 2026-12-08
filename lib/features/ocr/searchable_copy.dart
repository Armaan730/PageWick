import 'package:path/path.dart' as p;

import '../../core/pdf/pdf_service.dart';
import '../../core/saving/document_saver.dart';
import '../../core/saving/page_map.dart';
import '../opening/open_document.dart';
import 'ocr_repository.dart';
import 'recognised_page.dart';

/// "Book (searchable).pdf" for "Book.pdf". Not translated, like the names
/// of other new PDFs.
String searchableCopyName(String displayName) =>
    '${p.basenameWithoutExtension(displayName)} (searchable).pdf';

/// The words recognised on [pages], to write as a text layer. Pages where
/// nothing was found are left out.
List<TextLayerPage> textLayerOf(Iterable<RecognisedPage> pages) => [
  for (final page in pages)
    if (page.lines.isNotEmpty)
      TextLayerPage(page.page, [
        for (final line in page.lines)
          for (final word in line.words)
            if (word.text.isNotEmpty) TextLayerWord(word.text, word.box),
      ]),
];

/// Saves a copy of [document] in Documents/PageWick with the text
/// recognised on its pages written in as invisible text, so other apps can
/// search, select and copy it (PLAN.md Phase 12, stage 2). The copy takes
/// the document's bookmarks, annotations and reading position along; not
/// the recognised text, which the copy has as text of its own. Returns the
/// copy's path.
///
/// Throws [ChangingNotAllowed] when the PDF's author turned changes off,
/// else [SaveFailed]. The document is left as it is either way.
Future<String> saveSearchableCopy({
  required DocumentSaver saver,
  required PdfService pdf,
  required OcrRepository ocr,
  required OpenedDocument document,
}) async {
  final pages = textLayerOf(await ocr.pagesExcept(document.hash, const {}))
    ..sort((a, b) => a.page.compareTo(b.page));
  try {
    final saved = await saver.saveCopy(
      name: searchableCopyName(document.displayName),
      oldHash: document.hash,
      pages: PageMap.identity(document.pdf.pageCount),
      write: (path) => pdf.writeTextLayer(
        document.path,
        path,
        pages,
        password: document.password,
      ),
      password: document.password,
      withRecognisedText: false,
    );
    return saved.path;
  } on SaveFailed catch (e) {
    // The saver wraps what the writer throws.
    if (e.detail case final ChangingNotAllowed refused) throw refused;
    rethrow;
  }
}
