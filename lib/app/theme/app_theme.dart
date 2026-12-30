import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// The full theme for [style] in light or dark. Widgets read colours and
/// text styles from `Theme.of(context)`, plus [PageWickDecor] for the few
/// things Material has no slot for. [colour] and [scheme] only matter to the
/// Material style, [expressive] to Expressive. With [black], dark mode has
/// black backgrounds.
ThemeData buildTheme(
  AppStyle style,
  Brightness brightness, {
  MaterialColour colour = MaterialColour.brown,
  MaterialScheme scheme = MaterialScheme.tonalSpot,
  ExpressiveColour expressive = ExpressiveColour.green,
  bool black = false,
}) {
  final onBlack = black && brightness == Brightness.dark;
  return switch (style) {
    AppStyle.expressive => _expressive(brightness, expressive, black: onBlack),
    AppStyle.material => _material(brightness, colour, scheme, black: onBlack),
  };
}

// ---- Expressive --------------------------------------------------------

ThemeData _expressive(
  Brightness brightness,
  ExpressiveColour colour, {
  required bool black,
}) {
  final light = brightness == Brightness.light;
  final p = light ? colour.light : colour.dark;
  final scheme =
      ColorScheme.fromSeed(
        seedColor: colour.light.primary,
        brightness: brightness,
      ).copyWith(
        primary: p.primary,
        onPrimary: p.onPrimary,
        primaryContainer: p.selected,
        onPrimaryContainer: p.onSelected,
        secondaryContainer: p.selected,
        onSecondaryContainer: p.onSelected,
        tertiaryContainer: p.lilac,
        onTertiaryContainer: p.onLilac,
        surface: black ? Colors.black : p.surface,
        onSurface: p.ink,
        onSurfaceVariant: p.inkSoft,
        // On black, everything raised is one step darker than usual: still
        // in the colour, and still apart from what it lies on.
        surfaceContainerLowest: black ? p.surface : p.panel,
        surfaceContainerLow: black ? p.surface : p.sheet,
        surfaceContainer: black ? p.panel : p.card,
        surfaceContainerHigh: black ? p.card : p.cardHigh,
        surfaceContainerHighest: black ? p.cardHigh : p.cardHighest,
        outline: p.outline,
        outlineVariant: p.outlineVariant,
        error: p.error,
        onError: p.onError,
        inverseSurface: light ? p.bar : p.ink,
        onInverseSurface: light ? p.onBar : colour.light.ink,
        inversePrimary: light ? p.honey : colour.light.primary,
      );
  return buildLook(
    scheme,
    black: black,
    backdrop: p.desk,
    bar: p.bar,
    onBar: p.onBar,
    barMark: p.honey,
    onBarMark: p.onHoney,
    // The dark bar needs a brighter pill than [ExpressivePalette.selected].
    barChosen: light ? p.selected : p.primary,
    onBarChosen: light ? p.onSelected : p.onPrimary,
    badge: p.honeyPale,
    onBadge: p.onHoneyPale,
    railTab: light ? p.bar : p.selected,
    railGrip: p.honey,
    hero: light ? p.primary : p.selected,
    onHero: light ? p.onPrimary : p.onSelected,
    pageMark: colour.light.primary,
    darkPageMark: colour.dark.primary,
  );
}

// ---- Material 3 --------------------------------------------------------

ThemeData _material(
  Brightness brightness,
  MaterialColour colour,
  MaterialScheme materialScheme, {
  required bool black,
}) {
  final light = brightness == Brightness.light;
  ColorScheme inMode(Brightness brightness) => ColorScheme.fromSeed(
    seedColor: colour.seed,
    brightness: brightness,
    dynamicSchemeVariant: materialScheme.variant,
  );
  final onLight = inMode(Brightness.light);
  final onDark = inMode(Brightness.dark);
  var scheme = light ? onLight : onDark;
  // Material's steps between its surfaces are too small for cards to show on
  // a sheet, so cards take the next step up.
  scheme = scheme.copyWith(
    surfaceContainer: scheme.surfaceContainerHigh,
    surfaceContainerHigh: scheme.surfaceContainerHighest,
  );
  final backdrop = light
      ? scheme.surfaceContainerHighest
      : scheme.surfaceContainerLowest;
  if (black) {
    // As in Expressive: what lies on the black is a step darker than usual.
    scheme = scheme.copyWith(
      surface: Colors.black,
      surfaceContainerLowest: scheme.surface,
      surfaceContainerLow: scheme.surface,
    );
  }
  // The page rail's tab sits on white pages in both modes, so it stays dark.
  // (Monochrome's dark primary container is nearly white.)
  final (railTab, railGrip) = switch (brightness) {
    Brightness.light => (scheme.primary, scheme.onPrimary),
    Brightness.dark when materialScheme == MaterialScheme.monochrome => (
      scheme.secondaryContainer,
      scheme.onSecondaryContainer,
    ),
    Brightness.dark => (scheme.primaryContainer, scheme.onPrimaryContainer),
  };
  // Continue reading's card has [barMark] on it. In dark mode these two
  // schemes can have a pale primary container, where it wouldn't show.
  final (hero, onHero) = switch (brightness) {
    Brightness.light => (scheme.primary, scheme.onPrimary),
    Brightness.dark
        when materialScheme == MaterialScheme.monochrome ||
            materialScheme == MaterialScheme.fidelity =>
      (scheme.secondaryContainer, scheme.onSecondaryContainer),
    Brightness.dark => (scheme.primaryContainer, scheme.onPrimaryContainer),
  };
  return buildLook(
    scheme,
    black: black,
    backdrop: backdrop,
    // Dark in both modes, like Expressive's, so it stands out from the rows
    // and pages under it.
    bar: light ? scheme.inverseSurface : scheme.surfaceContainerHighest,
    onBar: light ? scheme.onInverseSurface : scheme.onSurface,
    // The dark mode's colours in both modes, as the bar is dark in both.
    barMark: onDark.tertiary,
    onBarMark: onDark.onTertiary,
    barChosen: light ? scheme.primaryContainer : scheme.primary,
    onBarChosen: light ? scheme.onPrimaryContainer : scheme.onPrimary,
    badge: scheme.secondaryContainer,
    onBadge: scheme.onSecondaryContainer,
    railTab: railTab,
    railGrip: railGrip,
    hero: hero,
    onHero: onHero,
    pageMark: onLight.primary,
    darkPageMark: onDark.primary,
  );
}

// ---- Both --------------------------------------------------------------

/// The lettering, the corners and the floating bars, which both styles
/// share. Buttons keep Material's own round ends. Windows' look starts from
/// this too, with its own [font] (`buildWindowsTheme`).
ThemeData buildLook(
  ColorScheme colours, {
  String font = Tokens.font,
  FontWeight headings = FontWeight.w700,
  required bool black,
  required Color backdrop,
  required Color bar,
  required Color onBar,
  required Color barMark,
  required Color onBarMark,
  required Color barChosen,
  required Color onBarChosen,
  required Color badge,
  required Color onBadge,
  required Color railTab,
  required Color railGrip,
  required Color hero,
  required Color onHero,
  required Color pageMark,
  required Color darkPageMark,
}) {
  // No wash of colour on raised surfaces; layers differ by tone instead.
  final scheme = colours.copyWith(surfaceTint: Colors.transparent);
  final base = ThemeData(colorScheme: scheme, fontFamily: font);
  final text = _boldHeadings(_untracked(base.textTheme), headings);
  // On a black screen, the edge of anything raised would be lost.
  RoundedRectangleBorder round(double radius, {bool edge = false}) =>
      RoundedRectangleBorder(
        side: edge ? BorderSide(color: scheme.outlineVariant) : BorderSide.none,
        borderRadius: BorderRadius.circular(radius),
      );

  return base.copyWith(
    textTheme: text,
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      foregroundColor: scheme.onSurfaceVariant,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: text.titleLarge!.copyWith(color: scheme.onSurface),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: scheme.surfaceContainerLowest,
      shape: round(Tokens.radiusLarge, edge: black),
      titleTextStyle: text.headlineSmall!.copyWith(color: scheme.onSurface),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: scheme.surfaceContainerLow,
      dragHandleColor: scheme.outline,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: scheme.outlineVariant),
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(Tokens.radiusLarge),
        ),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: round(Tokens.radius),
    ),
    cardTheme: CardThemeData(
      color: scheme.surfaceContainer,
      elevation: 0,
      shape: round(Tokens.radius),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: scheme.surfaceContainerLowest,
      shape: round(Tokens.radius, edge: black),
    ),
    chipTheme: const ChipThemeData(shape: StadiumBorder()),
    dividerTheme: DividerThemeData(color: scheme.outlineVariant, space: 1),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      linearTrackColor: scheme.surfaceContainerHighest,
    ),
    listTileTheme: ListTileThemeData(iconColor: scheme.onSurfaceVariant),
    extensions: [
      PageWickDecor(
        documentTitle: text.titleMedium!,
        progressFill: scheme.primary,
        progressTrack: scheme.surfaceContainerHighest,
        thumbnailBorder: scheme.outlineVariant,
        readerBackdrop: black ? Colors.black : backdrop,
        pageShadow: scheme.brightness == Brightness.light
            ? const BoxShadow(color: Color(0x29000000), blurRadius: 6)
            : null,
        barBackground: black ? Colors.black : bar,
        barLine: black ? scheme.outlineVariant : null,
        onBar: onBar,
        barMark: barMark,
        onBarMark: onBarMark,
        barChosen: barChosen,
        onBarChosen: onBarChosen,
        badge: badge,
        onBadge: onBadge,
        railTab: railTab,
        railGrip: railGrip,
        hero: hero,
        onHero: onHero,
        pageMark: pageMark,
        darkPageMark: darkPageMark,
      ),
    ],
  );
}

/// Material 3 spaces out body and title text a little (up to 0.5 px), which
/// suits Roboto. Atkinson Hyperlegible is already wide by design, so that
/// extra spacing made running text look stretched; body and title text go
/// back to the font's own spacing. Small labels keep theirs.
TextTheme _untracked(TextTheme t) {
  TextStyle? zero(TextStyle? s) => s?.copyWith(letterSpacing: 0);
  return t.copyWith(
    titleMedium: zero(t.titleMedium),
    titleSmall: zero(t.titleSmall),
    bodyLarge: zero(t.bodyLarge),
    bodyMedium: zero(t.bodyMedium),
    bodySmall: zero(t.bodySmall),
  );
}

/// Bold for everything that names a screen, a group or a document.
TextTheme _boldHeadings(TextTheme base, FontWeight weight) {
  TextStyle bold(TextStyle? style) => style!.copyWith(fontWeight: weight);
  return base.copyWith(
    displayLarge: bold(base.displayLarge),
    displayMedium: bold(base.displayMedium),
    displaySmall: bold(base.displaySmall),
    headlineLarge: bold(base.headlineLarge),
    headlineMedium: bold(base.headlineMedium),
    headlineSmall: bold(base.headlineSmall),
    titleLarge: bold(base.titleLarge),
    titleMedium: bold(base.titleMedium),
    titleSmall: bold(base.titleSmall),
  );
}

/// Style details Material's theme has no slot for.
@immutable
class PageWickDecor extends ThemeExtension<PageWickDecor> {
  const PageWickDecor({
    required this.documentTitle,
    required this.progressFill,
    required this.progressTrack,
    required this.thumbnailBorder,
    required this.readerBackdrop,
    required this.pageShadow,
    required this.barBackground,
    this.barLine,
    required this.onBar,
    required this.barMark,
    required this.onBarMark,
    required this.barChosen,
    required this.onBarChosen,
    required this.badge,
    required this.onBadge,
    required this.railTab,
    required this.railGrip,
    required this.hero,
    required this.onHero,
    required this.pageMark,
    required this.darkPageMark,
  });

  /// A document's name in lists.
  final TextStyle documentTitle;

  /// Reading progress in Recent.
  final Color progressFill;
  final Color progressTrack;

  /// The edge of a page's picture.
  final Color thumbnailBorder;

  /// Behind the pages in the reader and the page grid.
  final Color readerBackdrop;

  /// Under each page in the reader; null for none.
  final BoxShadow? pageShadow;

  /// The floating docks, their text and icons, and the main button beside
  /// them, whose colour also marks progress on them.
  final Color barBackground;
  final Color onBar;
  final Color barMark;

  /// The words on the main button.
  final Color onBarMark;

  /// A line where a bar, or a dark page, meets the screen behind it. Only
  /// with black backgrounds, where nothing else would show the edge.
  final Color? barLine;

  /// [barLine] as a border's side, or none.
  BorderSide get barEdge => switch (barLine) {
    final line? => BorderSide(color: line),
    null => BorderSide.none,
  };

  /// A chosen tool on a floating dock: the pill behind it, and the icon and
  /// name on that.
  final Color barChosen;
  final Color onBarChosen;

  /// The third kind of icon badge, beside the primary and tertiary ones.
  final Color badge;
  final Color onBadge;

  /// The page rail's tab at the right edge, and the grip line on it.
  final Color railTab;
  final Color railGrip;

  /// The card on Home for the PDF opened last, which has [barMark] on it.
  final Color hero;
  final Color onHero;

  /// What's drawn over a page to work on it, on light and on dark page
  /// colours: a form's fields, the frame round a signature.
  final Color pageMark;
  final Color darkPageMark;

  static PageWickDecor of(BuildContext context) =>
      Theme.of(context).extension<PageWickDecor>()!;

  @override
  PageWickDecor copyWith({
    TextStyle? documentTitle,
    Color? progressFill,
    Color? progressTrack,
    Color? thumbnailBorder,
    Color? readerBackdrop,
    BoxShadow? pageShadow,
    Color? barBackground,
    Color? barLine,
    Color? onBar,
    Color? barMark,
    Color? onBarMark,
    Color? barChosen,
    Color? onBarChosen,
    Color? badge,
    Color? onBadge,
    Color? railTab,
    Color? railGrip,
    Color? hero,
    Color? onHero,
    Color? pageMark,
    Color? darkPageMark,
  }) => PageWickDecor(
    documentTitle: documentTitle ?? this.documentTitle,
    progressFill: progressFill ?? this.progressFill,
    progressTrack: progressTrack ?? this.progressTrack,
    thumbnailBorder: thumbnailBorder ?? this.thumbnailBorder,
    readerBackdrop: readerBackdrop ?? this.readerBackdrop,
    pageShadow: pageShadow ?? this.pageShadow,
    barBackground: barBackground ?? this.barBackground,
    barLine: barLine ?? this.barLine,
    onBar: onBar ?? this.onBar,
    barMark: barMark ?? this.barMark,
    onBarMark: onBarMark ?? this.onBarMark,
    barChosen: barChosen ?? this.barChosen,
    onBarChosen: onBarChosen ?? this.onBarChosen,
    badge: badge ?? this.badge,
    onBadge: onBadge ?? this.onBadge,
    railTab: railTab ?? this.railTab,
    railGrip: railGrip ?? this.railGrip,
    hero: hero ?? this.hero,
    onHero: onHero ?? this.onHero,
    pageMark: pageMark ?? this.pageMark,
    darkPageMark: darkPageMark ?? this.darkPageMark,
  );

  /// Lets a style or light/dark change cross-fade instead of jumping.
  @override
  PageWickDecor lerp(PageWickDecor? other, double t) {
    if (other == null) return this;
    Color c(Color a, Color b) => Color.lerp(a, b, t)!;
    return PageWickDecor(
      documentTitle: TextStyle.lerp(documentTitle, other.documentTitle, t)!,
      progressFill: c(progressFill, other.progressFill),
      progressTrack: c(progressTrack, other.progressTrack),
      thumbnailBorder: c(thumbnailBorder, other.thumbnailBorder),
      readerBackdrop: c(readerBackdrop, other.readerBackdrop),
      // A shadow can't fade to "none" smoothly; switch half way.
      pageShadow: t < 0.5 ? pageShadow : other.pageShadow,
      barBackground: c(barBackground, other.barBackground),
      barLine: Color.lerp(barLine, other.barLine, t),
      onBar: c(onBar, other.onBar),
      barMark: c(barMark, other.barMark),
      onBarMark: c(onBarMark, other.onBarMark),
      barChosen: c(barChosen, other.barChosen),
      onBarChosen: c(onBarChosen, other.onBarChosen),
      badge: c(badge, other.badge),
      onBadge: c(onBadge, other.onBadge),
      railTab: c(railTab, other.railTab),
      railGrip: c(railGrip, other.railGrip),
      hero: c(hero, other.hero),
      onHero: c(onHero, other.onHero),
      pageMark: c(pageMark, other.pageMark),
      darkPageMark: c(darkPageMark, other.darkPageMark),
    );
  }
}
