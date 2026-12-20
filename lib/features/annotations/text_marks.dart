import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../app/theme/page_colour.dart';
import '../../core/storage/database.dart';
import '../../core/storage/tables.dart';
import 'annotation_geometry.dart';

/// The kinds made by marking text (the others are notes and drawings).
const textMarkKinds = {
  AnnotationKind.highlight,
  AnnotationKind.underline,
  AnnotationKind.strikeout,
};

/// The colour each kind starts in. Recolouring comes with editing.
Color defaultMarkColor(AnnotationKind kind) => switch (kind) {
  AnnotationKind.underline => const Color(0xFF1E6FD9),
  AnnotationKind.strikeout => const Color(0xFFD93A2B),
  _ => const Color(0xFFFFDD55),
};

/// A highlight, underline or strikethrough, decoded once and ready to draw.
class TextMark {
  const TextMark({
    required this.id,
    required this.kind,
    required this.color,
    required this.lines,
  });

  TextMark.of(Annotation annotation)
    : this(
        id: annotation.id,
        kind: annotation.kind,
        color: Color(annotation.color),
        lines: decodeLines(annotation.geometry),
      );

  final int id;
  final AnnotationKind kind;
  final Color color;

  /// The lines of marked text, in PDF page coordinates.
  final List<TextLine> lines;
}

/// The text marks of a document, by page number, for the painter.
Map<int, List<TextMark>> textMarksByPage(Iterable<Annotation> annotations) {
  final byPage = <int, List<TextMark>>{};
  for (final annotation in annotations) {
    if (!textMarkKinds.contains(annotation.kind)) continue;
    (byPage[annotation.page] ??= []).add(TextMark.of(annotation));
  }
  return byPage;
}

/// Draws [marks] on a page shown at [pageRect] (the viewer's page paint
/// callback). Lines are worked out in PDF coordinates before mapping, so they
/// follow the text on a rotated view.
///
/// Highlights multiply with the page, so the text stays as dark as it was.
/// On a Night page (light text on dark) multiplying would hide them, so
/// there they are see-through instead. Lines go through the page's colour
/// ([pageColour]) like pen strokes: a black one turns light on a Night page.
void paintTextMarks(
  Canvas canvas,
  Rect pageRect,
  PdfPage page,
  List<TextMark> marks, {
  required PageColour pageColour,
}) {
  for (final mark in marks) {
    final paint = Paint();
    if (mark.kind != AnnotationKind.highlight) {
      paint.color = pageColour.apply(mark.color);
    } else {
      paint.color = mark.color;
      if (pageColour.isDark) {
        paint.color = mark.color.withValues(alpha: 0.45);
      } else {
        paint.blendMode = BlendMode.multiply;
      }
    }
    for (final line in mark.lines) {
      final box = switch (mark.kind) {
        AnnotationKind.underline => underlineOf(line),
        AnnotationKind.strikeout => strikeoutOf(line),
        _ => line.box,
      };
      canvas.drawRect(
        box.toRectInDocument(page: page, pageRect: pageRect),
        paint,
      );
    }
  }
}

/// How thick an underline or strikethrough is on text as tall as [upright],
/// in points.
double _thickness(PdfRect upright) =>
    (upright.height * 0.07).clamp(0.6, 3.0).toDouble();

/// A line under the text of [line], whichever way it reads on the page.
PdfRect underlineOf(TextLine line) {
  final box = line.upright;
  final t = _thickness(box);
  return TextLine.fromUpright(
    PdfRect(box.left, box.bottom + t, box.right, box.bottom),
    line.turns,
  ).box;
}

/// A line through the middle of the text of [line].
PdfRect strikeoutOf(TextLine line) {
  final box = line.upright;
  final t = _thickness(box);
  final middle = box.bottom + box.height / 2;
  return TextLine.fromUpright(
    PdfRect(box.left, middle + t / 2, box.right, middle - t / 2),
    line.turns,
  ).box;
}
