import 'dart:ffi';
import 'dart:math';

import 'package:ffi/ffi.dart';
import 'package:pdfium_dart/pdfium_dart.dart' as pdfium_bindings;
import 'package:pdfrx/pdfrx.dart';
import 'package:win32/win32.dart';

import 'form_filler.dart' show withPdfForm;
import 'page_arranger.dart' show pdfiumFailure;

/// A PDF being printed on Windows. PDFium draws its pages into the printer
/// itself, so text and lines stay as sharp as the printer can make them.
///
/// Like the rest of this folder it works on pdfrx's PDFium worker, a page at
/// a time, so the reader can draw its own pages in between.
class PrintablePdf {
  PrintablePdf._(this._document, this.pageCount, {required this.landscape});

  /// Throws as `arrangePdfPages` does. The file at [path] has no password.
  static Future<PrintablePdf> open(String path) async {
    final (document, pages, landscape) = await _onWorker(_open, (
      modulePath: Pdfrx.pdfiumModulePath,
      path: path,
    ));
    if (document == 0) throw pdfiumFailure('load', pages, outPath: path);
    return PrintablePdf._(document, pages, landscape: landscape);
  }

  final int _document;
  final int pageCount;

  /// Whether the first page is wider than it's high.
  final bool landscape;

  /// Prints [page] (from 1) on a sheet of its own. [printer] is the device
  /// context of a print job that has been started.
  Future<void> printPage(int page, int printer) async {
    final failed = await _onWorker(_printPage, (
      modulePath: Pdfrx.pdfiumModulePath,
      document: _document,
      page: page,
      printer: printer,
    ));
    if (failed != null) throw PdfException('Printing failed at $failed');
  }

  Future<void> close() => _onWorker(_close, (
    modulePath: Pdfrx.pdfiumModulePath,
    document: _document,
  ));
}

Future<R> _onWorker<M, R>(R Function(M) job, M message) =>
    PdfrxEntryFunctions.instance.compute(job, message);

/// Where a page goes on the paper, in the printer's dots, and whether it's
/// turned a quarter to fit: as large as fits where the printer can print, in
/// the middle. The printer's dots can be closer together one way than the
/// other, so [dpiX] and [dpiY] are kept apart.
({int left, int top, int width, int height, bool turned}) placeOnPaper({
  required double pageWidth,
  required double pageHeight,
  required int paperWidth,
  required int paperHeight,
  required int dpiX,
  required int dpiY,
}) {
  final acrossPaper = paperWidth / dpiX;
  final downPaper = paperHeight / dpiY;
  final turned =
      pageWidth != pageHeight &&
      (pageWidth > pageHeight) != (acrossPaper > downPaper);
  final (across, down) = turned
      ? (pageHeight, pageWidth)
      : (pageWidth, pageHeight);
  final scale = min(acrossPaper / across, downPaper / down);
  final width = (across * scale * dpiX).round();
  final height = (down * scale * dpiY).round();
  return (
    left: (paperWidth - width) ~/ 2,
    top: (paperHeight - height) ~/ 2,
    width: width,
    height: height,
    turned: turned,
  );
}

/// On the worker: the document's address, its pages and whether the first
/// lies on its side; or 0 and PDFium's error.
(int, int, bool) _open(({String? modulePath, String path}) job) {
  final pdfium = pdfium_bindings.getPdfium(modulePath: job.modulePath);
  return using((arena) {
    final document = pdfium.FPDF_LoadDocument(
      job.path.toNativeUtf8(allocator: arena).cast(),
      nullptr,
    );
    if (document == nullptr) return (0, pdfium.FPDF_GetLastError(), false);
    final size = arena<pdfium_bindings.FS_SIZEF>();
    pdfium.FPDF_GetPageSizeByIndexF(document, 0, size);
    return (
      document.address,
      pdfium.FPDF_GetPageCount(document),
      size.ref.width > size.ref.height,
    );
  });
}

void _close(({String? modulePath, int document}) job) => pdfium_bindings
    .getPdfium(modulePath: job.modulePath)
    .FPDF_CloseDocument(Pointer.fromAddress(job.document));

/// On the worker. Returns the step that failed, or null.
String? _printPage(
  ({String? modulePath, int document, int page, int printer}) job,
) {
  final pdfium = pdfium_bindings.getPdfium(modulePath: job.modulePath);
  final document = pdfium_bindings.FPDF_DOCUMENT.fromAddress(job.document);
  var page = pdfium.FPDF_LoadPage(document, job.page - 1);
  if (page == nullptr) return 'loading page ${job.page}';
  // PDFium leaves form fields out here, so they and the annotations become
  // part of the page first (only in memory: the file is never saved). The
  // page shows them once it's loaded again.
  if (pdfium.FPDFPage_GetAnnotCount(page) > 0) {
    withPdfForm(pdfium, document, (form) {
      // Draws the fields that came without a look of their own.
      if (form != nullptr) pdfium.FORM_OnAfterLoadPage(page, form);
      pdfium.FPDFPage_Flatten(page, pdfium_bindings.FLAT_PRINT);
      if (form != nullptr) pdfium.FORM_OnBeforeClosePage(page, form);
      pdfium.FPDF_ClosePage(page);
    });
    page = pdfium.FPDF_LoadPage(document, job.page - 1);
    if (page == nullptr) return 'loading page ${job.page}';
  }
  final printer = Pointer<Void>.fromAddress(job.printer);
  try {
    if (_startPage(printer) <= 0) return 'starting page ${job.page}';
    _drawPage(pdfium, page, printer, job.modulePath);
    return _endPage(printer) > 0 ? null : 'ending page ${job.page}';
  } finally {
    pdfium.FPDF_ClosePage(page);
  }
}

void _drawPage(
  pdfium_bindings.PDFium pdfium,
  pdfium_bindings.FPDF_PAGE page,
  Pointer<Void> printer,
  String? modulePath,
) {
  final dc = HDC(printer);
  final place = placeOnPaper(
    pageWidth: pdfium.FPDF_GetPageWidthF(page),
    pageHeight: pdfium.FPDF_GetPageHeightF(page),
    paperWidth: GetDeviceCaps(dc, HORZRES),
    paperHeight: GetDeviceCaps(dc, VERTRES),
    dpiX: GetDeviceCaps(dc, LOGPIXELSX),
    dpiY: GetDeviceCaps(dc, LOGPIXELSY),
  );
  // Turned pages have their top at the left, where a bound stack is held.
  final rotate = place.turned ? 3 : 0;
  const flags = pdfium_bindings.FPDF_ANNOT | pdfium_bindings.FPDF_PRINTING;
  DynamicLibrary.open(modulePath ?? 'pdfium.dll').lookupFunction<
    Void Function(Pointer, Pointer, Int, Int, Int, Int, Int, Int),
    void Function(Pointer, Pointer, int, int, int, int, int, int)
  >('FPDF_RenderPage')(
    printer,
    page,
    place.left,
    place.top,
    place.width,
    place.height,
    rotate,
    flags,
  );
}

// win32 doesn't have these two.
final _gdi32 = DynamicLibrary.open('gdi32.dll');
final _startPage = _gdi32
    .lookupFunction<Int Function(Pointer), int Function(Pointer)>('StartPage');
final _endPage = _gdi32
    .lookupFunction<Int Function(Pointer), int Function(Pointer)>('EndPage');
