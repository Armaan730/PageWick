import 'dart:ffi';
import 'dart:math' as math;

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart' show immutable;
import 'package:pdfium_dart/pdfium_dart.dart' as pdfium_bindings;
import 'package:pdfrx/pdfrx.dart';

import 'page_arranger.dart' show pdfiumFailure, savePdfium;

/// What a [PdfMark] is, as a PDF annotation.
enum PdfMarkKind {
  /// A Highlight annotation.
  highlight,

  /// An Underline annotation.
  underline,

  /// A StrikeOut annotation.
  strikeout,

  /// A Text annotation: a note icon that opens to its text.
  note,

  /// An Ink annotation: one pen stroke.
  ink,
}

/// One annotation to write into a PDF. Positions are in PDF points as pdfrx
/// gives them (and PageWick stores them): from the bottom left of the
/// page's visible box, on the unturned page.
@immutable
class PdfMark {
  const PdfMark({
    required this.page,
    required this.kind,
    required this.color,
    this.opacity = 1,
    this.textBoxes = const [],
    this.shapes = const [],
    this.points = const [],
    this.width = 0,
    this.text,
    this.name,
    this.modified,
  });

  /// 1-based.
  final int page;
  final PdfMarkKind kind;

  /// RGB in an ARGB int; the alpha is ignored, see [opacity].
  final int color;

  /// From 0 (invisible) to 1 (solid).
  final double opacity;

  /// The marked text, a box per line: what a highlight, underline or
  /// strikethrough is attached to (its QuadPoints).
  final List<PdfRect> textBoxes;

  /// What it looks like: boxes filled with [color] (a highlight's bands, an
  /// underline's lines). Viewers draw these.
  final List<PdfRect> shapes;

  /// A stroke's points in order, or a note's centre.
  final List<PdfPoint> points;

  /// A stroke's width in points.
  final double width;

  /// The note's text, or a comment on marked text.
  final String? text;

  /// A name unique within the page (the PDF's NM), so the annotation can be
  /// recognised later.
  final String? name;
  final DateTime? modified;
}

/// The PDF's author doesn't allow annotations to be added.
class AnnotatingNotAllowed implements Exception {
  const AnnotatingNotAllowed();

  @override
  String toString() => 'AnnotatingNotAllowed';
}

/// Writes the PDF at [sourcePath] to [outPath] with [marks] added as real
/// PDF annotations, so other apps show them, list them and can edit them.
/// Annotations already in the PDF stay. Each mark gets its own appearance
/// (how it's drawn), so viewers needn't make one up. A protected PDF keeps
/// its password.
///
/// Runs on pdfrx's PDFium worker, like `arrangePdfPages`. Throws
/// [AnnotatingNotAllowed] when the PDF's permissions leave annotating out,
/// and otherwise as `arrangePdfPages` does.
Future<void> writeAnnotatedPdf({
  required String sourcePath,
  required String outPath,
  required List<PdfMark> marks,
  String? password,
}) async {
  final failure = await PdfrxEntryFunctions.instance.compute(_annotate, (
    modulePath: Pdfrx.pdfiumModulePath,
    source: sourcePath,
    out: outPath,
    marks: marks,
    password: password,
  ));
  if (failure == null) return;
  final (step, code) = failure;
  if (step == 'permission') throw const AnnotatingNotAllowed();
  throw pdfiumFailure(step, code, outPath: outPath, password: password);
}

typedef _Job = ({
  String? modulePath,
  String source,
  String out,
  List<PdfMark> marks,
  String? password,
});

/// The PDF permission bit for adding and changing annotations.
const _permAnnotate = 0x20;

/// On pdfrx's worker isolate. Returns null when done, else the step that
/// failed and an error code.
(String, int)? _annotate(_Job job) {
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
      if (permissions & _permAnnotate == 0) return ('permission', permissions);
      final count = pdfium.FPDF_GetPageCount(document);
      final byPage = <int, List<PdfMark>>{};
      for (final mark in job.marks) {
        if (mark.page < 1 || mark.page > count) return ('pages', count);
        (byPage[mark.page] ??= []).add(mark);
      }
      for (final MapEntry(key: number, value: marks) in byPage.entries) {
        final page = pdfium.FPDF_LoadPage(document, number - 1);
        if (page == nullptr) return ('page', number);
        try {
          // pdfrx measures from the visible box's corner; annotations are in
          // the page's own coordinates.
          final box = arena<pdfium_bindings.FS_RECTF>();
          if (pdfium.FPDF_GetPageBoundingBox(page, box) == 0) {
            return ('box', number);
          }
          final shift = (x: box.ref.left, y: box.ref.bottom);
          for (final mark in marks) {
            if (!_add(pdfium, page, mark, shift, arena)) {
              return ('annotate', number);
            }
          }
        } finally {
          pdfium.FPDF_ClosePage(page);
        }
      }
      return savePdfium(pdfium, document, job.out, arena);
    } finally {
      pdfium.FPDF_CloseDocument(document);
    }
  });
}

typedef _Shift = ({double x, double y});

bool _add(
  pdfium_bindings.PDFium pdfium,
  pdfium_bindings.FPDF_PAGE page,
  PdfMark mark,
  _Shift shift,
  Arena arena,
) {
  final annot = pdfium.FPDFPage_CreateAnnot(page, switch (mark.kind) {
    PdfMarkKind.highlight => pdfium_bindings.FPDF_ANNOT_HIGHLIGHT,
    PdfMarkKind.underline => pdfium_bindings.FPDF_ANNOT_UNDERLINE,
    PdfMarkKind.strikeout => pdfium_bindings.FPDF_ANNOT_STRIKEOUT,
    PdfMarkKind.note => pdfium_bindings.FPDF_ANNOT_TEXT,
    PdfMarkKind.ink => pdfium_bindings.FPDF_ANNOT_INK,
  });
  if (annot == nullptr) return false;
  try {
    PdfRect moved(PdfRect r) => PdfRect(
      r.left + shift.x,
      r.top + shift.y,
      r.right + shift.x,
      r.bottom + shift.y,
    );
    final points = [
      for (final point in mark.points)
        PdfPoint(point.x + shift.x, point.y + shift.y),
    ];
    final textBoxes = mark.textBoxes.map(moved).toList();
    final shapes = mark.shapes.map(moved).toList();

    // Where it is: what viewers click on, and the appearance's frame.
    final PdfRect bounds;
    switch (mark.kind) {
      case PdfMarkKind.note:
        if (points.isEmpty) return false;
        final c = points.first;
        bounds = PdfRect(
          c.x - _noteSize / 2,
          c.y + _noteSize / 2,
          c.x + _noteSize / 2,
          c.y - _noteSize / 2,
        );
      case PdfMarkKind.ink:
        if (points.isEmpty) return false;
        final reach = mark.width / 2 + 1;
        bounds = PdfRect(
          points.map((p) => p.x).reduce(math.min) - reach,
          points.map((p) => p.y).reduce(math.max) + reach,
          points.map((p) => p.x).reduce(math.max) + reach,
          points.map((p) => p.y).reduce(math.min) - reach,
        );
      default:
        if (textBoxes.isEmpty && shapes.isEmpty) return false;
        bounds = [...textBoxes, ...shapes].reduce((a, b) => a.merge(b));
    }
    final rect = arena<pdfium_bindings.FS_RECTF>();
    rect.ref
      ..left = bounds.left
      ..top = bounds.top
      ..right = bounds.right
      ..bottom = bounds.bottom;
    if (pdfium.FPDFAnnot_SetRect(annot, rect) == 0) return false;

    final r = (mark.color >> 16) & 0xFF;
    final g = (mark.color >> 8) & 0xFF;
    final b = mark.color & 0xFF;
    final alpha = (mark.opacity.clamp(0, 1) * 255).round();
    // Also sets the opacity (CA), which the appearance then uses.
    if (pdfium.FPDFAnnot_SetColor(
          annot,
          pdfium_bindings.FPDFANNOT_COLORTYPE.FPDFANNOT_COLORTYPE_Color,
          r,
          g,
          b,
          alpha,
        ) ==
        0) {
      return false;
    }

    for (final box in textBoxes) {
      final quad = arena<pdfium_bindings.FS_QUADPOINTSF>();
      // Upper left, upper right, lower left, lower right: Acrobat's order.
      quad.ref
        ..x1 = box.left
        ..y1 = box.top
        ..x2 = box.right
        ..y2 = box.top
        ..x3 = box.left
        ..y3 = box.bottom
        ..x4 = box.right
        ..y4 = box.bottom;
      if (pdfium.FPDFAnnot_AppendAttachmentPoints(annot, quad) == 0) {
        return false;
      }
    }

    if (mark.kind == PdfMarkKind.ink) {
      final path = arena<pdfium_bindings.FS_POINTF>(points.length);
      for (var i = 0; i < points.length; i++) {
        path[i]
          ..x = points[i].x
          ..y = points[i].y;
      }
      if (pdfium.FPDFAnnot_AddInkStroke(annot, path, points.length) < 0) {
        return false;
      }
      pdfium.FPDFAnnot_SetBorder(annot, 0, 0, mark.width);
    }

    bool setString(String key, String value) =>
        pdfium.FPDFAnnot_SetStringValue(
          annot,
          key.toNativeUtf8(allocator: arena).cast(),
          _wide(value, arena),
        ) !=
        0;
    if (mark.text case final text? when text.isNotEmpty) {
      if (!setString('Contents', text)) return false;
    }
    if (mark.name case final name?) setString('NM', name);
    if (mark.modified case final modified?) setString('M', _pdfDate(modified));

    pdfium.FPDFAnnot_SetFlags(
      annot,
      mark.kind == PdfMarkKind.note
          // A note's icon keeps its size and stays upright, as in Acrobat.
          ? _flagPrint | _flagNoZoom | _flagNoRotate
          : _flagPrint,
    );

    final colour = '${_c(r)} ${_c(g)} ${_c(b)}';
    // PDFium adds the opacity as the graphics state /GS when it's below 1.
    final see = alpha < 255 ? '/GS gs ' : '';
    final appearance = switch (mark.kind) {
      PdfMarkKind.note => _noteAppearance(bounds, colour),
      PdfMarkKind.ink =>
        '$see$colour RG ${_n(mark.width)} w 1 J 1 j '
            '${_n(points.first.x)} ${_n(points.first.y)} m '
            '${[for (final p in points.length == 1 ? points : points.skip(1)) '${_n(p.x)} ${_n(p.y)} l'].join(' ')} S',
      _ =>
        '$see$colour rg '
            '${[for (final s in shapes) '${_n(s.left)} ${_n(s.bottom)} ${_n(s.width)} ${_n(s.height)} re'].join(' ')} f',
    };
    return pdfium.FPDFAnnot_SetAP(
          annot,
          pdfium_bindings.FPDF_ANNOT_APPEARANCEMODE_NORMAL,
          _wide(appearance, arena),
        ) !=
        0;
  } finally {
    pdfium.FPDFPage_CloseAnnot(annot);
  }
}

const _noteSize = 20.0;
const _flagPrint = 4;
const _flagNoZoom = 8;
const _flagNoRotate = 16;

/// A note icon in [box]: a sheet of the note's colour with three lines of
/// "writing" and a folded corner.
String _noteAppearance(PdfRect box, String colour) {
  final l = box.left, b = box.bottom, s = box.width;
  String at(double x, double y) => '${_n(l + x * s)} ${_n(b + y * s)}';
  return [
    '$colour rg 0.25 0.25 0.25 RG 0.8 w 1 j',
    // The sheet, with its top right corner folded.
    '${at(0.1, 0.05)} m ${at(0.1, 0.95)} l ${at(0.65, 0.95)} l '
        '${at(0.9, 0.7)} l ${at(0.9, 0.05)} l h B',
    '${at(0.65, 0.95)} m ${at(0.65, 0.7)} l ${at(0.9, 0.7)} l S',
    for (final y in [0.55, 0.4, 0.25]) '${at(0.25, y)} m ${at(0.75, y)} l S',
  ].join(' ');
}

/// A number for a content stream, to a hundredth of a point.
String _n(double v) {
  final text = v.toStringAsFixed(2);
  return text.contains('.') ? text.replaceFirst(RegExp(r'\.?0+$'), '') : text;
}

/// A colour component, 0 to 1.
String _c(int v) => _n(v / 255);

/// "D:20261207143000Z", PDF's date format, in UTC.
String _pdfDate(DateTime time) {
  final t = time.toUtc();
  String two(int v) => v.toString().padLeft(2, '0');
  return 'D:${t.year}${two(t.month)}${two(t.day)}'
      '${two(t.hour)}${two(t.minute)}${two(t.second)}Z';
}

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
