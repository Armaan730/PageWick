import 'package:path/path.dart' as p;

import '../../core/pdf/pdf_service.dart';
import '../../core/saving/document_saver.dart';
import '../../core/saving/page_map.dart';
import '../../core/storage/database.dart';
import '../../core/storage/tables.dart';
import '../opening/open_document.dart';
import 'annotation_geometry.dart';
import 'ink.dart';
import 'text_marks.dart';

/// How solid highlights are in an exported PDF. The reader multiplies them
/// with the page, so the text stays black; a PDF annotation PageWick writes
/// can't, so it's see-through instead (docs/decisions.md, 2026-12-07).
const exportedHighlightOpacity = 0.4;

/// "Book (annotated).pdf" for "Book.pdf". Not translated, like the names
/// of other new PDFs.
String annotatedCopyName(String displayName) =>
    '${p.basenameWithoutExtension(displayName)} (annotated).pdf';

/// [annotations] as PDF annotations, looking as they do in the reader.
/// Rows whose shape can't be read are left out.
List<PdfMark> pdfMarksOf(Iterable<Annotation> annotations) => [
  for (final annotation in annotations) ?_markOf(annotation),
];

PdfMark? _markOf(Annotation a) {
  // NM: so PageWick can recognise its own annotations if it reads them back.
  final name = 'pagewick-${a.id}';
  switch (a.kind) {
    case AnnotationKind.highlight ||
        AnnotationKind.underline ||
        AnnotationKind.strikeout:
      final lines = decodeLines(a.geometry);
      if (lines.isEmpty) return null;
      return PdfMark(
        page: a.page,
        kind: switch (a.kind) {
          AnnotationKind.underline => PdfMarkKind.underline,
          AnnotationKind.strikeout => PdfMarkKind.strikeout,
          _ => PdfMarkKind.highlight,
        },
        color: a.color,
        opacity: a.kind == AnnotationKind.highlight
            ? exportedHighlightOpacity
            : 1,
        textBoxes: [for (final line in lines) line.box],
        shapes: [
          for (final line in lines)
            switch (a.kind) {
              AnnotationKind.underline => underlineOf(line),
              AnnotationKind.strikeout => strikeoutOf(line),
              _ => line.box,
            },
        ],
        text: a.note,
        name: name,
        modified: a.updatedAt,
      );
    case AnnotationKind.note:
      final point = decodePoint(a.geometry);
      if (point == null) return null;
      return PdfMark(
        page: a.page,
        kind: PdfMarkKind.note,
        color: a.color,
        points: [point],
        text: a.note,
        name: name,
        modified: a.updatedAt,
      );
    case AnnotationKind.ink:
      final shape = decodeInk(a.geometry);
      if (shape == null || shape.points.isEmpty) return null;
      return PdfMark(
        page: a.page,
        kind: PdfMarkKind.ink,
        color: a.color,
        points: shape.points,
        width: shape.width,
        name: name,
        modified: a.updatedAt,
      );
  }
}

/// Saves a copy of [document] in Documents/PageWick with [annotations]
/// written into it as PDF annotations, so other apps show them. The copy
/// takes the document's bookmarks and reading position along, but not its
/// annotations: the file shows those itself, and they'd be drawn twice.
/// Returns the copy's path.
///
/// Throws [AnnotatingNotAllowed] when the PDF's author turned annotating
/// off, else [SaveFailed]. The document is left as it is either way.
Future<String> saveAnnotatedCopy({
  required DocumentSaver saver,
  required PdfService pdf,
  required OpenedDocument document,
  required Iterable<Annotation> annotations,
}) async {
  final marks = pdfMarksOf(annotations);
  try {
    final saved = await saver.saveCopy(
      name: annotatedCopyName(document.displayName),
      oldHash: document.hash,
      pages: PageMap.identity(document.pdf.pageCount),
      write: (path) => pdf.writeAnnotated(
        document.path,
        path,
        marks,
        password: document.password,
      ),
      password: document.password,
      withAnnotations: false,
    );
    return saved.path;
  } on SaveFailed catch (e) {
    // The saver wraps what the writer throws.
    if (e.detail case final AnnotatingNotAllowed refused) throw refused;
    rethrow;
  }
}
