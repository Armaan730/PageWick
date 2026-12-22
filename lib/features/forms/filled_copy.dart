import 'dart:math' as math;
import 'dart:ui' show Rect, Size;

import 'package:path/path.dart' as p;
import 'package:pdfrx/pdfrx.dart';

import '../../core/pdf/pdf_service.dart';
import '../../core/saving/document_saver.dart';
import '../../core/saving/page_map.dart';
import '../opening/open_document.dart';
import '../sign/stamps.dart';
import 'form_filling.dart';

/// "Form (filled).pdf" for "Form.pdf". Not translated, like the names of
/// other new PDFs.
String filledCopyName(String displayName) =>
    '${p.basenameWithoutExtension(displayName)} (filled).pdf';

/// The signatures in [values], each as large as fits in the middle of its
/// box. Rectangles are on the page as shown ([pageOf] gives each page with
/// its own turn), so a signature stands upright on a page stored sideways.
List<PlacedStamp> placedSignatures(
  List<FillableField> fields,
  FormValues values,
  PdfPage Function(int page) pageOf,
) => [
  for (final field in fields)
    if (values.signatures[field.name] case final signature?)
      if (field.first case final box)
        PlacedStamp(
          page: box.page,
          stamp: SignatureStamp(signature),
          rect: fitInside(
            signature.bounds.size,
            box.rect.toRect(page: pageOf(box.page)),
          ),
        ),
];

/// A rectangle of [size]'s proportions, as large as fits in the middle of
/// [box] with a little space round it.
Rect fitInside(Size size, Rect box) {
  final room = box.deflate(math.min(box.width, box.height) * 0.08);
  final scale = math.min(room.width / size.width, room.height / size.height);
  return Rect.fromCenter(
    center: room.center,
    width: size.width * scale,
    height: size.height * scale,
  );
}

/// Saves a copy of [document] in Documents/PageWick with [entries] filled
/// into its form ([looks] for the boxes PDFium can't draw) and [stamps] drawn on its pages. The copy takes the
/// document's bookmarks, annotations, recognised text and reading position
/// along. Returns the copy's path.
///
/// Throws [FillingNotAllowed] when the PDF's author turned filling in off,
/// else [SaveFailed]. The document is left as it is either way.
Future<String> saveFilledCopy({
  required DocumentSaver saver,
  required PdfService pdf,
  required OpenedDocument document,
  required List<PdfFieldEntry> entries,
  List<PdfFieldLook> looks = const [],
  List<PdfStamp> stamps = const [],
}) async {
  try {
    final saved = await saver.saveCopy(
      name: filledCopyName(document.displayName),
      oldHash: document.hash,
      pages: PageMap.identity(document.pdf.pageCount),
      write: (path) => pdf.writeFilled(
        document.path,
        path,
        entries,
        looks: looks,
        stamps: stamps,
        password: document.password,
      ),
      password: document.password,
    );
    return saved.path;
  } on SaveFailed catch (e) {
    // The saver wraps what the writer throws.
    if (e.detail case final FillingNotAllowed refused) throw refused;
    rethrow;
  }
}
