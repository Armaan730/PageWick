import 'package:material_ui/material_ui.dart' show Rect;
import 'package:pdfrx/pdfrx.dart';
// pdfrx doesn't export PdfPageProxy, but a page list may only hold PDFium
// pages and proxies of them (pdfrx_engine is pinned for this, pubspec.yaml).
// ignore: implementation_imports
import 'package:pdfrx_engine/src/pdf_page_proxies.dart' show PdfPageProxy;

import 'recognised_page.dart';

/// A page of a scanned PDF whose text has been recognised: the same page,
/// drawn the same way, except that its text is the recognised text. pdfrx
/// reads a page's text through [loadText] for selection, copying and
/// search, so with these in the document's page list all of them work on
/// recognised pages as on any other. Nothing is written to the file.
class RecognisedTextPage implements PdfPageProxy {
  RecognisedTextPage(this.basePage, this.recognised);

  @override
  final PdfPage basePage;

  /// What was read on the page.
  final RecognisedPage recognised;

  late final PdfPageRawText _text = ocrRawText(recognised, basePage);

  @override
  Future<PdfPageRawText?> loadText() async => _text;

  @override
  PdfDocument get document => basePage.document;

  @override
  int get pageNumber => basePage.pageNumber;

  @override
  PdfPageRotation get rotation => basePage.rotation;

  @override
  double get width => basePage.width;

  @override
  double get height => basePage.height;

  @override
  bool get isLoaded => basePage.isLoaded;

  @override
  PdfPageRenderCancellationToken createCancellationToken() =>
      basePage.createCancellationToken();

  @override
  Future<List<PdfLink>> loadLinks({
    bool compact = false,
    bool enableAutoLinkDetection = true,
  }) => basePage.loadLinks(
    compact: compact,
    enableAutoLinkDetection: enableAutoLinkDetection,
  );

  @override
  Future<List<PdfPageImageObject>> loadImages() => basePage.loadImages();

  @override
  Future<PdfImage?> render({
    int x = 0,
    int y = 0,
    int? width,
    int? height,
    double? fullWidth,
    double? fullHeight,
    int? backgroundColor,
    PdfPageRotation? rotationOverride,
    PdfAnnotationRenderingMode annotationRenderingMode =
        PdfAnnotationRenderingMode.annotationAndForms,
    int flags = PdfPageRenderFlags.none,
    PdfPageRenderCancellationToken? cancellationToken,
    PdfPageRenderPriority? priority,
  }) => basePage.render(
    x: x,
    y: y,
    width: width,
    height: height,
    fullWidth: fullWidth,
    fullHeight: fullHeight,
    backgroundColor: backgroundColor,
    rotationOverride: rotationOverride,
    annotationRenderingMode: annotationRenderingMode,
    flags: flags,
    cancellationToken: cancellationToken,
    priority: priority,
  );
}

/// [recognised] as the raw text PDFium would give for a page with a text
/// layer: the words of a line with a space between them and a line break
/// after each line, and a box for every character on [page] (the page as
/// stored, whose own rotation the words were read in). pdfrx then works
/// out lines and reading order from the boxes, as it does for real text.
///
/// The recogniser gives each word's box but not each letter's, so a word's
/// box is shared out evenly between its letters, along the line as it reads
/// on screen (on a turned page that runs up or down the stored page). A
/// space covers the gap to the next word; a line break sits at the end of
/// its line, with no width.
///
/// Blocks aren't set apart by a blank line, unlike [RecognisedPage.text]:
/// pdfrx 3.2.0's formatter gives the second of two line breaks no fragment,
/// which shifts every later word's box by a letter, so a long-press there
/// selects the wrong text (docs/gotchas.md).
PdfPageRawText ocrRawText(RecognisedPage recognised, PdfPage page) {
  final text = StringBuffer();
  final charRects = <PdfRect>[];

  // Boxes as they are on screen (y down, the page turned upright), and back.
  Rect upright(PdfRect box) => box.toRect(page: page);
  PdfRect stored(Rect box) => box.toPdfRect(page: page);

  Rect? lineEnd; // the last word of the line before
  for (final line in recognised.lines) {
    if (lineEnd case final end?) {
      text.write('\n');
      charRects.add(
        stored(Rect.fromLTRB(end.right, end.top, end.right, end.bottom)),
      );
    }
    Rect? previous;
    for (final word in line.words) {
      if (word.text.isEmpty) continue;
      final box = upright(word.box);
      if (previous != null) {
        text.write(' ');
        final left = previous.right;
        final right = box.left > left ? box.left : left;
        charRects.add(
          stored(Rect.fromLTRB(left, previous.top, right, previous.bottom)),
        );
      }
      text.write(word.text);
      final n = word.text.length;
      for (var i = 0; i < n; i++) {
        charRects.add(
          stored(
            Rect.fromLTRB(
              box.left + box.width * i / n,
              box.top,
              box.left + box.width * (i + 1) / n,
              box.bottom,
            ),
          ),
        );
      }
      previous = box;
    }
    lineEnd = previous ?? lineEnd;
  }
  return PdfPageRawText(text.toString(), charRects);
}
