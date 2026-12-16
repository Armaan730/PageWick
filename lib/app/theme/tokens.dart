import 'package:material_ui/material_ui.dart';

/// The two looks the user can pick in Settings → Appearance.
enum AppStyle {
  /// Green and brass on warm paper, serif headings (the default).
  blotter,

  /// Plain Material 3, built from one seed colour.
  material,
}

/// The colours the Material style can be built from. Material 3 makes the
/// whole light and dark palette from the one [seed].
enum MaterialColour {
  brown(Color(0xFF7A5230)), // candle-wood, the default
  slate(Color(0xFF4F6D8F)),
  teal(Color(0xFF2F6F73)),
  mist(Color(0xFF5F7C8A)),
  sage(Color(0xFF6B8F71)),
  dusk(Color(0xFF5A5F9A));

  const MaterialColour(this.seed);

  final Color seed;
}

/// How Material turns that colour into a palette.
enum MaterialScheme {
  tonalSpot(DynamicSchemeVariant.tonalSpot), // Flutter's default, and ours
  neutral(DynamicSchemeVariant.neutral),
  vibrant(DynamicSchemeVariant.vibrant),
  expressive(DynamicSchemeVariant.expressive),
  fidelity(DynamicSchemeVariant.fidelity),
  monochrome(DynamicSchemeVariant.monochrome);

  const MaterialScheme(this.variant);

  final DynamicSchemeVariant variant;
}

/// Every colour, size, radius and timing the app uses lives here, so the
/// look can be changed in one file (PLAN.md, Phase 6).
abstract final class Tokens {
  // ---- Spacing (logical pixels) ------------------------------------------

  static const double space1 = 4;
  static const double space2 = 8;
  static const double space3 = 12;
  static const double space4 = 16;
  static const double space6 = 24;
  static const double space8 = 32;

  static const double iconHero = 64;

  // ---- Material style ----------------------------------------------------

  /// The Material style's typeface, for all its text: Atkinson Hyperlegible,
  /// designed by the Braille Institute so that similar letters (I l 1,
  /// O 0, b d) are told apart easily. Bundled in assets/fonts (SIL Open Font
  /// License). It comes in Regular and Bold; Material's medium weight (500)
  /// falls back to Regular.
  static const String materialFont = 'Atkinson Hyperlegible';

  // ---- Desk blotter style ------------------------------------------------

  static const Color blotterGreen = Color(0xFF29443A);
  static const Color blotterBrass = Color(0xFFC9A24A);

  /// Brass for thin marks on light paper (tab underline, progress), where
  /// [blotterBrass] would be too faint (2.1:1; this is 3.6:1).
  static const Color blotterBrassDeep = Color(0xFF9A7A2C);

  static const blotterLight = BlotterPalette(
    frame: blotterGreen,
    onFrame: Color(0xFFF3F0E8),
    paper: Color(0xFFF3F0E8),
    paperLowest: Color(0xFFFBF9F4),
    paperLow: Color(0xFFEEEBE2),
    paperMid: Color(0xFFE9E6DC),
    paperHigh: Color(0xFFE3E0D5),
    paperHighest: Color(0xFFDDDACE),
    ink: Color(0xFF1C211E),
    inkSoft: Color(0xFF50564F),
    primary: blotterGreen,
    onPrimary: Color(0xFFF3F0E8),
    primaryContainer: Color(0xFFD6E2D9),
    onPrimaryContainer: Color(0xFF10241B),
    secondary: Color(0xFF7C6020),
    onSecondary: Color(0xFFFFFFFF),
    secondaryContainer: Color(0xFFEFE2BF),
    onSecondaryContainer: Color(0xFF2F2406),
    mark: blotterBrassDeep,
    outline: Color(0xFF7A7F76),
    outlineVariant: Color(0xFFD3CFC2),
    error: Color(0xFFA3392B),
  );

  static const blotterDark = BlotterPalette(
    frame: Color(0xFF1E2B26),
    onFrame: Color(0xFFE4E1D8),
    paper: Color(0xFF131715),
    paperLowest: Color(0xFF0E1210),
    paperLow: Color(0xFF181D1A),
    paperMid: Color(0xFF1C211E),
    paperHigh: Color(0xFF232925),
    paperHighest: Color(0xFF2B312D),
    ink: Color(0xFFE4E1D8),
    inkSoft: Color(0xFFA8ADA4),
    primary: Color(0xFF9CC7B0),
    onPrimary: Color(0xFF0E2A1E),
    primaryContainer: blotterGreen,
    onPrimaryContainer: Color(0xFFD2E8DA),
    secondary: Color(0xFFD9B866),
    onSecondary: Color(0xFF2E2305),
    secondaryContainer: Color(0xFF4A3C17),
    onSecondaryContainer: Color(0xFFF2E0AE),
    mark: blotterBrass,
    outline: Color(0xFF868C84),
    outlineVariant: Color(0xFF3A403C),
    error: Color(0xFFF2B8AE),
  );

  /// The reader's "desk" around the pages: a shade darker than the frame,
  /// so the pages lie on the blotter and the bars still read as edges.
  static const Color blotterDeskLight = Color(0xFF22382F);
  static const Color blotterDeskDark = Color(0xFF141C19);

  /// Serif for headings and document names in the blotter style. Bundled in
  /// assets/fonts (SIL Open Font License; made by tool/make_fonts.py).
  static const String serif = 'Literata';

  // ---- Layout ------------------------------------------------------------

  /// Lists, settings and text never get wider than this; on a tablet or in
  /// landscape they sit centred, so lines and progress bars stay short.
  static const double readableWidth = 720;

  // ---- Shapes ------------------------------------------------------------

  /// Blotter corners: small and firm, like paper and card stock.
  static const double blotterRadius = 10;
  static const double blotterRadiusLarge = 16;

  /// Recent thumbnails are pages, so their corners stay almost square.
  static const double thumbnailRadius = 2;

  // ---- Motion ------------------------------------------------------------
  // Short and decelerating: things arrive quickly and settle, never bounce.
  // Off when the system's "Remove animations" setting is on.

  static const Duration pageEnter = Duration(milliseconds: 280);
  static const Duration pageExit = Duration(milliseconds: 220);
  static const Duration themeChange = Duration(milliseconds: 300);

  /// The reader's bars sliding in and out on a tap.
  static const Duration barSlide = Duration(milliseconds: 200);

  /// The page rail fades out this long after the page stops changing.
  static const Duration railHideDelay = Duration(milliseconds: 1500);
  static const Duration railFade = Duration(milliseconds: 180);

  static const Curve enterCurve = Easing.emphasizedDecelerate;
  static const Curve exitCurve = Easing.emphasizedAccelerate;
}

/// One light or dark set of blotter colours.
class BlotterPalette {
  const BlotterPalette({
    required this.frame,
    required this.onFrame,
    required this.paper,
    required this.paperLowest,
    required this.paperLow,
    required this.paperMid,
    required this.paperHigh,
    required this.paperHighest,
    required this.ink,
    required this.inkSoft,
    required this.primary,
    required this.onPrimary,
    required this.primaryContainer,
    required this.onPrimaryContainer,
    required this.secondary,
    required this.onSecondary,
    required this.secondaryContainer,
    required this.onSecondaryContainer,
    required this.mark,
    required this.outline,
    required this.outlineVariant,
    required this.error,
  });

  /// The green "leather" around the paper: the top bar and its tabs.
  /// Brass marks on it use [Tokens.blotterBrass] (4.4:1 and up).
  final Color frame;
  final Color onFrame;

  /// The page background, and raised layers from lowest to highest.
  final Color paper;
  final Color paperLowest;
  final Color paperLow;
  final Color paperMid;
  final Color paperHigh;
  final Color paperHighest;

  /// Main text, and secondary text.
  final Color ink;
  final Color inkSoft;

  final Color primary;
  final Color onPrimary;
  final Color primaryContainer;
  final Color onPrimaryContainer;

  /// Brass, dark enough for text and icons.
  final Color secondary;
  final Color onSecondary;
  final Color secondaryContainer;
  final Color onSecondaryContainer;

  /// Brass for thin lines: the selected tab and reading progress.
  final Color mark;

  final Color outline;
  final Color outlineVariant;
  final Color error;
}
