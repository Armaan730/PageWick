import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../core/storage/database.dart';
import '../../core/storage/tables.dart';
import '../../l10n/app_localizations.dart';
import 'annotation_geometry.dart';

/// The colour of a new sticky note.
const defaultNoteColor = Color(0xFFFFD54F);

/// A sticky note, decoded once, ready to show on its page.
class NoteMark {
  const NoteMark({
    required this.id,
    required this.point,
    required this.color,
    required this.text,
  });

  final int id;

  /// Where the note sits: the middle of its icon, in PDF page coordinates.
  final PdfPoint point;
  final Color color;
  final String text;
}

/// The notes of a document, by page number. A note whose position can't be
/// read is left out rather than shown in the wrong place.
Map<int, List<NoteMark>> notesByPage(Iterable<Annotation> annotations) {
  final byPage = <int, List<NoteMark>>{};
  for (final annotation in annotations) {
    if (annotation.kind != AnnotationKind.note) continue;
    final point = decodePoint(annotation.geometry);
    if (point == null) continue;
    (byPage[annotation.page] ??= []).add(
      NoteMark(
        id: annotation.id,
        point: point,
        color: Color(annotation.color),
        text: annotation.note ?? '',
      ),
    );
  }
  return byPage;
}

/// Where a new note goes when it can't be tapped into place (with TalkBack):
/// near the top left corner of [page], inside its margin.
PdfPoint cornerNotePoint(PdfPage page) {
  // The corner of the page as it's shown, turned back into PDF coordinates,
  // so it's the top left on screen even when the view is rotated.
  const inset = 36.0; // half an inch
  return const Offset(inset, inset).toPdfPoint(page: page);
}

/// The note icons of one page, for the viewer's `pageOverlaysBuilder`.
/// [pageRect] is where the page is on screen, so the icons keep their size
/// at any zoom.
List<Widget> noteIcons(
  PdfPage page,
  Rect pageRect,
  List<NoteMark> notes, {
  required ValueChanged<NoteMark> onOpen,
}) => [
  for (final note in notes)
    if (note.point.toOffset(page: page, scaledPageSize: pageRect.size)
        case final at)
      Positioned(
        key: ValueKey(note.id),
        left: at.dx - NoteIcon.size / 2,
        top: at.dy - NoteIcon.size / 2,
        width: NoteIcon.size,
        height: NoteIcon.size,
        child: NoteIcon(note: note, onOpen: () => onOpen(note)),
      ),
];

/// A sticky note on the page. The viewer passes it taps
/// (`PdfOverlayInteractionRegion`), so scrolling, zooming and selecting text
/// still work over it.
class NoteIcon extends StatelessWidget {
  const NoteIcon({super.key, required this.note, required this.onOpen});

  /// The touch target; the icon inside is smaller.
  static const size = 48.0;

  final NoteMark note;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    // Its own node: otherwise the label merges into the viewer's, and
    // TalkBack's focus box covers the whole screen.
    return Semantics(
      container: true,
      button: true,
      label: l10n.noteLabel(note.text),
      onTap: onOpen,
      excludeSemantics: true,
      child: PdfOverlayInteractionRegion(
        onTap: (_) {
          onOpen();
          return true;
        },
        child: Center(
          child: Icon(
            Icons.sticky_note_2,
            size: 28,
            color: note.color,
            shadows: const [
              Shadow(
                color: Color(0x66000000),
                blurRadius: 3,
                offset: Offset(0, 1),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
