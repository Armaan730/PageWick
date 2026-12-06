import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';

/// What a finger does while drawing.
enum PenTool { pen, eraser }

/// The pen's colours: dark enough to read on white paper, each still itself
/// on a Night page (which keeps hues).
enum PenColour {
  black(Color(0xFF202124)),
  blue(Color(0xFF1E6FD9)),
  red(Color(0xFFD93A2B)),
  green(Color(0xFF1E8E3E)),
  orange(Color(0xFFE37400));

  const PenColour(this.color);
  final Color color;

  String label(AppLocalizations l10n) => switch (this) {
    black => l10n.penBlack,
    blue => l10n.penBlue,
    red => l10n.penRed,
    green => l10n.penGreen,
    orange => l10n.penOrange,
  };
}

/// The pen's widths, in PDF points: about 1, 2 and 4 dp on a phone with the
/// page fitted to its width, growing as the page is zoomed.
enum PenWidth {
  fine(1.5),
  medium(3),
  bold(6);

  const PenWidth(this.points);
  final double points;

  String label(AppLocalizations l10n) => switch (this) {
    fine => l10n.penFine,
    medium => l10n.penMedium,
    bold => l10n.penBold,
  };
}

class Pen {
  const Pen({
    this.tool = PenTool.pen,
    this.colour = PenColour.black,
    this.width = PenWidth.medium,
  });

  final PenTool tool;
  final PenColour colour;
  final PenWidth width;

  Pen copyWith({PenTool? tool, PenColour? colour, PenWidth? width}) => Pen(
    tool: tool ?? this.tool,
    colour: colour ?? this.colour,
    width: width ?? this.width,
  );
}

/// The pen as last set, for every document until the app closes.
class PenController extends Notifier<Pen> {
  @override
  Pen build() => const Pen();

  void setTool(PenTool tool) => state = state.copyWith(tool: tool);

  /// Choosing a colour or width means drawing, so it picks up the pen.
  void setColour(PenColour colour) =>
      state = state.copyWith(colour: colour, tool: PenTool.pen);

  void setWidth(PenWidth width) =>
      state = state.copyWith(width: width, tool: PenTool.pen);
}

final penProvider = NotifierProvider<PenController, Pen>(PenController.new);
