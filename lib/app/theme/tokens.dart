import 'package:material_ui/material_ui.dart';

/// The looks the user can pick in Settings → Appearance.
enum AppStyle {
  /// Green and brass on warm paper, serif headings (the default).
  blotter,

  /// Plain Material 3, built from one seed colour.
  material,

  /// Three bold colours and big round corners. It will take Desk blotter's
  /// place once every screen is redesigned (docs/decisions.md, 2026-12-24).
  expressive,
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

/// The Desk blotter style's leather, each with its own metal for the marks.
/// The paper, the lettering and the shapes are the same in all of them.
enum Leather {
  /// Green and brass, the default.
  green(
    light: BlotterPalette.light(
      leather: Tokens.blotterGreen,
      desk: Color(0xFF22382F),
      metal: Tokens.blotterBrass,
      mark: Tokens.blotterBrassDeep,
      primaryContainer: Color(0xFFD6E2D9),
      onPrimaryContainer: Color(0xFF10241B),
      secondary: Color(0xFF7C6020),
      secondaryContainer: Color(0xFFEFE2BF),
      onSecondaryContainer: Color(0xFF2F2406),
    ),
    dark: BlotterPalette.dark(
      leather: Tokens.blotterGreen,
      frame: Color(0xFF1E2B26),
      desk: Color(0xFF141C19),
      metal: Tokens.blotterBrass,
      paper: Color(0xFF131715),
      paperLowest: Color(0xFF0E1210),
      paperLow: Color(0xFF181D1A),
      paperMid: Color(0xFF1C211E),
      paperHigh: Color(0xFF232925),
      paperHighest: Color(0xFF2B312D),
      outlineVariant: Color(0xFF3A403C),
      primary: Color(0xFF9CC7B0),
      onPrimary: Color(0xFF0E2A1E),
      onPrimaryContainer: Color(0xFFD2E8DA),
      secondary: Color(0xFFD9B866),
      onSecondary: Color(0xFF2E2305),
      secondaryContainer: Color(0xFF4A3C17),
      onSecondaryContainer: Color(0xFFF2E0AE),
    ),
  ),

  /// Deep red and brass.
  oxblood(
    light: BlotterPalette.light(
      leather: Color(0xFF5A2328),
      desk: Color(0xFF4A1C21),
      metal: Tokens.blotterBrass,
      mark: Tokens.blotterBrassDeep,
      primaryContainer: Color(0xFFF0D9D7),
      onPrimaryContainer: Color(0xFF2E0D10),
      secondary: Color(0xFF7C6020),
      secondaryContainer: Color(0xFFEFE2BF),
      onSecondaryContainer: Color(0xFF2F2406),
    ),
    dark: BlotterPalette.dark(
      leather: Color(0xFF5A2328),
      frame: Color(0xFF351C1F),
      desk: Color(0xFF1E1214),
      metal: Tokens.blotterBrass,
      paper: Color(0xFF171313),
      paperLowest: Color(0xFF120E0E),
      paperLow: Color(0xFF1E1918),
      paperMid: Color(0xFF221C1C),
      paperHigh: Color(0xFF2A2423),
      paperHighest: Color(0xFF332C2B),
      outlineVariant: Color(0xFF423A39),
      primary: Color(0xFFE5B3B0),
      onPrimary: Color(0xFF3F1216),
      onPrimaryContainer: Color(0xFFF6D6D4),
      secondary: Color(0xFFD9B866),
      onSecondary: Color(0xFF2E2305),
      secondaryContainer: Color(0xFF4A3C17),
      onSecondaryContainer: Color(0xFFF2E0AE),
    ),
  ),

  /// Dark blue and silver.
  navy(
    light: BlotterPalette.light(
      leather: Color(0xFF24364F),
      desk: Color(0xFF1C2B40),
      metal: Color(0xFFBCC6D0),
      mark: Color(0xFF66727F),
      primaryContainer: Color(0xFFD8E1EE),
      onPrimaryContainer: Color(0xFF101D30),
      secondary: Color(0xFF55606B),
      secondaryContainer: Color(0xFFD9DFE6),
      onSecondaryContainer: Color(0xFF18212B),
    ),
    dark: BlotterPalette.dark(
      leather: Color(0xFF24364F),
      frame: Color(0xFF1A2638),
      desk: Color(0xFF111926),
      metal: Color(0xFFBCC6D0),
      paper: Color(0xFF121519),
      paperLowest: Color(0xFF0D1014),
      paperLow: Color(0xFF171B20),
      paperMid: Color(0xFF1B2026),
      paperHigh: Color(0xFF23282F),
      paperHighest: Color(0xFF2B3138),
      outlineVariant: Color(0xFF393E46),
      primary: Color(0xFFA9C3E6),
      onPrimary: Color(0xFF10263F),
      onPrimaryContainer: Color(0xFFD3E1F5),
      secondary: Color(0xFFBCC6D0),
      onSecondary: Color(0xFF1D262E),
      secondaryContainer: Color(0xFF37424E),
      onSecondaryContainer: Color(0xFFDBE4ED),
    ),
  ),

  /// Brown and copper.
  walnut(
    light: BlotterPalette.light(
      leather: Color(0xFF4E3524),
      desk: Color(0xFF3F2A1C),
      metal: Color(0xFFDD9763),
      mark: Color(0xFFA65F2E),
      primaryContainer: Color(0xFFEBDCCD),
      onPrimaryContainer: Color(0xFF2C1A0D),
      secondary: Color(0xFF8A4B22),
      secondaryContainer: Color(0xFFF3DAC7),
      onSecondaryContainer: Color(0xFF351805),
    ),
    dark: BlotterPalette.dark(
      leather: Color(0xFF4E3524),
      frame: Color(0xFF30231A),
      desk: Color(0xFF1C140F),
      metal: Color(0xFFDD9763),
      paper: Color(0xFF171412),
      paperLowest: Color(0xFF110F0D),
      paperLow: Color(0xFF1D1916),
      paperMid: Color(0xFF221E1A),
      paperHigh: Color(0xFF2A2521),
      paperHighest: Color(0xFF332D28),
      outlineVariant: Color(0xFF423B35),
      primary: Color(0xFFDFBD9F),
      onPrimary: Color(0xFF3A220F),
      onPrimaryContainer: Color(0xFFF1DBC6),
      secondary: Color(0xFFE3A374),
      onSecondary: Color(0xFF3A1D08),
      secondaryContainer: Color(0xFF54331C),
      onSecondaryContainer: Color(0xFFF8D9C2),
    ),
  ),

  /// Black and pewter, the quietest.
  black(
    light: BlotterPalette.light(
      leather: Color(0xFF282827),
      desk: Color(0xFF1D1D1C),
      metal: Color(0xFFB9B6AD),
      mark: Color(0xFF73716A),
      primaryContainer: Color(0xFFDEDCD6),
      onPrimaryContainer: Color(0xFF1C1B19),
      secondary: Color(0xFF605E58),
      secondaryContainer: Color(0xFFE0DED7),
      onSecondaryContainer: Color(0xFF1F1E1B),
    ),
    dark: BlotterPalette.dark(
      // A step lighter than in light mode, to be seen on dark paper.
      leather: Color(0xFF3A3A38),
      frame: Color(0xFF262625),
      desk: Color(0xFF151514),
      metal: Color(0xFFB9B6AD),
      paper: Color(0xFF131312),
      paperLowest: Color(0xFF0E0E0D),
      paperLow: Color(0xFF191918),
      paperMid: Color(0xFF1D1D1C),
      paperHigh: Color(0xFF242423),
      paperHighest: Color(0xFF2C2C2B),
      outlineVariant: Color(0xFF3C3C3A),
      primary: Color(0xFFD2CFC6),
      onPrimary: Color(0xFF24231F),
      onPrimaryContainer: Color(0xFFE8E5DC),
      secondary: Color(0xFFC4C1B8),
      onSecondary: Color(0xFF262520),
      secondaryContainer: Color(0xFF45433E),
      onSecondaryContainer: Color(0xFFE8E5DC),
    ),
  );

  const Leather({required this.light, required this.dark});

  final BlotterPalette light;
  final BlotterPalette dark;
}

/// Black backgrounds in dark mode, in both styles: the screen and its bars
/// are true black, and raised layers only as light as they need to be.
abstract final class Blacks {
  static const Color paper = Color(0xFF000000);
  static const Color lowest = Color(0xFF0C0C0C);
  static const Color low = Color(0xFF121212);
  static const Color mid = Color(0xFF161616);
  static const Color high = Color(0xFF1D1D1D);
  static const Color highest = Color(0xFF272727);

  /// Between a black bar and the black screen beside it.
  static const Color line = Color(0xFF33332F);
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
  // Its colours are in [Leather].

  static const Color blotterGreen = Color(0xFF29443A);
  static const Color blotterBrass = Color(0xFFC9A24A);

  /// Brass for thin marks on light paper (tab underline, progress), where
  /// [blotterBrass] would be too faint (2.1:1; this is 3.6:1).
  static const Color blotterBrassDeep = Color(0xFF9A7A2C);

  /// Lettering on any of the metals, as on a brass plate.
  static const Color onMetal = Color(0xFF1C1A12);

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

  /// Expressive corners: big and soft. Page pictures, cards, then dialogs
  /// and sheets.
  static const double expressiveRadiusSmall = 10;
  static const double expressiveRadius = 24;
  static const double expressiveRadiusLarge = 36;

  /// The flame on the reading wick, the same in every style and theme.
  static const flame = Color(0xFFFF9B4A);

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
  /// On light paper, which is the same whatever the [leather].
  const BlotterPalette.light({
    required this.leather,
    required this.desk,
    required this.metal,
    required this.mark,
    required this.primaryContainer,
    required this.onPrimaryContainer,
    required this.secondary,
    required this.secondaryContainer,
    required this.onSecondaryContainer,
  }) : frame = leather,
       onFrame = const Color(0xFFF3F0E8),
       paper = const Color(0xFFF3F0E8),
       paperLowest = const Color(0xFFFBF9F4),
       paperLow = const Color(0xFFEEEBE2),
       paperMid = const Color(0xFFE9E6DC),
       paperHigh = const Color(0xFFE3E0D5),
       paperHighest = const Color(0xFFDDDACE),
       ink = const Color(0xFF1C211E),
       inkSoft = const Color(0xFF50564F),
       primary = leather,
       onPrimary = const Color(0xFFF3F0E8),
       onSecondary = const Color(0xFFFFFFFF),
       outline = const Color(0xFF7A7F76),
       outlineVariant = const Color(0xFFD3CFC2),
       error = const Color(0xFFA3392B);

  /// On dark paper, with a little of the leather's hue in it.
  const BlotterPalette.dark({
    required this.leather,
    required this.frame,
    required this.desk,
    required this.metal,
    required this.paper,
    required this.paperLowest,
    required this.paperLow,
    required this.paperMid,
    required this.paperHigh,
    required this.paperHighest,
    required this.outlineVariant,
    required this.primary,
    required this.onPrimary,
    required this.onPrimaryContainer,
    required this.secondary,
    required this.onSecondary,
    required this.secondaryContainer,
    required this.onSecondaryContainer,
  }) : mark = metal,
       primaryContainer = leather,
       onFrame = const Color(0xFFE4E1D8),
       ink = const Color(0xFFE4E1D8),
       inkSoft = const Color(0xFFA8ADA4),
       outline = const Color(0xFF868C84),
       error = const Color(0xFFF2B8AE);

  /// [dark] on true black. The leather is left in the marks: the selected
  /// tab's pill and the page rail.
  BlotterPalette.blackFrom(BlotterPalette dark)
    : leather = dark.leather,
      frame = Blacks.paper,
      desk = Blacks.paper,
      metal = dark.metal,
      mark = dark.mark,
      onFrame = dark.onFrame,
      paper = Blacks.paper,
      paperLowest = Blacks.lowest,
      paperLow = Blacks.low,
      paperMid = Blacks.mid,
      paperHigh = Blacks.high,
      paperHighest = Blacks.highest,
      ink = dark.ink,
      inkSoft = dark.inkSoft,
      primary = dark.primary,
      onPrimary = dark.onPrimary,
      primaryContainer = dark.primaryContainer,
      onPrimaryContainer = dark.onPrimaryContainer,
      secondary = dark.secondary,
      onSecondary = dark.onSecondary,
      secondaryContainer = dark.secondaryContainer,
      onSecondaryContainer = dark.onSecondaryContainer,
      outline = dark.outline,
      outlineVariant = Blacks.line,
      error = dark.error;

  /// The leather at full strength, as in its swatch.
  final Color leather;

  /// The leather around the paper: Home's tab bar and the reader's bars.
  /// Marks on it use [metal] (3:1 and up).
  final Color frame;
  final Color onFrame;

  /// The reader's "desk" around the pages: a shade darker than the frame,
  /// so the pages lie on the blotter and the bars still read as edges.
  final Color desk;

  /// Brass, silver, copper or pewter, as on the leather.
  final Color metal;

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

  /// The metal, dark enough for text and icons.
  final Color secondary;
  final Color onSecondary;
  final Color secondaryContainer;
  final Color onSecondaryContainer;

  /// The metal for thin lines on paper: the selected tab and reading
  /// progress.
  final Color mark;

  final Color outline;
  final Color outlineVariant;
  final Color error;
}

/// One light or dark set of the Expressive style's colours. Green does most
/// of the work, honey is for the main button, and lilac sets a third group
/// apart.
class ExpressivePalette {
  const ExpressivePalette({
    required this.surface,
    required this.panel,
    required this.sheet,
    required this.card,
    required this.cardHigh,
    required this.cardHighest,
    required this.ink,
    required this.inkSoft,
    required this.primary,
    required this.onPrimary,
    required this.selected,
    required this.onSelected,
    required this.honey,
    required this.onHoney,
    required this.honeyPale,
    required this.onHoneyPale,
    required this.lilac,
    required this.onLilac,
    required this.bar,
    required this.onBar,
    required this.desk,
    required this.outline,
    required this.outlineVariant,
    required this.error,
    required this.onError,
  });

  static const greenLight = ExpressivePalette(
    surface: Color(0xFFF0F5EE),
    panel: Color(0xFFFAFDF8),
    sheet: Color(0xFFF0F5EE),
    card: Color(0xFFE0EADF),
    cardHigh: Color(0xFFDAE5DA),
    cardHighest: Color(0xFFD3E0D4),
    ink: Color(0xFF14201A),
    inkSoft: Color(0xFF46544B),
    primary: Color(0xFF1F5C45),
    onPrimary: Color(0xFFFFFFFF),
    selected: Color(0xFFB7EFD0),
    onSelected: Color(0xFF06301F),
    honey: Color(0xFFFFCF5C),
    onHoney: Color(0xFF352600),
    honeyPale: Color(0xFFFFE4A3),
    onHoneyPale: Color(0xFF352600),
    lilac: Color(0xFFE1DBFF),
    onLilac: Color(0xFF2A2060),
    bar: Color(0xFF17402F),
    onBar: Color(0xFFD5EBDD),
    desk: Color(0xFFCFDDD2),
    outline: Color(0xFF6F7F75),
    outlineVariant: Color(0xFFC3D1C5),
    error: Color(0xFFB3261E),
    onError: Color(0xFFFFFFFF),
  );

  /// The big areas are deeper than in [greenLight], so they don't glare.
  static const greenDark = ExpressivePalette(
    surface: Color(0xFF0D1411),
    panel: Color(0xFF18231D),
    sheet: Color(0xFF16201B),
    card: Color(0xFF212E27),
    cardHigh: Color(0xFF2B3A32),
    cardHighest: Color(0xFF37473E),
    ink: Color(0xFFE0EAE2),
    inkSoft: Color(0xFFA9B7AE),
    primary: Color(0xFF93D7B4),
    onPrimary: Color(0xFF062A1B),
    selected: Color(0xFF1F4F3B),
    onSelected: Color(0xFFC6F2D9),
    honey: Color(0xFFF3C24F),
    onHoney: Color(0xFF2E2000),
    honeyPale: Color(0xFF4A3C14),
    onHoneyPale: Color(0xFFFFE3A0),
    lilac: Color(0xFF3B3568),
    onLilac: Color(0xFFE0DAFF),
    bar: Color(0xFF2B3A32),
    onBar: Color(0xFFD3E3D9),
    desk: Color(0xFF0D1411),
    outline: Color(0xFF82938A),
    outlineVariant: Color(0xFF3B4A42),
    error: Color(0xFFFFB4AB),
    onError: Color(0xFF690005),
  );

  /// The screen, then what sits on it: [panel] (outlined groups and
  /// dialogs), [sheet], and three steps of [card].
  final Color surface;
  final Color panel;
  final Color sheet;
  final Color card;
  final Color cardHigh;
  final Color cardHighest;

  final Color ink;
  final Color inkSoft;
  final Color primary;
  final Color onPrimary;

  /// Behind whatever is chosen.
  final Color selected;
  final Color onSelected;

  /// The main button.
  final Color honey;
  final Color onHoney;

  /// Behind an icon, beside the green and lilac ones.
  final Color honeyPale;
  final Color onHoneyPale;

  final Color lilac;
  final Color onLilac;

  /// Home's tab bar and the reader's bars.
  final Color bar;
  final Color onBar;

  /// Behind the pages in the reader.
  final Color desk;

  final Color outline;
  final Color outlineVariant;
  final Color error;
  final Color onError;
}
