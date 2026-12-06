import 'package:material_ui/material_ui.dart';

import '../../core/storage/tables.dart';
import '../../l10n/app_localizations.dart';
import 'pen.dart';

/// A colour an annotation can be, with its name for menus and TalkBack.
class NamedColour {
  const NamedColour(this.color, this.name);

  final Color color;
  final String Function(AppLocalizations l10n) name;
}

/// Light colours, for highlights: the text under them stays readable. The
/// first is the colour new highlights start in.
final highlightColours = [
  NamedColour(const Color(0xFFFFDD55), (l) => l.colourYellow),
  NamedColour(const Color(0xFF9BE07A), (l) => l.penGreen),
  NamedColour(const Color(0xFF8CC8FF), (l) => l.penBlue),
  NamedColour(const Color(0xFFFF9EC7), (l) => l.colourPink),
  NamedColour(const Color(0xFFFFB45C), (l) => l.penOrange),
];

/// Ink colours, for lines: underlines, strikethroughs and the pen.
final lineColours = [
  for (final pen in PenColour.values)
    NamedColour(pen.color, (l) => pen.label(l)),
];

/// The colours [kind] can be changed to. Empty for notes, which keep theirs.
List<NamedColour> coloursFor(AnnotationKind kind) => switch (kind) {
  AnnotationKind.highlight => highlightColours,
  AnnotationKind.underline ||
  AnnotationKind.strikeout ||
  AnnotationKind.ink => lineColours,
  AnnotationKind.note => const [],
};

/// The name of [color], or a general word for a colour not on either list.
String colourName(AppLocalizations l10n, Color color) {
  for (final named in [...highlightColours, ...lineColours]) {
    if (named.color.toARGB32() == color.toARGB32()) return named.name(l10n);
  }
  return l10n.colourOther;
}
