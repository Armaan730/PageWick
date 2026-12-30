import 'dart:ui';

/// The colour the Windows app marks things with: buttons, links and what's
/// chosen. One for the light theme and one for the dark.
typedef WindowsAccent = ({Color light, Color dark});

/// The blue Windows comes with.
const WindowsAccent windowsBlue = (
  light: Color(0xFF0067C0),
  dark: Color(0xFF4CC2FF),
);

/// The accent from the seven shades Windows makes of the colour chosen in
/// its Settings, lightest first. Its own apps use the fifth on light and the
/// second on dark; where that one can't be read as text (a yellow on white),
/// the next one further from the background is taken.
WindowsAccent windowsAccentFrom(List<Color> shades) {
  Color readable(Iterable<Color> shades, Color background) => shades.firstWhere(
    (shade) => contrastRatio(shade, background) >= 4.5,
    orElse: () => shades.last,
  );
  return (
    light: readable([
      ...shades.skip(4),
      const Color(0xFF1A1A1A),
    ], const Color(0xFFEAEDF1)),
    dark: readable([
      ...shades.take(2).toList().reversed,
      const Color(0xFFFFFFFF),
    ], const Color(0xFF3A3D43)),
  );
}

/// How far apart two colours are, from 1 to 21 (WCAG).
double contrastRatio(Color a, Color b) {
  final (x, y) = (a.computeLuminance(), b.computeLuminance());
  return x > y ? (x + .05) / (y + .05) : (y + .05) / (x + .05);
}
