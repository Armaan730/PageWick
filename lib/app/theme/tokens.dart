import 'package:material_ui/material_ui.dart';

/// Every colour, size and spacing value the app uses lives here, so the
/// design phase (Phase 6) can restyle the app by editing one file.
abstract final class Tokens {
  /// Material 3 builds the whole light and dark palette from this one colour.
  static const Color seed = Color(0xFF7A5230); // candle-wood brown

  // Spacing scale, in logical pixels.
  static const double space1 = 4;
  static const double space2 = 8;
  static const double space3 = 12;
  static const double space4 = 16;
  static const double space6 = 24;
  static const double space8 = 32;

  static const double iconHero = 64;
}
