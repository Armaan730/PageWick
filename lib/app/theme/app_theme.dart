import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// The full theme for [style] in light or dark. Widgets read colours and
/// text styles from `Theme.of(context)`, plus [PageWickDecor] for the few
/// things Material has no slot for. [leather] only matters to Desk blotter,
/// [colour] and [scheme] to the Material style. With [black], dark mode has
/// black backgrounds.
ThemeData buildTheme(
  AppStyle style,
  Brightness brightness, {
  Leather leather = Leather.green,
  MaterialColour colour = MaterialColour.brown,
  MaterialScheme scheme = MaterialScheme.tonalSpot,
  bool black = false,
}) {
  final onBlack = black && brightness == Brightness.dark;
  return switch (style) {
    AppStyle.blotter => _blotter(brightness, leather, black: onBlack),
    AppStyle.material => _material(brightness, colour, scheme, black: onBlack),
  };
}

// ---- Material 3 --------------------------------------------------------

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

ThemeData _material(
  Brightness brightness,
  MaterialColour colour,
  MaterialScheme materialScheme, {
  required bool black,
}) {
  var scheme = ColorScheme.fromSeed(
    seedColor: colour.seed,
    brightness: brightness,
    dynamicSchemeVariant: materialScheme.variant,
  );
  if (black) {
    scheme = scheme.copyWith(
      surface: Blacks.paper,
      surfaceContainerLowest: Blacks.lowest,
      surfaceContainerLow: Blacks.low,
      surfaceContainer: Blacks.mid,
      surfaceContainerHigh: Blacks.high,
      surfaceContainerHighest: Blacks.highest,
      // A top bar turns grey, not green, when the screen scrolls under it.
      surfaceTint: Colors.transparent,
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
  final base = ThemeData(colorScheme: scheme, fontFamily: Tokens.materialFont);
  final text = _untracked(base.textTheme);
  return base.copyWith(
    textTheme: text,
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    // Material's own colour, named so that an open sheet stays solid while
    // the styles cross-fade.
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: scheme.surfaceContainerLow,
    ),
    dialogTheme: black ? _outlinedDialog(scheme.outlineVariant, 28) : null,
    extensions: [
      PageWickDecor(
        documentTitle: text.titleMedium!,
        progressFill: scheme.primary,
        progressTrack: scheme.surfaceContainerHighest,
        thumbnailRadius: 6,
        thumbnailBorder: scheme.outlineVariant,
        readerBackdrop: black
            ? Blacks.paper
            : brightness == Brightness.light
            ? scheme.surfaceContainerHighest
            : scheme.surfaceContainerLowest,
        pageShadow: brightness == Brightness.light
            ? const BoxShadow(color: Color(0x29000000), blurRadius: 4)
            : null,
        barBackground: black ? Blacks.paper : scheme.surfaceContainer,
        barLine: black ? scheme.outlineVariant : null,
        onBar: scheme.onSurface,
        barMark: scheme.primary,
        onBarMark: scheme.onPrimary,
        tabPill: scheme.secondaryContainer,
        railTab: railTab,
        railGrip: railGrip,
      ),
    ],
  );
}

/// A dialog's edge would be lost on a black screen.
DialogThemeData _outlinedDialog(Color line, double radius) => DialogThemeData(
  shape: RoundedRectangleBorder(
    side: BorderSide(color: line),
    borderRadius: BorderRadius.circular(radius),
  ),
);

// ---- Desk blotter ------------------------------------------------------

ThemeData _blotter(
  Brightness brightness,
  Leather leather, {
  required bool black,
}) {
  final light = brightness == Brightness.light;
  final p = light
      ? leather.light
      : black
      ? BlotterPalette.blackFrom(leather.dark)
      : leather.dark;
  final scheme =
      ColorScheme.fromSeed(
        seedColor: p.leather,
        brightness: brightness,
      ).copyWith(
        primary: p.primary,
        onPrimary: p.onPrimary,
        primaryContainer: p.primaryContainer,
        onPrimaryContainer: p.onPrimaryContainer,
        secondary: p.secondary,
        onSecondary: p.onSecondary,
        secondaryContainer: p.secondaryContainer,
        onSecondaryContainer: p.onSecondaryContainer,
        surface: p.paper,
        onSurface: p.ink,
        onSurfaceVariant: p.inkSoft,
        surfaceContainerLowest: p.paperLowest,
        surfaceContainerLow: p.paperLow,
        surfaceContainer: p.paperMid,
        surfaceContainerHigh: p.paperHigh,
        surfaceContainerHighest: p.paperHighest,
        outline: p.outline,
        outlineVariant: p.outlineVariant,
        error: p.error,
        inverseSurface: light ? const Color(0xFF26302B) : p.ink,
        onInverseSurface: light ? p.paper : const Color(0xFF131715),
        inversePrimary: light ? p.metal : leather.light.mark,
        // No wash of colour on raised surfaces; layers differ by tone instead.
        surfaceTint: Colors.transparent,
      );
  final base = ThemeData(colorScheme: scheme);
  final text = _serifHeadings(base.textTheme, p.ink);
  final firm = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(Tokens.blotterRadius),
  );
  final firmButton = ButtonStyle(shape: WidgetStatePropertyAll(firm));

  return base.copyWith(
    textTheme: text,
    scaffoldBackgroundColor: p.paper,
    splashFactory: InkRipple.splashFactory, // calmer than the sparkle
    // The signature: like a desk blotter, the paper sits in a leather frame.
    // The frame is Home's tab bar and the reader's bars; every other top
    // bar is paper, like the screen below it, with its icons in soft ink.
    appBarTheme: AppBarTheme(
      backgroundColor: p.paper,
      foregroundColor: p.inkSoft,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: text.titleLarge!.copyWith(color: p.ink),
    ),
    // Tabs on paper (the contents sheet); Home's tabs are its own bar.
    tabBarTheme: TabBarThemeData(
      indicator: UnderlineTabIndicator(
        borderSide: BorderSide(color: p.mark, width: 2),
      ),
      indicatorSize: TabBarIndicatorSize.label,
      labelColor: p.ink,
      unselectedLabelColor: p.inkSoft,
      labelStyle: base.textTheme.titleSmall!.copyWith(
        fontWeight: FontWeight.w600,
      ),
      unselectedLabelStyle: base.textTheme.titleSmall,
      dividerColor: Colors.transparent,
      overlayColor: WidgetStatePropertyAll(p.ink.withValues(alpha: 0.08)),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: p.paperLowest,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        // A dialog's edge would be lost on a black screen.
        side: black ? BorderSide(color: p.outlineVariant) : BorderSide.none,
        borderRadius: BorderRadius.circular(Tokens.blotterRadiusLarge),
      ),
      titleTextStyle: text.titleLarge,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: p.paperLowest,
      surfaceTintColor: Colors.transparent,
      dragHandleColor: p.outline,
      // Outlined, as Settings' sheets and Page colour don't dim what's behind
      // them and can meet a panel of the same colour.
      shape: RoundedRectangleBorder(
        side: BorderSide(color: p.outline),
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(Tokens.blotterRadiusLarge),
        ),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: firm,
      actionTextColor: light ? p.metal : leather.light.secondary,
    ),
    cardTheme: CardThemeData(
      color: p.paperLowest,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: firm.copyWith(side: BorderSide(color: p.outlineVariant)),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: p.paperLowest,
      surfaceTintColor: Colors.transparent,
      shape: black
          ? firm.copyWith(side: BorderSide(color: p.outlineVariant))
          : firm,
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(style: firmButton),
    filledButtonTheme: FilledButtonThemeData(style: firmButton),
    outlinedButtonTheme: OutlinedButtonThemeData(style: firmButton),
    textButtonTheme: TextButtonThemeData(style: firmButton),
    dividerTheme: DividerThemeData(color: p.outlineVariant, space: 1),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: p.mark,
      linearTrackColor: p.outlineVariant,
    ),
    listTileTheme: ListTileThemeData(iconColor: p.inkSoft),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: PaperPageTransitionsBuilder(),
        TargetPlatform.windows: PaperPageTransitionsBuilder(),
        TargetPlatform.linux: PaperPageTransitionsBuilder(),
        TargetPlatform.macOS: PaperPageTransitionsBuilder(),
        TargetPlatform.iOS: PaperPageTransitionsBuilder(),
        TargetPlatform.fuchsia: PaperPageTransitionsBuilder(),
      },
    ),
    extensions: [
      PageWickDecor(
        documentTitle: TextStyle(
          fontFamily: Tokens.serif,
          fontSize: 16,
          height: 1.3,
          fontWeight: FontWeight.w400,
          color: p.ink,
        ),
        progressFill: p.mark,
        progressTrack: p.outlineVariant,
        thumbnailRadius: Tokens.thumbnailRadius,
        thumbnailBorder: p.outlineVariant,
        // The pages lie on the blotter, with the frame as the bars.
        readerBackdrop: p.desk,
        pageShadow: const BoxShadow(
          color: Color(0x47000000),
          blurRadius: 3,
          offset: Offset(0, 1),
        ),
        barBackground: p.frame,
        barLine: black ? p.outlineVariant : null,
        onBar: p.onFrame,
        barMark: p.metal,
        onBarMark: Tokens.onMetal,
        tabPill: black ? p.leather : p.onFrame.withValues(alpha: 0.16),
        railTab: black ? p.leather : p.frame,
        railGrip: p.metal,
      ),
    ],
  );
}

/// Literata for display, headline and the large title (app bars, dialog
/// titles); body and labels stay in the system sans, which reads better at
/// small sizes on Android.
TextTheme _serifHeadings(TextTheme base, Color ink) {
  TextStyle serif(TextStyle? style) => style!.copyWith(
    fontFamily: Tokens.serif,
    fontWeight: FontWeight.w600,
    color: ink,
    letterSpacing: 0,
  );
  return base.copyWith(
    displayLarge: serif(base.displayLarge),
    displayMedium: serif(base.displayMedium),
    displaySmall: serif(base.displaySmall),
    headlineLarge: serif(base.headlineLarge),
    headlineMedium: serif(base.headlineMedium),
    headlineSmall: serif(base.headlineSmall),
    titleLarge: serif(base.titleLarge),
  );
}

/// Style details Material's theme has no slot for.
@immutable
class PageWickDecor extends ThemeExtension<PageWickDecor> {
  const PageWickDecor({
    required this.documentTitle,
    required this.progressFill,
    required this.progressTrack,
    required this.thumbnailRadius,
    required this.thumbnailBorder,
    required this.readerBackdrop,
    required this.pageShadow,
    required this.barBackground,
    this.barLine,
    required this.onBar,
    required this.barMark,
    required this.onBarMark,
    required this.tabPill,
    required this.railTab,
    required this.railGrip,
  });

  /// A document's name in lists (serif in the blotter style).
  final TextStyle documentTitle;

  /// Reading progress in Recent.
  final Color progressFill;
  final Color progressTrack;

  /// Page thumbnails.
  final double thumbnailRadius;
  final Color thumbnailBorder;

  /// Behind the pages in the reader and the page grid.
  final Color readerBackdrop;

  /// Under each page in the reader; null for none.
  final BoxShadow? pageShadow;

  /// The reader's top and bottom bars, their text and icons, and the
  /// progress line along the bottom bar.
  final Color barBackground;
  final Color onBar;
  final Color barMark;

  /// The words on a button filled with [barMark] (the tools' main button).
  final Color onBarMark;

  /// A line where a bar, or a dark page, meets the screen behind it. Only
  /// with black backgrounds, where nothing else would show the edge.
  final Color? barLine;

  /// [barLine] as a border's side, or none.
  BorderSide get barEdge => switch (barLine) {
    final line? => BorderSide(color: line),
    null => BorderSide.none,
  };

  /// Behind the selected tab's icon in Home's tab bar, which is drawn in
  /// [barBackground] and [onBar] too.
  final Color tabPill;

  /// The page rail's tab at the right edge, and the grip line on it.
  final Color railTab;
  final Color railGrip;

  static PageWickDecor of(BuildContext context) =>
      Theme.of(context).extension<PageWickDecor>()!;

  @override
  PageWickDecor copyWith({
    TextStyle? documentTitle,
    Color? progressFill,
    Color? progressTrack,
    double? thumbnailRadius,
    Color? thumbnailBorder,
    Color? readerBackdrop,
    BoxShadow? pageShadow,
    Color? barBackground,
    Color? barLine,
    Color? onBar,
    Color? barMark,
    Color? onBarMark,
    Color? tabPill,
    Color? railTab,
    Color? railGrip,
  }) => PageWickDecor(
    documentTitle: documentTitle ?? this.documentTitle,
    progressFill: progressFill ?? this.progressFill,
    progressTrack: progressTrack ?? this.progressTrack,
    thumbnailRadius: thumbnailRadius ?? this.thumbnailRadius,
    thumbnailBorder: thumbnailBorder ?? this.thumbnailBorder,
    readerBackdrop: readerBackdrop ?? this.readerBackdrop,
    pageShadow: pageShadow ?? this.pageShadow,
    barBackground: barBackground ?? this.barBackground,
    barLine: barLine ?? this.barLine,
    onBar: onBar ?? this.onBar,
    barMark: barMark ?? this.barMark,
    onBarMark: onBarMark ?? this.onBarMark,
    tabPill: tabPill ?? this.tabPill,
    railTab: railTab ?? this.railTab,
    railGrip: railGrip ?? this.railGrip,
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
      thumbnailRadius:
          thumbnailRadius + (other.thumbnailRadius - thumbnailRadius) * t,
      thumbnailBorder: c(thumbnailBorder, other.thumbnailBorder),
      readerBackdrop: c(readerBackdrop, other.readerBackdrop),
      // A shadow can't fade to "none" smoothly; switch half way.
      pageShadow: t < 0.5 ? pageShadow : other.pageShadow,
      barBackground: c(barBackground, other.barBackground),
      barLine: Color.lerp(barLine, other.barLine, t),
      onBar: c(onBar, other.onBar),
      barMark: c(barMark, other.barMark),
      onBarMark: c(onBarMark, other.onBarMark),
      tabPill: c(tabPill, other.tabPill),
      railTab: c(railTab, other.railTab),
      railGrip: c(railGrip, other.railGrip),
    );
  }
}

/// Blotter screen transition: the new screen rises a short way and fades
/// in, like a sheet laid on the desk; closing reverses it, a little faster.
/// No movement at all when the system asks for reduced motion.
class PaperPageTransitionsBuilder extends PageTransitionsBuilder {
  const PaperPageTransitionsBuilder();

  @override
  Duration get transitionDuration => Tokens.pageEnter;

  @override
  Duration get reverseTransitionDuration => Tokens.pageExit;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => _PaperTransition(animation: animation, child: child);
}

class _PaperTransition extends StatefulWidget {
  const _PaperTransition({required this.animation, required this.child});

  final Animation<double> animation;
  final Widget child;

  @override
  State<_PaperTransition> createState() => _PaperTransitionState();
}

class _PaperTransitionState extends State<_PaperTransition> {
  static final _rise = Tween<Offset>(
    begin: const Offset(0, 0.04),
    end: Offset.zero,
  );

  late CurvedAnimation _curved = _curve(widget.animation);

  CurvedAnimation _curve(Animation<double> parent) => CurvedAnimation(
    parent: parent,
    curve: Tokens.enterCurve,
    reverseCurve: Tokens.exitCurve,
  );

  @override
  void didUpdateWidget(_PaperTransition old) {
    super.didUpdateWidget(old);
    if (old.animation != widget.animation) {
      _curved.dispose();
      _curved = _curve(widget.animation);
    }
  }

  @override
  void dispose() {
    _curved.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      return widget.child;
    }
    return FadeTransition(
      opacity: _curved,
      child: SlideTransition(
        position: _rise.animate(_curved),
        child: widget.child,
      ),
    );
  }
}
