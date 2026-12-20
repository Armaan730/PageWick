import 'package:path/path.dart' as p;

import '../../core/pdf/pdf_service.dart';
import '../../core/saving/document_saver.dart';
import '../../core/saving/page_map.dart';
import '../opening/open_document.dart';

/// "Form (signed).pdf" for "Form.pdf". Not translated, like the names of
/// other new PDFs.
String signedCopyName(String displayName) =>
    '${p.basenameWithoutExtension(displayName)} (signed).pdf';

/// Saves a copy of [document] in Documents/PageWick with [stamps] drawn on
/// its pages. The copy takes the document's bookmarks, annotations,
/// recognised text and reading position along. Returns the copy's path.
///
/// Throws [ChangingNotAllowed] when the PDF's author turned changes off,
/// else [SaveFailed]. The document is left as it is either way.
Future<String> saveSignedCopy({
  required DocumentSaver saver,
  required PdfService pdf,
  required OpenedDocument document,
  required List<PdfStamp> stamps,
}) async {
  try {
    final saved = await saver.saveCopy(
      name: signedCopyName(document.displayName),
      oldHash: document.hash,
      pages: PageMap.identity(document.pdf.pageCount),
      write: (path) => pdf.writeStamped(
        document.path,
        path,
        stamps,
        password: document.password,
      ),
      password: document.password,
    );
    return saved.path;
  } on SaveFailed catch (e) {
    // The saver wraps what the writer throws.
    if (e.detail case final ChangingNotAllowed refused) throw refused;
    rethrow;
  }
}
