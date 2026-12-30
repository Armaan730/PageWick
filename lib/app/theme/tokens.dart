import 'package:material_ui/material_ui.dart';

/// The looks the user can pick in Settings → Appearance.
enum AppStyle {
  /// Three colours that go together ([ExpressiveColour]). The default.
  expressive,

  /// Material 3's own colours, built from one seed colour.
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

  // ---- Lettering ---------------------------------------------------------

  /// The typeface of all the app's text: Atkinson Hyperlegible, designed by
  /// the Braille Institute so that similar letters (I l 1, O 0, b d) are told
  /// apart easily. Bundled in assets/fonts (SIL Open Font License). It comes
  /// in Regular and Bold; Material's medium weight (500) falls back to
  /// Regular.
  static const String font = 'Atkinson Hyperlegible';

  /// The Windows app's typeface: Windows 11's own. Windows 10 hasn't got it
  /// and shows its Segoe UI instead.
  static const String windowsFont = 'Segoe UI Variable Text';

  /// The type on the little pages in the Page colour sheet, as in a book:
  /// Literata. Bundled too (SIL Open Font License; tool/make_fonts.py).
  static const String serif = 'Literata';

  // ---- Layout ------------------------------------------------------------

  /// Lists, settings and text never get wider than this; on a tablet or in
  /// landscape they sit centred, so lines and progress bars stay short.
  static const double readableWidth = 720;

  // ---- Shapes ------------------------------------------------------------

  /// Big and soft. Page pictures, cards, then dialogs and sheets.
  static const double radiusSmall = 10;
  static const double radius = 24;
  static const double radiusLarge = 36;

  /// The flame on the reading wick, the same in both styles and every theme.
  static const flame = Color(0xFFFF9B4A);

  // ---- Motion ------------------------------------------------------------
  // Short and decelerating: things arrive quickly and settle, never bounce.
  // Off when the system's "Remove animations" setting is on.

  static const Duration pageEnter = Duration(milliseconds: 280);

  /// The reader coming in once a PDF is open. Quicker than other screens:
  /// the page is only drawn in full near the end of it.
  static const Duration readerEnter = Duration(milliseconds: 200);

  /// A PDF opening out of the page on the Continue reading card. No longer
  /// than the PDF takes to draw its first page anyway.
  static const Duration cardOpen = Duration(milliseconds: 340);

  /// A tab of the library coming in, from the side its button is on.
  static const Duration tabEnter = Duration(milliseconds: 300);

  /// The New PDF menu rising out of its button, and going back into it.
  static const Duration menuOpen = Duration(milliseconds: 300);
  static const Duration themeChange = Duration(milliseconds: 300);

  /// The reader's bars sliding in and out on a tap.
  static const Duration barSlide = Duration(milliseconds: 200);

  /// The page rail fades out this long after the page stops changing.
  static const Duration railHideDelay = Duration(milliseconds: 1500);
  static const Duration railFade = Duration(milliseconds: 180);

  static const Curve enterCurve = Easing.emphasizedDecelerate;
}

/// The colours the Expressive style comes in. Each is three that go
/// together: the main one, one for the main button, and one that sets a
/// third group apart. The dark sets have green's lightness, step by step
/// (docs/decisions.md, 2026-12-25).
enum ExpressiveColour {
  /// Green, with honey and lilac. The default.
  green(light: ExpressivePalette.greenLight, dark: ExpressivePalette.greenDark),

  /// Dark red, with honey and sky blue.
  oxblood(
    light: ExpressivePalette(
      surface: Color(0xFFFAF2F2),
      panel: Color(0xFFFFFBFA),
      sheet: Color(0xFFFAF2F2),
      card: Color(0xFFF2E3E2),
      cardHigh: Color(0xFFEDDDDC),
      cardHighest: Color(0xFFE9D7D6),
      ink: Color(0xFF241617),
      inkSoft: Color(0xFF5D4A4B),
      primary: Color(0xFF7A3338),
      onPrimary: Color(0xFFFFFFFF),
      selected: Color(0xFFFFCFCF),
      onSelected: Color(0xFF441318),
      honey: Color(0xFFF8C769),
      onHoney: Color(0xFF352607),
      honeyPale: Color(0xFFFBE3B8),
      onHoneyPale: Color(0xFF352607),
      lilac: Color(0xFFC6E4FF),
      onLilac: Color(0xFF033353),
      bar: Color(0xFF4E2225),
      onBar: Color(0xFFF6DEDE),
      desk: Color(0xFFE6CDCD),
      outline: Color(0xFF8A7475),
      outlineVariant: Color(0xFFDAC8C7),
      error: Color(0xFFB3261E),
      onError: Color(0xFFFFFFFF),
    ),
    dark: ExpressivePalette(
      surface: Color(0xFF181010),
      panel: Color(0xFF2A1C1C),
      sheet: Color(0xFF26191A),
      card: Color(0xFF362526),
      cardHigh: Color(0xFF443030),
      cardHighest: Color(0xFF523C3D),
      ink: Color(0xFFF0E4E4),
      inkSoft: Color(0xFFC1ADAE),
      primary: Color(0xFFEDB5B5),
      onPrimary: Color(0xFF3D1216),
      selected: Color(0xFF6A2F33),
      onSelected: Color(0xFFFFDCDC),
      honey: Color(0xFFF2C164),
      onHoney: Color(0xFF2D2005),
      honeyPale: Color(0xFF4C3B1B),
      onHoneyPale: Color(0xFFFBE3B6),
      lilac: Color(0xFF234159),
      onLilac: Color(0xFFC6E4FF),
      bar: Color(0xFF443030),
      onBar: Color(0xFFEBDAD9),
      desk: Color(0xFF181010),
      outline: Color(0xFF9E8889),
      outlineVariant: Color(0xFF544040),
      error: Color(0xFFFFB4AB),
      onError: Color(0xFF690005),
    ),
  ),

  /// Dark blue, with apricot and mint.
  navy(
    light: ExpressivePalette(
      surface: Color(0xFFF1F5FB),
      panel: Color(0xFFFAFCFF),
      sheet: Color(0xFFF1F5FB),
      card: Color(0xFFE0E7F3),
      cardHigh: Color(0xFFDBE2EE),
      cardHighest: Color(0xFFD4DCEA),
      ink: Color(0xFF141B25),
      inkSoft: Color(0xFF47505E),
      primary: Color(0xFF284D83),
      onPrimary: Color(0xFFFFFFFF),
      selected: Color(0xFFC8DEFE),
      onSelected: Color(0xFF0C264A),
      honey: Color(0xFFFEC18C),
      onHoney: Color(0xFF3A230C),
      honeyPale: Color(0xFFFFE0C6),
      onHoneyPale: Color(0xFF3A230C),
      lilac: Color(0xFFBBEDD6),
      onLilac: Color(0xFF023A28),
      bar: Color(0xFF1B3253),
      onBar: Color(0xFFDAE6F6),
      desk: Color(0xFFC8D5E6),
      outline: Color(0xFF717B8B),
      outlineVariant: Color(0xFFC5CDDC),
      error: Color(0xFFB3261E),
      onError: Color(0xFFFFFFFF),
    ),
    dark: ExpressivePalette(
      surface: Color(0xFF0E1219),
      panel: Color(0xFF19212B),
      sheet: Color(0xFF171E27),
      card: Color(0xFF222B38),
      cardHigh: Color(0xFF2D3745),
      cardHighest: Color(0xFF384353),
      ink: Color(0xFFE1E8F0),
      inkSoft: Color(0xFFAAB4C2),
      primary: Color(0xFFAEC7ED),
      onPrimary: Color(0xFF0C2242),
      selected: Color(0xFF264471),
      onSelected: Color(0xFFD7E7FF),
      honey: Color(0xFFF8BC87),
      onHoney: Color(0xFF321D09),
      honeyPale: Color(0xFF4E3927),
      onHoneyPale: Color(0xFFFEDFC5),
      lilac: Color(0xFF1E4737),
      onLilac: Color(0xFFBAEDD6),
      bar: Color(0xFF2D3745),
      onBar: Color(0xFFD6DFEB),
      desk: Color(0xFF0E1219),
      outline: Color(0xFF858F9F),
      outlineVariant: Color(0xFF3D4755),
      error: Color(0xFFFFB4AB),
      onError: Color(0xFF690005),
    ),
  ),

  /// Brown, with honey and leaf green.
  walnut(
    light: ExpressivePalette(
      surface: Color(0xFFF9F3F0),
      panel: Color(0xFFFFFBF9),
      sheet: Color(0xFFF9F3F0),
      card: Color(0xFFEFE5DF),
      cardHigh: Color(0xFFE9DFD9),
      cardHighest: Color(0xFFE5D9D2),
      ink: Color(0xFF211813),
      inkSoft: Color(0xFF594D46),
      primary: Color(0xFF6F3F20),
      onPrimary: Color(0xFFFFFFFF),
      selected: Color(0xFFF8D4BF),
      onSelected: Color(0xFF3D1D06),
      honey: Color(0xFFF1CB68),
      onHoney: Color(0xFF332707),
      honeyPale: Color(0xFFF8E5B8),
      onHoneyPale: Color(0xFF332707),
      lilac: Color(0xFFC8EBC8),
      onLilac: Color(0xFF133A16),
      bar: Color(0xFF472917),
      onBar: Color(0xFFF1E1D8),
      desk: Color(0xFFE0D0C6),
      outline: Color(0xFF85776F),
      outlineVariant: Color(0xFFD6CAC3),
      error: Color(0xFFB3261E),
      onError: Color(0xFFFFFFFF),
    ),
    dark: ExpressivePalette(
      surface: Color(0xFF17110D),
      panel: Color(0xFF281E18),
      sheet: Color(0xFF241B16),
      card: Color(0xFF332821),
      cardHigh: Color(0xFF40332B),
      cardHighest: Color(0xFF4E3F37),
      ink: Color(0xFFEDE5E1),
      inkSoft: Color(0xFFBCB0A9),
      primary: Color(0xFFE5BBA3),
      onPrimary: Color(0xFF371A07),
      selected: Color(0xFF613920),
      onSelected: Color(0xFFFCDFCE),
      honey: Color(0xFFEBC562),
      onHoney: Color(0xFF2C2105),
      honeyPale: Color(0xFF493C1B),
      onHoneyPale: Color(0xFFF8E4B6),
      lilac: Color(0xFF2B452B),
      onLilac: Color(0xFFC7EBC7),
      bar: Color(0xFF40332B),
      onBar: Color(0xFFE7DCD5),
      desk: Color(0xFF17110D),
      outline: Color(0xFF998B83),
      outlineVariant: Color(0xFF50433B),
      error: Color(0xFFFFB4AB),
      onError: Color(0xFF690005),
    ),
  ),

  /// Blue-green, with peach and straw.
  teal(
    light: ExpressivePalette(
      surface: Color(0xFFEFF6F6),
      panel: Color(0xFFF8FDFE),
      sheet: Color(0xFFEFF6F6),
      card: Color(0xFFDCEAEB),
      cardHigh: Color(0xFFD6E5E6),
      cardHighest: Color(0xFFCFE0E1),
      ink: Color(0xFF101D1E),
      inkSoft: Color(0xFF425454),
      primary: Color(0xFF07585C),
      onPrimary: Color(0xFFFFFFFF),
      selected: Color(0xFFB4E8EA),
      onSelected: Color(0xFF002D2F),
      honey: Color(0xFFFEBEAA),
      onHoney: Color(0xFF3E1F16),
      honeyPale: Color(0xFFFEDED4),
      onHoneyPale: Color(0xFF3E1F16),
      lilac: Color(0xFFE8E1B4),
      onLilac: Color(0xFF383101),
      bar: Color(0xFF003A3C),
      onBar: Color(0xFFD5E9EA),
      desk: Color(0xFFC2D9DA),
      outline: Color(0xFF6B7F7F),
      outlineVariant: Color(0xFFC0D0D2),
      error: Color(0xFFB3261E),
      onError: Color(0xFFFFFFFF),
    ),
    dark: ExpressivePalette(
      surface: Color(0xFF0C1414),
      panel: Color(0xFF152323),
      sheet: Color(0xFF142020),
      card: Color(0xFF1E2E2E),
      cardHigh: Color(0xFF283A3A),
      cardHighest: Color(0xFF334747),
      ink: Color(0xFFDFE9EA),
      inkSoft: Color(0xFFA5B7B7),
      primary: Color(0xFF94D2D5),
      onPrimary: Color(0xFF02292A),
      selected: Color(0xFF124E51),
      onSelected: Color(0xFFC6EFF0),
      honey: Color(0xFFF8B8A5),
      onHoney: Color(0xFF351A12),
      honeyPale: Color(0xFF4E3831),
      onHoneyPale: Color(0xFFFEDED3),
      lilac: Color(0xFF443E19),
      onLilac: Color(0xFFE8E1B3),
      bar: Color(0xFF283A3A),
      onBar: Color(0xFFD3E2E2),
      desk: Color(0xFF0C1414),
      outline: Color(0xFF7F9393),
      outlineVariant: Color(0xFF384A4A),
      error: Color(0xFFFFB4AB),
      onError: Color(0xFF690005),
    ),
  ),

  /// Violet, with pink and lime.
  dusk(
    light: ExpressivePalette(
      surface: Color(0xFFF3F4FB),
      panel: Color(0xFFFBFBFF),
      sheet: Color(0xFFF3F4FB),
      card: Color(0xFFE5E5F3),
      cardHigh: Color(0xFFE0E0EE),
      cardHighest: Color(0xFFDADAEA),
      ink: Color(0xFF191925),
      inkSoft: Color(0xFF4E4E5E),
      primary: Color(0xFF484383),
      onPrimary: Color(0xFFFFFFFF),
      selected: Color(0xFFD8D8FF),
      onSelected: Color(0xFF241F4B),
      honey: Color(0xFFFEB9CD),
      onHoney: Color(0xFF3D1E28),
      honeyPale: Color(0xFFFFDBE5),
      onHoneyPale: Color(0xFF3D1E28),
      lilac: Color(0xFFDAE6BA),
      onLilac: Color(0xFF2C3500),
      bar: Color(0xFF2E2C53),
      onBar: Color(0xFFE2E2F7),
      desk: Color(0xFFD1D1E7),
      outline: Color(0xFF78788B),
      outlineVariant: Color(0xFFCBCBDC),
      error: Color(0xFFB3261E),
      onError: Color(0xFFFFFFFF),
    ),
    dark: ExpressivePalette(
      surface: Color(0xFF111119),
      panel: Color(0xFF1F1F2B),
      sheet: Color(0xFF1C1C27),
      card: Color(0xFF292938),
      cardHigh: Color(0xFF343445),
      cardHighest: Color(0xFF404153),
      ink: Color(0xFFE6E6F0),
      inkSoft: Color(0xFFB1B1C1),
      primary: Color(0xFFC1C0EE),
      onPrimary: Color(0xFF201C43),
      selected: Color(0xFF403C72),
      onSelected: Color(0xFFE3E3FF),
      honey: Color(0xFFF8B3C7),
      onHoney: Color(0xFF341921),
      honeyPale: Color(0xFF4E363D),
      onHoneyPale: Color(0xFFFFDBE5),
      lilac: Color(0xFF3A411F),
      onLilac: Color(0xFFDAE6B9),
      bar: Color(0xFF343445),
      onBar: Color(0xFFDDDDEC),
      desk: Color(0xFF111119),
      outline: Color(0xFF8C8C9F),
      outlineVariant: Color(0xFF444455),
      error: Color(0xFFFFB4AB),
      onError: Color(0xFF690005),
    ),
  ),

  /// Charcoal, with honey and sand.
  black(
    light: ExpressivePalette(
      surface: Color(0xFFF5F4F4),
      panel: Color(0xFFFCFCFB),
      sheet: Color(0xFFF5F4F4),
      card: Color(0xFFE7E7E5),
      cardHigh: Color(0xFFE1E1DF),
      cardHighest: Color(0xFFDCDCDA),
      ink: Color(0xFF1B1B19),
      inkSoft: Color(0xFF50504E),
      primary: Color(0xFF4F4D47),
      onPrimary: Color(0xFFFFFFFF),
      selected: Color(0xFFDEDCD8),
      onSelected: Color(0xFF282622),
      honey: Color(0xFFF1CB68),
      onHoney: Color(0xFF332707),
      honeyPale: Color(0xFFF8E5B8),
      onHoneyPale: Color(0xFF332707),
      lilac: Color(0xFFE7DED6),
      onLilac: Color(0xFF382E27),
      bar: Color(0xFF33312E),
      onBar: Color(0xFFE5E4E3),
      desk: Color(0xFFD4D3D1),
      outline: Color(0xFF7A7A78),
      outlineVariant: Color(0xFFCDCDCA),
      error: Color(0xFFB3261E),
      onError: Color(0xFFFFFFFF),
    ),
    dark: ExpressivePalette(
      surface: Color(0xFF121212),
      panel: Color(0xFF21201F),
      sheet: Color(0xFF1E1D1C),
      card: Color(0xFF2B2A29),
      cardHigh: Color(0xFF373634),
      cardHighest: Color(0xFF434241),
      ink: Color(0xFFE7E7E6),
      inkSoft: Color(0xFFB3B3B1),
      primary: Color(0xFFC7C5C0),
      onPrimary: Color(0xFF24231F),
      selected: Color(0xFF46443F),
      onSelected: Color(0xFFE7E5E2),
      honey: Color(0xFFEBC562),
      onHoney: Color(0xFF2C2105),
      honeyPale: Color(0xFF493C1B),
      onHoneyPale: Color(0xFFF8E4B6),
      lilac: Color(0xFF473B30),
      onLilac: Color(0xFFE7DED5),
      bar: Color(0xFF373634),
      onBar: Color(0xFFDFDEDD),
      desk: Color(0xFF121212),
      outline: Color(0xFF8E8E8C),
      outlineVariant: Color(0xFF474644),
      error: Color(0xFFFFB4AB),
      onError: Color(0xFF690005),
    ),
  );

  const ExpressiveColour({required this.light, required this.dark});

  final ExpressivePalette light;
  final ExpressivePalette dark;
}

/// One light or dark set of the Expressive style's colours, named after the
/// green one's: [primary] does most of the work, [honey] is for the main
/// button, and [lilac] sets a third group apart.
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

  /// The floating docks.
  final Color bar;
  final Color onBar;

  /// Behind the pages in the reader.
  final Color desk;

  final Color outline;
  final Color outlineVariant;
  final Color error;
  final Color onError;
}
