import 'dart:ffi';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart' show immutable;
import 'package:pdfium_dart/pdfium_dart.dart' as pdfium_bindings;
import 'package:pdfrx/pdfrx.dart';

import 'page_arranger.dart' show pdfiumFailure, savePdfium;
import 'text_layer_writer.dart' show ChangingNotAllowed, latinText;

/// Something to draw on a page for good: a signature or a date. Positions
/// are in PDF points as pdfrx gives them (from the bottom left of the page's
/// visible box, on the unturned page).
@immutable
sealed class PdfStamp {
  const PdfStamp({required this.page, required this.color});

  /// 1-based.
  final int page;

  /// RGB in an ARGB int; always drawn solid.
  final int color;
}

/// Handwriting: pen strokes, each a list of points in order.
class PdfInkStamp extends PdfStamp {
  const PdfInkStamp({
    required super.page,
    required super.color,
    required this.width,
    required this.strokes,
  });

  /// The pen's width in points.
  final double width;
  final List<List<PdfPoint>> strokes;
}

/// A picture, see-through where it's empty: text in letters Helvetica
/// doesn't have (Hindi, the rupee sign, emoji), drawn as the phone shows it.
class PdfPictureStamp extends PdfStamp {
  const PdfPictureStamp({
    required super.page,
    required this.pixels,
    required this.width,
    required this.height,
    required this.corner,
    required this.right,
    required this.top,
  }) : super(color: 0xFF000000);

  /// Four bytes a pixel, blue first, not multiplied by their opacity; the
  /// top row first.
  final Uint8List pixels;
  final int width;
  final int height;

  /// The picture's bottom left, bottom right and top left corners.
  final PdfPoint corner;
  final PdfPoint right;
  final PdfPoint top;
}

/// A line of text in Helvetica, its baseline running from [start] to [end].
/// Latin letters only (see [latinText]).
class PdfTextStamp extends PdfStamp {
  const PdfTextStamp({
    required super.page,
    required super.color,
    required this.text,
    required this.start,
    required this.end,
    required this.size,
  });

  final String text;
  final PdfPoint start;
  final PdfPoint end;

  /// The font's size in points.
  final double size;
}

/// Writes the PDF at [sourcePath] to [outPath] with [stamps] drawn on its
/// pages, as part of the page: every app shows them, and none offers to move
/// or delete them as it would an annotation. A protected PDF keeps its
/// password.
///
/// Runs on pdfrx's PDFium worker, like `arrangePdfPages`. Throws
/// [ChangingNotAllowed] when the PDF's permissions don't allow changing its
/// pages, and otherwise as `arrangePdfPages` does.
Future<void> writeStampedPdf({
  required String sourcePath,
  required String outPath,
  required List<PdfStamp> stamps,
  String? password,
}) async {
  final failure = await PdfrxEntryFunctions.instance.compute(_write, (
    modulePath: Pdfrx.pdfiumModulePath,
    source: sourcePath,
    out: outPath,
    stamps: stamps,
    password: password,
  ));
  if (failure == null) return;
  final (step, code) = failure;
  if (step == 'permission') throw const ChangingNotAllowed();
  throw pdfiumFailure(step, code, outPath: outPath, password: password);
}

/// Whether the PDF at [path] has been signed with a certificate. Saving a
/// changed copy makes such a signature invalid there. An empty signature
/// field, waiting to be signed, doesn't count.
Future<bool> pdfHasDigitalSignature(String path, {String? password}) async {
  final (failure, signed) = await PdfrxEntryFunctions.instance.compute(
    _isSigned,
    (modulePath: Pdfrx.pdfiumModulePath, source: path, password: password),
  );
  if (failure case (final step, final code)) {
    throw pdfiumFailure(step, code, outPath: path, password: password);
  }
  return signed;
}

typedef _Job = ({
  String? modulePath,
  String source,
  String out,
  List<PdfStamp> stamps,
  String? password,
});

/// The PDF permission bit for changing the document's contents.
const _permModify = 0x8;

pdfium_bindings.FPDF_DOCUMENT _load(
  pdfium_bindings.PDFium pdfium,
  String source,
  String? password,
  Arena arena,
) => pdfium.FPDF_LoadDocument(
  source.toNativeUtf8(allocator: arena).cast(),
  password == null ? nullptr : password.toNativeUtf8(allocator: arena).cast(),
);

((String, int)?, bool) _isSigned(
  ({String? modulePath, String source, String? password}) job,
) {
  final pdfium = pdfium_bindings.getPdfium(modulePath: job.modulePath);
  return using((arena) {
    final document = _load(pdfium, job.source, job.password, arena);
    if (document == nullptr) {
      return (('load', pdfium.FPDF_GetLastError()), false);
    }
    try {
      final count = pdfium.FPDF_GetSignatureCount(document);
      for (var i = 0; i < count; i++) {
        final signature = pdfium.FPDF_GetSignatureObject(document, i);
        if (signature == nullptr) continue;
        // Only a field that has been signed has contents.
        if (pdfium.FPDFSignatureObj_GetContents(signature, nullptr, 0) > 0) {
          return (null, true);
        }
      }
      return (null, false);
    } finally {
      pdfium.FPDF_CloseDocument(document);
    }
  });
}

/// On pdfrx's worker isolate. Returns null when done, else the step that
/// failed and an error code.
(String, int)? _write(_Job job) {
  final pdfium = pdfium_bindings.getPdfium(modulePath: job.modulePath);
  return using((arena) {
    final document = _load(pdfium, job.source, job.password, arena);
    if (document == nullptr) return ('load', pdfium.FPDF_GetLastError());
    try {
      final permissions = pdfium.FPDF_GetDocPermissions(document);
      if (permissions & _permModify == 0) return ('permission', permissions);
      return drawStampsPdfium(pdfium, document, job.stamps, arena) ??
          savePdfium(pdfium, document, job.out, arena);
    } finally {
      pdfium.FPDF_CloseDocument(document);
    }
  });
}

/// Draws [stamps] into the pages of [document], open in PDFium. On pdfrx's
/// PDFium worker only. Returns null when done, else the step that failed
/// and an error code. Used by [writeStampedPdf] and by the form filler.
(String, int)? drawStampsPdfium(
  pdfium_bindings.PDFium pdfium,
  pdfium_bindings.FPDF_DOCUMENT document,
  List<PdfStamp> stamps,
  Arena arena,
) {
  final count = pdfium.FPDF_GetPageCount(document);
  final byPage = <int, List<PdfStamp>>{};
  for (final stamp in stamps) {
    if (stamp.page < 1 || stamp.page > count) return ('pages', count);
    (byPage[stamp.page] ??= []).add(stamp);
  }
  for (final MapEntry(key: number, value: stamps) in byPage.entries) {
    final page = pdfium.FPDF_LoadPage(document, number - 1);
    if (page == nullptr) return ('page', number);
    try {
      // pdfrx measures from the visible box's corner; page objects are in
      // the page's own coordinates.
      final box = arena<pdfium_bindings.FS_RECTF>();
      if (pdfium.FPDF_GetPageBoundingBox(page, box) == 0) {
        return ('box', number);
      }
      final shift = (x: box.ref.left, y: box.ref.bottom);
      for (final stamp in stamps) {
        final added = switch (stamp) {
          PdfInkStamp() => _addInk(pdfium, page, stamp, shift),
          PdfTextStamp() => _addText(pdfium, document, page, stamp, shift),
          PdfPictureStamp() => _addPicture(
            pdfium,
            document,
            page,
            stamp,
            shift,
          ),
        };
        if (!added) return ('stamp', number);
      }
      if (pdfium.FPDFPage_GenerateContent(page) == 0) {
        return ('content', number);
      }
    } finally {
      pdfium.FPDF_ClosePage(page);
    }
  }
  return null;
}

typedef _Shift = ({double x, double y});

/// Draws [stamp]'s strokes as one path, curved as the app draws them
/// (`smoothPath` in ink.dart): from the middle of each piece to the next,
/// bending at each point.
bool _addInk(
  pdfium_bindings.PDFium pdfium,
  pdfium_bindings.FPDF_PAGE page,
  PdfInkStamp stamp,
  _Shift shift,
) {
  final strokes = [
    for (final stroke in stamp.strokes)
      if (stroke.isNotEmpty)
        [for (final p in stroke) (x: p.x + shift.x, y: p.y + shift.y)],
  ];
  if (strokes.isEmpty) return true;
  final path = pdfium.FPDFPageObj_CreateNewPath(
    strokes.first.first.x,
    strokes.first.first.y,
  );
  if (path == nullptr) return false;
  var owned = false;
  try {
    var ok = true;
    for (final (index, points) in strokes.indexed) {
      var at = points.first;
      if (index > 0) ok &= pdfium.FPDFPath_MoveTo(path, at.x, at.y) != 0;
      if (points.length == 1) {
        // A dot: a line of almost no length, with round ends.
        ok &= pdfium.FPDFPath_LineTo(path, at.x + 0.01, at.y) != 0;
        continue;
      }
      for (var i = 1; i < points.length - 1; i++) {
        final bend = points[i], next = points[i + 1];
        final to = (x: (bend.x + next.x) / 2, y: (bend.y + next.y) / 2);
        // The same curve with the two bends a PDF's curves have.
        ok &=
            pdfium.FPDFPath_BezierTo(
              path,
              at.x + (bend.x - at.x) * 2 / 3,
              at.y + (bend.y - at.y) * 2 / 3,
              to.x + (bend.x - to.x) * 2 / 3,
              to.y + (bend.y - to.y) * 2 / 3,
              to.x,
              to.y,
            ) !=
            0;
        at = to;
      }
      ok &= pdfium.FPDFPath_LineTo(path, points.last.x, points.last.y) != 0;
    }
    final (r, g, b) = _rgb(stamp.color);
    ok &= pdfium.FPDFPageObj_SetStrokeColor(path, r, g, b, 255) != 0;
    ok &= pdfium.FPDFPageObj_SetStrokeWidth(path, stamp.width) != 0;
    ok &=
        pdfium.FPDFPageObj_SetLineCap(
          path,
          pdfium_bindings.FPDF_LINECAP_ROUND,
        ) !=
        0;
    ok &=
        pdfium.FPDFPageObj_SetLineJoin(
          path,
          pdfium_bindings.FPDF_LINEJOIN_ROUND,
        ) !=
        0;
    ok &=
        pdfium.FPDFPath_SetDrawMode(
          path,
          pdfium_bindings.FPDF_FILLMODE_NONE,
          1,
        ) !=
        0;
    if (!ok) return false;
    pdfium.FPDFPage_InsertObject(page, path);
    owned = true; // the page has it now
    return true;
  } finally {
    if (!owned) pdfium.FPDFPageObj_Destroy(path);
  }
}

bool _addPicture(
  pdfium_bindings.PDFium pdfium,
  pdfium_bindings.FPDF_DOCUMENT document,
  pdfium_bindings.FPDF_PAGE page,
  PdfPictureStamp stamp,
  _Shift shift,
) => using((arena) {
  final bytes = arena<Uint8>(stamp.pixels.length);
  bytes.asTypedList(stamp.pixels.length).setAll(0, stamp.pixels);
  final bitmap = pdfium.FPDFBitmap_CreateEx(
    stamp.width,
    stamp.height,
    pdfium_bindings.FPDFBitmap_BGRA,
    bytes.cast(),
    stamp.width * 4,
  );
  if (bitmap == nullptr) return false;
  final object = pdfium.FPDFPageObj_NewImageObj(document);
  var owned = false;
  try {
    if (object == nullptr ||
        pdfium.FPDFImageObj_SetBitmap(nullptr, 0, object, bitmap) == 0 ||
        pdfium.FPDFImageObj_SetMatrix(
              object,
              stamp.right.x - stamp.corner.x,
              stamp.right.y - stamp.corner.y,
              stamp.top.x - stamp.corner.x,
              stamp.top.y - stamp.corner.y,
              stamp.corner.x + shift.x,
              stamp.corner.y + shift.y,
            ) ==
            0) {
      return false;
    }
    pdfium.FPDFPage_InsertObject(page, object);
    owned = true;
    return true;
  } finally {
    if (!owned && object != nullptr) pdfium.FPDFPageObj_Destroy(object);
    pdfium.FPDFBitmap_Destroy(bitmap);
  }
});

bool _addText(
  pdfium_bindings.PDFium pdfium,
  pdfium_bindings.FPDF_DOCUMENT document,
  pdfium_bindings.FPDF_PAGE page,
  PdfTextStamp stamp,
  _Shift shift,
) {
  final text = latinText(stamp.text);
  final dx = stamp.end.x - stamp.start.x, dy = stamp.end.y - stamp.start.y;
  final length = math.sqrt(dx * dx + dy * dy);
  if (text.isEmpty || length == 0) return true;
  return using((arena) {
    // At size 1; the matrix below gives it its size and direction.
    final object = pdfium.FPDFPageObj_NewTextObj(
      document,
      'Helvetica'.toNativeUtf8(allocator: arena).cast(),
      1,
    );
    if (object == nullptr) return false;
    var owned = false;
    try {
      final units = text.codeUnits;
      final wide = arena<UnsignedShort>(units.length + 1);
      for (var i = 0; i < units.length; i++) {
        wide[i] = units[i];
      }
      wide[units.length] = 0;
      if (pdfium.FPDFText_SetText(object, wide.cast()) == 0) return false;
      final (r, g, b) = _rgb(stamp.color);
      if (pdfium.FPDFPageObj_SetFillColor(object, r, g, b, 255) == 0) {
        return false;
      }
      // How wide it is at size 1: the screen's font isn't quite Helvetica,
      // so it's stretched the little it takes to fill the same width.
      final left = arena<Float>(), bottom = arena<Float>();
      final right = arena<Float>(), top = arena<Float>();
      if (pdfium.FPDFPageObj_GetBounds(object, left, bottom, right, top) == 0) {
        return false;
      }
      final natural = right.value - left.value;
      if (natural <= 0) return true;
      final ax = dx / length, ay = dy / length;
      pdfium.FPDFPageObj_Transform(
        object,
        length / natural * ax,
        length / natural * ay,
        // Up is a quarter turn anticlockwise from along.
        stamp.size * -ay,
        stamp.size * ax,
        stamp.start.x + shift.x,
        stamp.start.y + shift.y,
      );
      pdfium.FPDFPage_InsertObject(page, object);
      owned = true;
      return true;
    } finally {
      if (!owned) pdfium.FPDFPageObj_Destroy(object);
    }
  });
}

(int, int, int) _rgb(int color) =>
    ((color >> 16) & 0xFF, (color >> 8) & 0xFF, color & 0xFF);
