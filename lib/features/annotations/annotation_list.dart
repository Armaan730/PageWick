import 'dart:math' as math;

import 'package:intl/intl.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../core/storage/database.dart';
import '../../core/storage/tables.dart';
import '../../l10n/app_localizations.dart';
import 'annotation_geometry.dart';
import 'ink.dart';

/// One line of the annotations list: what it is, where, and its words.
class AnnotationEntry {
  const AnnotationEntry({
    required this.id,
    required this.page,
    required this.kind,
    required this.color,
    required this.area,
    this.quote,
    this.note,
  });

  final int id;
  final int page;
  final AnnotationKind kind;
  final int color;

  /// What it covers on its page, in PDF coordinates: the reader shows this
  /// when the entry is chosen.
  final PdfRect area;

  /// The marked text, when the PDF allowed copying it.
  final String? quote;

  /// The words of a note.
  final String? note;
}

/// Half the side of the area shown for a note (PDF points).
const _noteReach = 24.0;

/// The annotations as list entries, by page and then from the top of the
/// page down (left to right on one line). One whose shape can't be read is
/// left out. A page's pen strokes of one colour are one entry, "Drawing",
/// covering them all: a drawing is many strokes, and a line for each would
/// bury the rest. (By colour too, so the colour filter can pick them out.)
List<AnnotationEntry> annotationEntries(Iterable<Annotation> annotations) {
  final entries = <AnnotationEntry>[];
  final drawings = <(int, int), AnnotationEntry>{};
  for (final a in annotations) {
    final area = _areaOf(a);
    if (area == null) continue;
    if (a.kind == AnnotationKind.ink) {
      final key = (a.page, a.color);
      final drawing = drawings[key];
      drawings[key] = AnnotationEntry(
        id: drawing == null ? a.id : math.min(drawing.id, a.id),
        page: a.page,
        kind: AnnotationKind.ink,
        color: a.color,
        area: drawing == null ? area : drawing.area.merge(area),
      );
      continue;
    }
    entries.add(
      AnnotationEntry(
        id: a.id,
        page: a.page,
        kind: a.kind,
        color: a.color,
        area: area,
        quote: _blankToNull(a.quote),
        note: _blankToNull(a.note),
      ),
    );
  }
  entries
    ..addAll(drawings.values)
    ..sort((a, b) {
      if (a.page != b.page) return a.page.compareTo(b.page);
      // PDF coordinates grow upwards, so a higher top comes first.
      final down = b.area.top.compareTo(a.area.top);
      if (down != 0) return down;
      final across = a.area.left.compareTo(b.area.left);
      return across != 0 ? across : a.id.compareTo(b.id);
    });
  return entries;
}

PdfRect? _areaOf(Annotation a) {
  if (a.kind == AnnotationKind.ink) {
    final shape = decodeInk(a.geometry);
    return shape == null ? null : inkBounds(shape);
  }
  if (a.kind == AnnotationKind.note) {
    final point = decodePoint(a.geometry);
    if (point == null) return null;
    return PdfRect(
      point.x - _noteReach,
      point.y + _noteReach,
      point.x + _noteReach,
      point.y - _noteReach,
    );
  }
  final lines = decodeLines(a.geometry);
  if (lines.isEmpty) return null;
  return lines.map((line) => line.box).reduce((all, box) => all.merge(box));
}

String? _blankToNull(String? text) {
  final trimmed = text?.trim();
  return trimmed == null || trimmed.isEmpty ? null : trimmed;
}

/// The name of a kind, as the list and the export show it.
String annotationKindName(AppLocalizations l10n, AnnotationKind kind) =>
    switch (kind) {
      AnnotationKind.highlight => l10n.markHighlight,
      AnnotationKind.underline => l10n.markUnderline,
      AnnotationKind.strikeout => l10n.markStrikeout,
      AnnotationKind.note => l10n.noteTitle,
      AnnotationKind.ink => l10n.annotationDrawing,
    };

/// The marked text on one line, in quotation marks: a highlight over
/// several lines is one passage, so its line breaks go.
String quoted(AppLocalizations l10n, String quote) =>
    l10n.annotationQuote(quote.replaceAll(RegExp(r'\s*\n\s*'), ' '));

/// The annotations as a file for people to read: Markdown ([markdown]) or
/// plain text. Each page is a heading with a list under it.
String exportAnnotations(
  List<AnnotationEntry> entries, {
  required String documentName,
  required DateTime at,
  required AppLocalizations l10n,
  required bool markdown,
}) {
  final date = DateFormat.yMMMMd(l10n.localeName).format(at);
  final heading = l10n.exportHeading(documentName);
  final out = StringBuffer();
  if (markdown) {
    out
      ..writeln('# ${_escape(heading)}')
      ..writeln();
  } else {
    out.writeln(heading);
  }
  out.writeln(l10n.exportedOn(date));
  int? page;
  for (final entry in entries) {
    if (entry.page != page) {
      page = entry.page;
      out
        ..writeln()
        ..writeln(
          markdown
              ? '## ${l10n.bookmarkPage(page)}\n'
              : l10n.bookmarkPage(page),
        );
    }
    final name = annotationKindName(l10n, entry.kind);
    final words = [
      if (entry.quote case final quote?) quoted(l10n, quote),
      ?entry.note,
    ].join('\n');
    final label = markdown ? '**${_escape(name)}**' : name;
    final body = markdown ? _escape(words) : words;
    final lines = body.split('\n');
    out.writeln(
      words.isEmpty ? '- $label' : '- ${l10n.exportItem(label, lines.first)}',
    );
    // Further lines (a note's own line breaks) stay inside the item.
    for (final line in lines.skip(1)) {
      out.writeln(line.isEmpty ? '' : '  ${markdown ? _block(line) : line}');
    }
  }
  return out.toString();
}

/// Characters that would turn plain words into Markdown formatting.
final _special = RegExp(r'([\\`*_<>\[\]])');

String _escape(String text) =>
    text.replaceAllMapped(_special, (m) => '\\${m[1]}');

/// A line that would start a heading, quote or list keeps its first
/// character as text.
String _block(String line) =>
    RegExp(r'^(#|>|[-+=]|\d+[.)])').hasMatch(line) ? '\\$line' : line;
