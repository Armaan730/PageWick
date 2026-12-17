import 'dart:io';

import 'package:material_ui/material_ui.dart' show Rect, Size;
import 'package:path/path.dart' as p;
import 'package:pdfrx/pdfrx.dart';

import '../../core/pdf/pdf_service.dart';
import '../../core/platform/ocr_service.dart';

/// A recognised word, its box in PDF page coordinates: on the unturned page,
/// y up, like the boxes of a real text layer and of PageWick's annotations.
class OcrWord {
  const OcrWord(this.text, this.box);

  final String text;
  final PdfRect box;

  @override
  String toString() => 'OcrWord($text, $box)';
}

/// A line of recognised words. Lines with the same [block] are one
/// paragraph or column.
class OcrLine {
  const OcrLine({
    required this.block,
    required this.text,
    required this.box,
    required this.words,
  });

  final int block;
  final String text;
  final PdfRect box;
  final List<OcrWord> words;
}

/// The text recognised on page [page] (1-based), in reading order.
class RecognisedPage {
  const RecognisedPage({required this.page, required this.lines});

  final int page;
  final List<OcrLine> lines;

  /// The page's text: a line break between lines, a blank line between
  /// blocks.
  String get text {
    final out = StringBuffer();
    int? block;
    for (final line in lines) {
      if (block != null) out.write(line.block == block ? '\n' : '\n\n');
      out.write(line.text);
      block = line.block;
    }
    return out.toString();
  }
}

/// [image], recognised in a picture of [page], in the page's coordinates.
RecognisedPage recognisedPageOf(OcrImage image, PdfPage page) {
  final size = Size(image.width.toDouble(), image.height.toDouble());
  PdfRect onPage(Rect box) => box.toPdfRect(page: page, scaledPageSize: size);
  return RecognisedPage(
    page: page.pageNumber,
    lines: [
      for (final line in image.lines)
        OcrLine(
          block: line.block,
          text: line.text,
          box: onPage(line.box),
          words: [
            for (final word in line.words) OcrWord(word.text, onPage(word.box)),
          ],
        ),
    ],
  );
}

/// How finely pages are drawn for recognition (PLAN.md Phase 12): enough
/// for body text, without huge pictures.
const ocrDpi = 200.0;

/// Recognises the text on page [pageNumber] of [document]: draws it at
/// [ocrDpi] into a PNG in [workDir], at low priority so reading isn't held
/// up (PLAN.md, rule 3), hands that to [ocr] and deletes it again.
///
/// Throws [OcrFailed], also when the page can't be drawn.
Future<RecognisedPage> recognisePage({
  required PdfService pdf,
  required OcrService ocr,
  required PdfDocument document,
  required int pageNumber,
  required Directory workDir,
}) async {
  // The page as it's drawn. Turning the view meanwhile swaps the document's
  // pages, and the words would then be placed on a page turned differently.
  final pages = document.pages;
  final page = pageNumber >= 1 && pageNumber <= pages.length
      ? pages[pageNumber - 1]
      : null;
  final png = await pdf.renderPagePng(
    document,
    pageNumber,
    dpi: ocrDpi,
    background: true,
  );
  if (png == null || page == null) {
    throw OcrFailed('page $pageNumber could not be drawn');
  }
  await workDir.create(recursive: true);
  final file = File(p.join(workDir.path, 'page-$pageNumber.png'));
  try {
    await file.writeAsBytes(png, flush: true);
    final image = await ocr.recognize(file.path);
    return recognisedPageOf(image, page);
  } finally {
    if (file.existsSync()) await file.delete();
  }
}
