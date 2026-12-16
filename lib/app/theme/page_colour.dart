import 'package:material_ui/material_ui.dart';

/// How PDF pages are coloured in the reader. Chosen in the reader or in
/// Settings → Reading; applies to every document.
///
/// Each mode is one colour matrix, given to pdfrx as `pageImageColorFilter`:
/// it recolours the rendered pages only, not search highlights or the
/// app's own controls, and changing it repaints without reloading.
enum PageColour {
  /// The PDF's own colours.
  normal(null, null),

  /// A dimmer, plain grey sheet: less glare than white, without a tint.
  grey(Color(0xFFD8D8D5), Color(0xFF262726)),

  /// Warm paper and brown ink. Each channel is mapped from black→[ink] to
  /// white→[paper], so colour pictures stay recognisable, only warmer.
  sepia(Color(0xFFF4EAD5), Color(0xFF3A2E22)),

  /// Pale green paper and deep green ink, mapped like [sepia].
  green(Color(0xFFDBE7D3), Color(0xFF22301F)),

  /// Dark paper and soft light ink. Light and dark swap but hues are kept
  /// (inverted, then turned half way round the colour wheel), so a red
  /// line in a chart stays red instead of turning cyan.
  night(Color(0xFF1D201E), Color(0xFFD6D2C8)),

  /// As [night], on true black.
  black(Color(0xFF000000), Color(0xFFC4C1B8));

  const PageColour(this.paper, this.ink);

  /// Where white goes (the page), and where black goes (the text).
  /// Null for [normal].
  final Color? paper;
  final Color? ink;

  /// Light text on dark paper.
  bool get isDark => this == night || this == black;

  /// The 4×5 matrix for [ColorFilter.matrix]: rows R, G, B, A; columns R,
  /// G, B, A and an offset in 0–255. Null for [normal].
  List<double>? get matrix => switch (this) {
    normal => null,
    grey || sepia || green => _channelRamp(ink!, paper!),
    night || black => _hueKeepingInvert(paper!, ink!),
  };

  ColorFilter? get filter => switch (matrix) {
    final m? => ColorFilter.matrix(m),
    null => null,
  };

  /// What [colour] looks like after the filter (used by tests and by the
  /// swatches in the page-colour sheet).
  Color apply(Color colour) {
    final m = matrix;
    if (m == null) return colour;
    final x = [colour.r * 255, colour.g * 255, colour.b * 255, colour.a * 255];
    double row(int r) =>
        (m[r * 5] * x[0] +
                m[r * 5 + 1] * x[1] +
                m[r * 5 + 2] * x[2] +
                m[r * 5 + 3] * x[3] +
                m[r * 5 + 4])
            .clamp(0, 255);
    return Color.from(
      alpha: row(3) / 255,
      red: row(0) / 255,
      green: row(1) / 255,
      blue: row(2) / 255,
    );
  }
}

List<double> _channels(Color c) => [c.r * 255, c.g * 255, c.b * 255];

/// Each channel on its own: 0 → [dark], 255 → [light].
List<double> _channelRamp(Color dark, Color light) {
  final d = _channels(dark);
  final l = _channels(light);
  double k(int c) => (l[c] - d[c]) / 255;
  return [
    k(0), 0, 0, 0, d[0], //
    0, k(1), 0, 0, d[1],
    0, 0, k(2), 0, d[2],
    0, 0, 0, 1, 0,
  ];
}

/// A 180° hue rotation (the standard luminance-keeping one, as in SVG's
/// feColorMatrix). Each row adds up to 1, so grey stays grey.
const _hueHalfTurn = [
  [-0.574, 1.430, 0.144],
  [0.426, 0.430, 0.144],
  [0.426, 1.430, -0.856],
];

/// Inverts lightness but keeps hue: white → [paper], black → [ink].
/// Per channel c: out = ink − k·(H·x), with k = (ink − paper) / 255.
List<double> _hueKeepingInvert(Color paper, Color ink) {
  final p = _channels(paper);
  final i = _channels(ink);
  final rows = <double>[];
  for (var c = 0; c < 3; c++) {
    final k = (i[c] - p[c]) / 255;
    final h = _hueHalfTurn[c];
    rows.addAll([-k * h[0], -k * h[1], -k * h[2], 0, i[c]]);
  }
  rows.addAll([0, 0, 0, 1, 0]);
  return rows;
}
