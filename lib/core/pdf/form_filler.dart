import 'dart:ffi';
import 'dart:math' as math;

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart' show immutable, listEquals;
import 'package:pdfium_dart/pdfium_dart.dart' as pdfium_bindings;
import 'package:pdfrx/pdfrx.dart';

import 'page_arranger.dart' show pdfiumFailure, savePdfium;
import 'stamp_writer.dart' show PdfStamp, drawStampsPdfium;

/// What kind of form a PDF has, as PDFium tells.
enum PdfFormKind {
  /// No form at all.
  none,

  /// An ordinary form, with fields any PDF app can fill in.
  acroForm,

  /// A form made for Adobe's XFA engine that also has ordinary fields
  /// (Chrome fills those in too).
  xfaWithFields,

  /// A form only Adobe's XFA engine can draw: what other apps show is
  /// usually a "Please wait" page, with nothing to fill in.
  xfaOnly,
}

enum PdfFieldKind {
  text,
  checkBox,
  radio,
  comboBox,
  listBox,
  signature,

  /// Push buttons and anything PDFium doesn't know: never filled in.
  other,
}

/// One place on a page where a form field is filled in (a field's
/// "widget"). A field can have several: each round button of a group is
/// one, all with the group's [name].
@immutable
class PdfFormWidget {
  const PdfFormWidget({
    required this.page,
    required this.index,
    required this.name,
    required this.kind,
    required this.rect,
    this.label,
    this.readOnly = false,
    this.required = false,
    this.multiline = false,
    this.secret = false,
    this.value = '',
    this.checked = false,
    this.exportValue = '',
    this.options = const [],
    this.selected = const [],
    this.fontSize = 0,
  });

  /// 1-based.
  final int page;

  /// Its annotation's index on the page, to find it again when saving.
  final int index;

  /// The field's full name, as the PDF stores it ("applicant.name").
  final String name;

  /// What the PDF's author called it for people (the field's tooltip), if
  /// anything.
  final String? label;

  final PdfFieldKind kind;

  /// Where it is, in PDF points as pdfrx gives them (from the bottom left of
  /// the page's visible box, on the unturned page).
  final PdfRect rect;

  final bool readOnly;
  final bool required;

  /// A text field with several lines.
  final bool multiline;

  /// A password field: its text is never shown.
  final bool secret;

  /// The text, or the chosen option, as the PDF has it now.
  final String value;

  /// Whether this tick box or round button is on.
  final bool checked;

  /// What a tick box or round button stands for when it's on (a round
  /// button group's value is the one that's on).
  final String exportValue;

  /// A list's choices, as shown.
  final List<String> options;

  /// The indexes of the chosen [options].
  final List<int> selected;

  /// The text's size in points; 0 when it fits itself to the field.
  final double fontSize;

  /// Whether PageWick can fill it in.
  bool get fillable => !readOnly && kind != PdfFieldKind.other;

  @override
  bool operator ==(Object other) =>
      other is PdfFormWidget &&
      other.page == page &&
      other.index == index &&
      other.name == name &&
      other.label == label &&
      other.kind == kind &&
      other.rect == rect &&
      other.readOnly == readOnly &&
      other.required == required &&
      other.multiline == multiline &&
      other.secret == secret &&
      other.value == value &&
      other.checked == checked &&
      other.exportValue == exportValue &&
      listEquals(other.options, options) &&
      listEquals(other.selected, selected) &&
      other.fontSize == fontSize;

  @override
  int get hashCode => Object.hash(page, index, name, kind, rect, value);

  @override
  String toString() => 'PdfFormWidget($page:$index $name ${kind.name})';
}

/// A PDF's form: its kind, whether its author lets it be filled in, and its
/// fields' widgets, page by page.
@immutable
class PdfForm {
  const PdfForm({
    required this.kind,
    required this.widgets,
    this.fillingAllowed = true,
  });

  static const none = PdfForm(kind: PdfFormKind.none, widgets: []);

  final PdfFormKind kind;
  final List<PdfFormWidget> widgets;

  /// False when the PDF's permissions leave filling in forms out.
  final bool fillingAllowed;

  /// Whether there's anything PageWick could fill in.
  bool get hasFields => widgets.any((widget) => widget.fillable);
}

/// A value to put in a field when saving, found again by [page], [index]
/// and [name].
@immutable
sealed class PdfFieldEntry {
  const PdfFieldEntry({
    required this.page,
    required this.index,
    required this.name,
  });

  final int page;
  final int index;
  final String name;
}

/// Text for a text field. A new line is `\n`.
class PdfTextEntry extends PdfFieldEntry {
  const PdfTextEntry({
    required super.page,
    required super.index,
    required super.name,
    required this.text,
  });

  final String text;
}

/// A tick box or round button turned on or off.
class PdfCheckEntry extends PdfFieldEntry {
  const PdfCheckEntry({
    required super.page,
    required super.index,
    required super.name,
    required this.checked,
  });

  final bool checked;
}

/// One of a list's options chosen, by its index.
class PdfChoiceEntry extends PdfFieldEntry {
  const PdfChoiceEntry({
    required super.page,
    required super.index,
    required super.name,
    required this.option,
  });

  final int option;
}

/// The PDF's author doesn't let its form be filled in.
class FillingNotAllowed implements Exception {
  const FillingNotAllowed();

  @override
  String toString() => 'FillingNotAllowed';
}

/// Reads the form of the PDF at [path]: [PdfForm.none] when it has none.
/// Only pages [first] to [last] (1-based, both included; all by default)
/// are looked at, so a long document can be read a few pages at a time and
/// pdfrx's worker, which draws the pages too, isn't held up for long.
///
/// Runs on pdfrx's PDFium worker. Throws as `arrangePdfPages` does when the
/// file can't be read.
Future<PdfForm> readPdfForm(
  String path, {
  String? password,
  int first = 1,
  int? last,
}) async {
  final (failure, form) = await PdfrxEntryFunctions.instance.compute(_read, (
    modulePath: Pdfrx.pdfiumModulePath,
    source: path,
    password: password,
    first: first,
    last: last,
  ));
  if (failure case (final step, final code)) {
    throw pdfiumFailure(step, code, outPath: path, password: password);
  }
  return form!;
}

/// Writes the PDF at [sourcePath] to [outPath] with [entries] filled into
/// its form, then [stamps] drawn on its pages (a signature in a signature
/// field, text typed on a form without fields). The fields stay fields, so
/// they can still be changed, here or in other apps. A protected PDF keeps
/// its password.
///
/// Runs on pdfrx's PDFium worker. Throws [FillingNotAllowed] when the PDF's
/// permissions leave filling in out (or, with [stamps], changing it), and
/// otherwise as `arrangePdfPages` does.
Future<void> writeFilledPdf({
  required String sourcePath,
  required String outPath,
  required List<PdfFieldEntry> entries,
  List<PdfStamp> stamps = const [],
  String? password,
}) async {
  final failure = await PdfrxEntryFunctions.instance.compute(_write, (
    modulePath: Pdfrx.pdfiumModulePath,
    source: sourcePath,
    out: outPath,
    entries: entries,
    stamps: stamps,
    password: password,
  ));
  if (failure == null) return;
  final (step, code) = failure;
  if (step == 'permission') throw const FillingNotAllowed();
  throw pdfiumFailure(step, code, outPath: outPath, password: password);
}

// PDF permission bits (PDF 2.0, table 22): filling in is allowed by either.
const _permAnnotate = 0x20;
const _permFillIn = 0x100;
const _permModify = 0x8;

bool _canFill(int permissions) =>
    permissions & (_permAnnotate | _permFillIn) != 0;

typedef _ReadJob = ({
  String? modulePath,
  String source,
  String? password,
  int first,
  int? last,
});

typedef _WriteJob = ({
  String? modulePath,
  String source,
  String out,
  List<PdfFieldEntry> entries,
  List<PdfStamp> stamps,
  String? password,
});

pdfium_bindings.FPDF_DOCUMENT _load(
  pdfium_bindings.PDFium pdfium,
  String source,
  String? password,
  Arena arena,
) => pdfium.FPDF_LoadDocument(
  source.toNativeUtf8(allocator: arena).cast(),
  password == null ? nullptr : password.toNativeUtf8(allocator: arena).cast(),
);

PdfFormKind _kindOf(int type) => switch (type) {
  pdfium_bindings.FORMTYPE_ACRO_FORM => PdfFormKind.acroForm,
  pdfium_bindings.FORMTYPE_XFA_FULL => PdfFormKind.xfaOnly,
  pdfium_bindings.FORMTYPE_XFA_FOREGROUND => PdfFormKind.xfaWithFields,
  _ => PdfFormKind.none,
};

/// The form-filling environment PDFium needs for its form calls, with no
/// callbacks: PDFium checks each before calling it.
T _withForm<T>(
  pdfium_bindings.PDFium pdfium,
  pdfium_bindings.FPDF_DOCUMENT document,
  T Function(pdfium_bindings.FPDF_FORMHANDLE form) use,
) {
  final info = calloc<pdfium_bindings.FPDF_FORMFILLINFO>();
  info.ref.version = 1;
  final form = pdfium.FPDFDOC_InitFormFillEnvironment(document, info);
  try {
    return use(form);
  } finally {
    if (form != nullptr) pdfium.FPDFDOC_ExitFormFillEnvironment(form);
    calloc.free(info);
  }
}

/// A string PDFium writes as UTF-16 into a buffer: [get] is called once
/// for the length in bytes (with the closing zero), then to fill it.
String _wide(
  Arena arena,
  int Function(Pointer<pdfium_bindings.FPDF_WCHAR> buffer, int bytes) get,
) {
  final bytes = get(nullptr, 0);
  if (bytes <= 2) return '';
  final buffer = arena<Uint16>(bytes ~/ 2);
  get(buffer.cast(), bytes);
  return String.fromCharCodes(buffer.asTypedList(bytes ~/ 2 - 1));
}

Pointer<pdfium_bindings.FPDF_WCHAR> _toWide(String text, Arena arena) {
  final units = text.codeUnits;
  final wide = arena<Uint16>(units.length + 1);
  for (var i = 0; i < units.length; i++) {
    wide[i] = units[i];
  }
  wide[units.length] = 0;
  return wide.cast();
}

/// On pdfrx's worker isolate.
((String, int)?, PdfForm?) _read(_ReadJob job) {
  final pdfium = pdfium_bindings.getPdfium(modulePath: job.modulePath);
  return using((arena) {
    final document = _load(pdfium, job.source, job.password, arena);
    if (document == nullptr) {
      return (('load', pdfium.FPDF_GetLastError()), null);
    }
    try {
      final kind = _kindOf(pdfium.FPDF_GetFormType(document));
      if (kind == PdfFormKind.none) return (null, PdfForm.none);
      final allowed = _canFill(pdfium.FPDF_GetDocPermissions(document));
      if (kind == PdfFormKind.xfaOnly) {
        return (
          null,
          PdfForm(kind: kind, widgets: const [], fillingAllowed: allowed),
        );
      }
      final count = pdfium.FPDF_GetPageCount(document);
      final last = math.min(job.last ?? count, count);
      final widgets = _withForm(pdfium, document, (form) {
        final found = <PdfFormWidget>[];
        for (var number = math.max(1, job.first); number <= last; number++) {
          final page = pdfium.FPDF_LoadPage(document, number - 1);
          if (page == nullptr) continue;
          // Without this PDFium has no widgets for the page, and some
          // answers (a round button's value, the text size) are empty.
          pdfium.FORM_OnAfterLoadPage(page, form);
          try {
            found.addAll(_widgetsOf(pdfium, form, page, number, arena));
          } finally {
            pdfium.FORM_OnBeforeClosePage(page, form);
            pdfium.FPDF_ClosePage(page);
          }
        }
        return found;
      });
      return (
        null,
        PdfForm(kind: kind, widgets: widgets, fillingAllowed: allowed),
      );
    } finally {
      pdfium.FPDF_CloseDocument(document);
    }
  });
}

const _hidden =
    pdfium_bindings.FPDF_ANNOT_FLAG_HIDDEN |
    pdfium_bindings.FPDF_ANNOT_FLAG_NOVIEW;

List<PdfFormWidget> _widgetsOf(
  pdfium_bindings.PDFium pdfium,
  pdfium_bindings.FPDF_FORMHANDLE form,
  pdfium_bindings.FPDF_PAGE page,
  int number,
  Arena arena,
) {
  final widgets = <PdfFormWidget>[];
  // pdfrx measures from the visible box's corner.
  final box = arena<pdfium_bindings.FS_RECTF>();
  if (pdfium.FPDF_GetPageBoundingBox(page, box) == 0) return widgets;
  final shiftX = box.ref.left, shiftY = box.ref.bottom;
  final count = pdfium.FPDFPage_GetAnnotCount(page);
  for (var index = 0; index < count; index++) {
    final annot = pdfium.FPDFPage_GetAnnot(page, index);
    if (annot == nullptr) continue;
    try {
      if (pdfium.FPDFAnnot_GetSubtype(annot) !=
          pdfium_bindings.FPDF_ANNOT_WIDGET) {
        continue;
      }
      if (pdfium.FPDFAnnot_GetFlags(annot) & _hidden != 0) continue;
      final rect = arena<pdfium_bindings.FS_RECTF>();
      if (pdfium.FPDFAnnot_GetRect(annot, rect) == 0) continue;
      final r = rect.ref;
      final left = math.min(r.left, r.right) - shiftX;
      final right = math.max(r.left, r.right) - shiftX;
      final bottom = math.min(r.top, r.bottom) - shiftY;
      final top = math.max(r.top, r.bottom) - shiftY;
      // A signature field with no place on the page (as in a PDF signed
      // without a picture) has nothing to fill in.
      if (right - left < 1 || top - bottom < 1) continue;
      final kind = switch (pdfium.FPDFAnnot_GetFormFieldType(form, annot)) {
        pdfium_bindings.FPDF_FORMFIELD_TEXTFIELD => PdfFieldKind.text,
        pdfium_bindings.FPDF_FORMFIELD_CHECKBOX => PdfFieldKind.checkBox,
        pdfium_bindings.FPDF_FORMFIELD_RADIOBUTTON => PdfFieldKind.radio,
        pdfium_bindings.FPDF_FORMFIELD_COMBOBOX => PdfFieldKind.comboBox,
        pdfium_bindings.FPDF_FORMFIELD_LISTBOX => PdfFieldKind.listBox,
        pdfium_bindings.FPDF_FORMFIELD_SIGNATURE => PdfFieldKind.signature,
        _ => PdfFieldKind.other,
      };
      final flags = pdfium.FPDFAnnot_GetFormFieldFlags(form, annot);
      final name = _wide(
        arena,
        (b, n) => pdfium.FPDFAnnot_GetFormFieldName(form, annot, b, n),
      );
      final label = _wide(
        arena,
        (b, n) => pdfium.FPDFAnnot_GetFormFieldAlternateName(form, annot, b, n),
      ).trim();
      final choice =
          kind == PdfFieldKind.comboBox || kind == PdfFieldKind.listBox;
      final options = <String>[];
      final selected = <int>[];
      if (choice) {
        final n = pdfium.FPDFAnnot_GetOptionCount(form, annot);
        for (var i = 0; i < n; i++) {
          options.add(
            _wide(
              arena,
              (b, len) =>
                  pdfium.FPDFAnnot_GetOptionLabel(form, annot, i, b, len),
            ),
          );
          if (pdfium.FPDFAnnot_IsOptionSelected(form, annot, i) != 0) {
            selected.add(i);
          }
        }
      }
      final button =
          kind == PdfFieldKind.checkBox || kind == PdfFieldKind.radio;
      final size = arena<Float>();
      final hasSize = pdfium.FPDFAnnot_GetFontSize(form, annot, size) != 0;
      widgets.add(
        PdfFormWidget(
          page: number,
          index: index,
          name: name,
          label: label.isEmpty ? null : label,
          kind: kind,
          rect: PdfRect(left, top, right, bottom),
          readOnly: flags & pdfium_bindings.FPDF_FORMFLAG_READONLY != 0,
          required: flags & pdfium_bindings.FPDF_FORMFLAG_REQUIRED != 0,
          multiline:
              kind == PdfFieldKind.text &&
              flags & pdfium_bindings.FPDF_FORMFLAG_TEXT_MULTILINE != 0,
          secret:
              kind == PdfFieldKind.text &&
              flags & pdfium_bindings.FPDF_FORMFLAG_TEXT_PASSWORD != 0,
          // PDFium breaks lines with "\r\n" or "\r".
          value: _wide(
            arena,
            (b, n) => pdfium.FPDFAnnot_GetFormFieldValue(form, annot, b, n),
          ).replaceAll('\r\n', '\n').replaceAll('\r', '\n'),
          checked: button && pdfium.FPDFAnnot_IsChecked(form, annot) != 0,
          exportValue: button
              ? _wide(
                  arena,
                  (b, n) => pdfium.FPDFAnnot_GetFormFieldExportValue(
                    form,
                    annot,
                    b,
                    n,
                  ),
                )
              : '',
          options: options,
          selected: selected,
          fontSize: hasSize ? size.value : 0,
        ),
      );
    } finally {
      pdfium.FPDFPage_CloseAnnot(annot);
    }
  }
  return widgets;
}

/// On pdfrx's worker isolate. Returns null when done, else the step that
/// failed and an error code.
(String, int)? _write(_WriteJob job) {
  final pdfium = pdfium_bindings.getPdfium(modulePath: job.modulePath);
  return using((arena) {
    final document = _load(pdfium, job.source, job.password, arena);
    if (document == nullptr) return ('load', pdfium.FPDF_GetLastError());
    try {
      final permissions = pdfium.FPDF_GetDocPermissions(document);
      if (job.entries.isNotEmpty && !_canFill(permissions)) {
        return ('permission', permissions);
      }
      if (job.stamps.isNotEmpty && permissions & _permModify == 0) {
        return ('permission', permissions);
      }
      final count = pdfium.FPDF_GetPageCount(document);
      final byPage = <int, List<PdfFieldEntry>>{};
      for (final entry in job.entries) {
        if (entry.page < 1 || entry.page > count) return ('pages', count);
        (byPage[entry.page] ??= []).add(entry);
      }
      final filled = _withForm(pdfium, document, (form) {
        if (form == nullptr) return ('form', 0);
        for (final MapEntry(key: number, value: entries) in byPage.entries) {
          final page = pdfium.FPDF_LoadPage(document, number - 1);
          if (page == nullptr) return ('page', number);
          pdfium.FORM_OnAfterLoadPage(page, form);
          try {
            for (final entry in entries) {
              final failed = _fill(pdfium, form, page, entry, arena);
              if (failed != null) return failed;
            }
          } finally {
            pdfium.FORM_OnBeforeClosePage(page, form);
            pdfium.FPDF_ClosePage(page);
          }
        }
        return null;
      });
      if (filled != null) return filled;
      return drawStampsPdfium(pdfium, document, job.stamps, arena) ??
          savePdfium(pdfium, document, job.out, arena);
    } finally {
      pdfium.FPDF_CloseDocument(document);
    }
  });
}

/// Fills one field as someone would: focus it, then type, tick or choose.
/// PDFium then draws the field's new look into the PDF itself, so every app
/// shows it.
(String, int)? _fill(
  pdfium_bindings.PDFium pdfium,
  pdfium_bindings.FPDF_FORMHANDLE form,
  pdfium_bindings.FPDF_PAGE page,
  PdfFieldEntry entry,
  Arena arena,
) {
  final annot = pdfium.FPDFPage_GetAnnot(page, entry.index);
  if (annot == nullptr) return ('field', entry.index);
  try {
    final name = _wide(
      arena,
      (b, n) => pdfium.FPDFAnnot_GetFormFieldName(form, annot, b, n),
    );
    // The file changed since it was read: never fill the wrong field.
    if (name != entry.name) return ('field', entry.index);
    if (pdfium.FORM_SetFocusedAnnot(form, annot) == 0) {
      return ('focus', entry.index);
    }
    switch (entry) {
      case PdfTextEntry(:final text):
        pdfium.FORM_SelectAllText(form, page);
        // PDFium's fields break lines at a carriage return.
        pdfium.FORM_ReplaceSelection(
          form,
          page,
          _toWide(text.replaceAll('\r\n', '\r').replaceAll('\n', '\r'), arena),
        );
      case PdfCheckEntry(:final checked):
        if ((pdfium.FPDFAnnot_IsChecked(form, annot) != 0) != checked) {
          // A space turns a tick box or round button over, as on a computer.
          pdfium.FORM_OnChar(form, page, 0x20, 0);
        }
      case PdfChoiceEntry(:final option):
        if (pdfium.FORM_SetIndexSelected(form, page, option, 1) == 0) {
          return ('choose', entry.index);
        }
    }
    pdfium.FORM_ForceToKillFocus(form);
    if (entry case PdfCheckEntry(:final checked)
        when (pdfium.FPDFAnnot_IsChecked(form, annot) != 0) != checked) {
      return ('tick', entry.index);
    }
    return null;
  } finally {
    pdfium.FPDFPage_CloseAnnot(annot);
  }
}
