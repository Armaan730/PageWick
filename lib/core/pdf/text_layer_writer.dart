import 'dart:ffi';

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart' show immutable, visibleForTesting;
import 'package:pdfium_dart/pdfium_dart.dart' as pdfium_bindings;
import 'package:pdfrx/pdfrx.dart';

import 'page_arranger.dart' show pdfiumFailure, savePdfium;

/// A word to lay over a page as invisible text: its text and its box in
/// PDF points as pdfrx gives them (from the bottom left of the page's
/// visible box, on the unturned page).
@immutable
class TextLayerWord {
  const TextLayerWord(this.text, this.box);

  final String text;
  final PdfRect box;
}

/// The words for page [page] (1-based), in reading order.
@immutable
class TextLayerPage {
  const TextLayerPage(this.page, this.words);

  final int page;
  final List<TextLayerWord> words;
}

/// The PDF's author doesn't allow its pages to be changed.
class ChangingNotAllowed implements Exception {
  const ChangingNotAllowed();

  @override
  String toString() => 'ChangingNotAllowed';
}

/// Writes the PDF at [sourcePath] to [outPath] with [pages]' words laid
/// over them as invisible text, the way a scanner's "searchable PDF" is
/// made: the pages look the same, but other apps can search, select and
/// copy the words. Each word is a text object in Helvetica, sized and
/// stretched to fill its box, running the way its line reads on screen. A
/// protected PDF keeps its password.
///
/// Helvetica, one of the fonts every PDF reader has, only writes Latin
/// letters (Windows-1252), so other characters are left out of the words
/// (PLAN.md: Latin text only).
///
/// Runs on pdfrx's PDFium worker, like `arrangePdfPages`. Throws
/// [ChangingNotAllowed] when the PDF's permissions don't allow changing
/// its pages, and otherwise as `arrangePdfPages` does.
Future<void> writeTextLayerPdf({
  required String sourcePath,
  required String outPath,
  required List<TextLayerPage> pages,
  String? password,
}) async {
  final failure = await PdfrxEntryFunctions.instance.compute(_write, (
    modulePath: Pdfrx.pdfiumModulePath,
    source: sourcePath,
    out: outPath,
    pages: pages,
    password: password,
  ));
  if (failure == null) return;
  final (step, code) = failure;
  if (step == 'permission') throw const ChangingNotAllowed();
  throw pdfiumFailure(step, code, outPath: outPath, password: password);
}

typedef _Job = ({
  String? modulePath,
  String source,
  String out,
  List<TextLayerPage> pages,
  String? password,
});

/// The PDF permission bit for changing the document's contents.
const _permModify = 0x8;

/// Where the baseline sits above the bottom of a word's box, as a share of
/// the box's height: about Helvetica's descent.
const _descent = 0.2;

/// On pdfrx's worker isolate. Returns null when done, else the step that
/// failed and an error code.
(String, int)? _write(_Job job) {
  final pdfium = pdfium_bindings.getPdfium(modulePath: job.modulePath);
  return using((arena) {
    final password = job.password;
    final document = pdfium.FPDF_LoadDocument(
      job.source.toNativeUtf8(allocator: arena).cast(),
      password == null
          ? nullptr
          : password.toNativeUtf8(allocator: arena).cast(),
    );
    if (document == nullptr) return ('load', pdfium.FPDF_GetLastError());
    try {
      final permissions = pdfium.FPDF_GetDocPermissions(document);
      if (permissions & _permModify == 0) return ('permission', permissions);
      final count = pdfium.FPDF_GetPageCount(document);
      for (final layer in job.pages) {
        if (layer.page < 1 || layer.page > count) return ('pages', count);
      }
      final font = pdfium.FPDFText_LoadStandardFont(
        document,
        'Helvetica'.toNativeUtf8(allocator: arena).cast(),
      );
      if (font == nullptr) return ('font', 0);
      try {
        for (final layer in job.pages) {
          if (layer.words.isEmpty) continue;
          final page = pdfium.FPDF_LoadPage(document, layer.page - 1);
          if (page == nullptr) return ('page', layer.page);
          try {
            // pdfrx measures from the visible box's corner; page objects
            // are in the page's own coordinates.
            final box = arena<pdfium_bindings.FS_RECTF>();
            if (pdfium.FPDF_GetPageBoundingBox(page, box) == 0) {
              return ('box', layer.page);
            }
            final shift = (x: box.ref.left, y: box.ref.bottom);
            final turns = pdfium.FPDFPage_GetRotation(page) & 3;
            for (final word in layer.words) {
              if (!_add(pdfium, document, page, font, word, shift, turns)) {
                return ('word', layer.page);
              }
            }
            if (pdfium.FPDFPage_GenerateContent(page) == 0) {
              return ('content', layer.page);
            }
          } finally {
            pdfium.FPDF_ClosePage(page);
          }
        }
        return savePdfium(pdfium, document, job.out, arena);
      } finally {
        pdfium.FPDFFont_Close(font);
      }
    } finally {
      pdfium.FPDF_CloseDocument(document);
    }
  });
}

/// Adds [word] to [page] as an invisible text object. False when PDFium
/// fails; a word with nothing Helvetica can write is skipped.
bool _add(
  pdfium_bindings.PDFium pdfium,
  pdfium_bindings.FPDF_DOCUMENT document,
  pdfium_bindings.FPDF_PAGE page,
  pdfium_bindings.FPDF_FONT font,
  TextLayerWord word,
  ({double x, double y}) shift,
  int turns,
) {
  final text = latinText(word.text);
  if (text.isEmpty) return true;
  final place = wordPlacement(word.box, turns);
  if (place == null) return true;
  return using((arena) {
    // At size 1; the matrix below gives it its size and direction.
    final object = pdfium.FPDFPageObj_CreateTextObj(document, font, 1);
    if (object == nullptr) return false;
    var owned = false;
    try {
      if (pdfium.FPDFText_SetText(object, _wide(text, arena)) == 0) {
        return false;
      }
      if (pdfium.FPDFTextObj_SetTextRenderMode(
            object,
            pdfium_bindings.FPDF_TEXT_RENDERMODE.FPDF_TEXTRENDERMODE_INVISIBLE,
          ) ==
          0) {
        return false;
      }
      // How wide the word is at size 1, to stretch it to its box.
      final left = arena<Float>(), bottom = arena<Float>();
      final right = arena<Float>(), top = arena<Float>();
      if (pdfium.FPDFPageObj_GetBounds(object, left, bottom, right, top) == 0) {
        return false;
      }
      final natural = right.value - left.value;
      if (natural <= 0) return true;
      // A real space after each word, as scanners write them: apps that
      // don't work out spaces from the gaps between words (pypdf, some
      // copy-and-paste) would otherwise run the words together. It runs on
      // past the box, into the gap.
      if (pdfium.FPDFText_SetText(object, _wide('$text ', arena)) == 0) {
        return false;
      }
      final stretch = place.length / natural;
      final (ax, ay) = place.along;
      final (ux, uy) = place.up;
      final size = place.height;
      pdfium.FPDFPageObj_Transform(
        object,
        stretch * ax,
        stretch * ay,
        size * ux,
        size * uy,
        place.origin.x + ux * size * _descent + shift.x,
        place.origin.y + uy * size * _descent + shift.y,
      );
      pdfium.FPDFPage_InsertObject(page, object);
      owned = true; // the page has it now
      return true;
    } finally {
      if (!owned) pdfium.FPDFPageObj_Destroy(object);
    }
  });
}

/// Where a word in [box] (on the unturned page) starts, which way its line
/// runs and which way is up, on a page turned [turns] quarters clockwise
/// for showing; also its [length] along the line and its height. Null for
/// an empty box.
@visibleForTesting
({
  PdfPoint origin,
  (double, double) along,
  (double, double) up,
  double length,
  double height,
})?
wordPlacement(PdfRect box, int turns) {
  final width = box.right - box.left;
  final tall = box.top - box.bottom;
  if (width <= 0 || tall <= 0) return null;
  // The corner that shows as the word's bottom left, and the directions
  // that show as right and up.
  return switch (turns & 3) {
    0 => (
      origin: PdfPoint(box.left, box.bottom),
      along: (1, 0),
      up: (0, 1),
      length: width,
      height: tall,
    ),
    1 => (
      origin: PdfPoint(box.right, box.bottom),
      along: (0, 1),
      up: (-1, 0),
      length: tall,
      height: width,
    ),
    2 => (
      origin: PdfPoint(box.right, box.top),
      along: (-1, 0),
      up: (0, -1),
      length: width,
      height: tall,
    ),
    _ => (
      origin: PdfPoint(box.left, box.top),
      along: (0, -1),
      up: (1, 0),
      length: tall,
      height: width,
    ),
  };
}

/// [text] with only the characters Helvetica can write in a PDF
/// (Windows-1252).
@visibleForTesting
String latinText(String text) =>
    String.fromCharCodes(text.runes.where(_isLatin));

bool _isLatin(int c) =>
    (c >= 0x20 && c <= 0x7E) || (c >= 0xA0 && c <= 0xFF) || _cp1252.contains(c);

/// The rest of Windows-1252: curly quotes, dashes, the euro and so on.
const _cp1252 = {
  0x20AC, 0x201A, 0x0192, 0x201E, 0x2026, 0x2020, 0x2021, 0x02C6, //
  0x2030, 0x0160, 0x2039, 0x0152, 0x017D, 0x2018, 0x2019, 0x201C, //
  0x201D, 0x2022, 0x2013, 0x2014, 0x02DC, 0x2122, 0x0161, 0x203A, //
  0x0153, 0x017E, 0x0178,
};

/// [text] as PDFium's UTF-16 string, ending in a zero.
Pointer<pdfium_bindings.FPDF_WCHAR> _wide(String text, Arena arena) {
  final units = text.codeUnits;
  final out = arena<UnsignedShort>(units.length + 1);
  for (var i = 0; i < units.length; i++) {
    out[i] = units[i];
  }
  out[units.length] = 0;
  return out.cast();
}
