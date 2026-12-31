import 'package:material_ui/material_ui.dart';

import '../windows_icons.dart';
import 'app_theme.dart';
import 'tokens.dart';
import 'windows_accent.dart';

/// The Windows app's look, that of Windows 11's own apps: a tinted window
/// (`surface`) with one lighter panel on it (`surfaceContainerLow`), cards on
/// that (`surfaceContainerLowest`) with a thin line round them
/// (`outlineVariant`), small corners, and [accent] only on what matters.
ThemeData buildWindowsTheme(Brightness brightness, WindowsAccent accent) {
  final light = brightness == Brightness.light;
  final primary = light ? accent.light : accent.dark;
  final onPrimary = contrastRatio(primary, Colors.white) >= 4.5
      ? Colors.white
      : Colors.black;
  Color c(int onLight, int onDark) => Color(light ? onLight : onDark);
  final ink = c(0xFF1A1A1A, 0xFFFFFFFF);
  final chosen = c(0xFFEAEDF1, 0xFF3A3D43);
  final line = c(0xFFE4E7EC, 0xFF3E4147);

  final scheme =
      ColorScheme.fromSeed(
        seedColor: accent.light,
        brightness: brightness,
      ).copyWith(
        primary: primary,
        onPrimary: onPrimary,
        primaryContainer: chosen,
        onPrimaryContainer: ink,
        secondaryContainer: chosen,
        onSecondaryContainer: ink,
        tertiaryContainer: chosen,
        onTertiaryContainer: ink,
        surface: c(0xFFF4F7FB, 0xFF202226),
        onSurface: ink,
        onSurfaceVariant: c(0xFF595C61, 0xFFC8CACD),
        surfaceContainerLowest: c(0xFFFFFFFF, 0xFF313338),
        surfaceContainerLow: c(0xFFFCFDFE, 0xFF292B30),
        surfaceContainer: c(0xFFE8ECF1, 0xFF383B41),
        surfaceContainerHigh: c(0xFFE2E6EC, 0xFF40434A),
        surfaceContainerHighest: c(0xFFDADFE6, 0xFF4A4D54),
        outline: c(0xFF85888D, 0xFF9B9EA4),
        outlineVariant: line,
        error: c(0xFFC42B1C, 0xFFFF99A4),
        onError: c(0xFFFFFFFF, 0xFF000000),
        inverseSurface: c(0xFF2C2C30, 0xFFF3F3F3),
        onInverseSurface: c(0xFFFFFFFF, 0xFF1A1A1A),
        inversePrimary: light ? accent.dark : accent.light,
      );
  final base = buildLook(
    scheme,
    font: Tokens.windowsFont,
    headings: FontWeight.w600,
    black: false,
    backdrop: c(0xFFE7EBF1, 0xFF1A1B1E),
    // The reader's docks, dark in both until the reader has its own look
    // here.
    bar: c(0xFF2C2C30, 0xFF33353A),
    onBar: Colors.white,
    barMark: accent.dark,
    onBarMark: Colors.black,
    barChosen: const Color(0xFF4A4D54),
    onBarChosen: Colors.white,
    badge: chosen,
    onBadge: ink,
    // On the page, which is white in the dark theme too.
    railTab: accent.light,
    railGrip: Colors.white,
    hero: c(0xFF2C2C30, 0xFF33353A),
    onHero: Colors.white,
    pageMark: accent.light,
    darkPageMark: accent.dark,
  );

  final small = RoundedRectangleBorder(borderRadius: BorderRadius.circular(4));
  final flyout = RoundedRectangleBorder(
    side: BorderSide(color: line),
    borderRadius: BorderRadius.circular(8),
  );
  // Windows' controls are 32 high, for a mouse.
  final button = ButtonStyle(
    shape: WidgetStatePropertyAll(small),
    minimumSize: const WidgetStatePropertyAll(Size(0, 32)),
    padding: const WidgetStatePropertyAll(
      EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    ),
    textStyle: WidgetStatePropertyAll(
      base.textTheme.bodyMedium!.copyWith(height: 20 / 14),
    ),
    iconSize: const WidgetStatePropertyAll(16),
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    visualDensity: VisualDensity.standard,
    elevation: const WidgetStatePropertyAll(0),
  );
  return base.copyWith(
    // Windows' apps don't ripple; what's under the pointer is a shade darker.
    splashFactory: NoSplash.splashFactory,
    hoverColor: ink.withValues(alpha: .045),
    focusColor: ink.withValues(alpha: .08),
    highlightColor: ink.withValues(alpha: .06),
    filledButtonTheme: FilledButtonThemeData(style: button),
    textButtonTheme: TextButtonThemeData(style: button),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: button.copyWith(
        backgroundColor: WidgetStatePropertyAll(scheme.surfaceContainerLowest),
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.disabled)
              ? scheme.outline
              : scheme.onSurface,
        ),
        side: WidgetStatePropertyAll(BorderSide(color: line)),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: ButtonStyle(
        shape: WidgetStatePropertyAll(small),
        minimumSize: const WidgetStatePropertyAll(Size.square(36)),
        padding: const WidgetStatePropertyAll(EdgeInsets.all(8)),
        iconSize: const WidgetStatePropertyAll(20),
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.disabled)
              ? scheme.outline
              : scheme.onSurface,
        ),
        backgroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? chosen : null,
        ),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.standard,
      ),
    ),
    menuTheme: MenuThemeData(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(scheme.surfaceContainerLowest),
        shape: WidgetStatePropertyAll(flyout),
        elevation: const WidgetStatePropertyAll(6),
        padding: const WidgetStatePropertyAll(EdgeInsets.all(4)),
      ),
    ),
    menuButtonTheme: MenuButtonThemeData(
      style: button.copyWith(
        minimumSize: const WidgetStatePropertyAll(Size(0, 34)),
        foregroundColor: WidgetStatePropertyAll(ink),
        iconColor: WidgetStatePropertyAll(ink),
        iconSize: const WidgetStatePropertyAll(20),
      ),
    ),
    actionIconTheme: ActionIconThemeData(
      backButtonIconBuilder: (_) => const Icon(WindowsIcons.back),
      closeButtonIconBuilder: (_) => const Icon(WindowsIcons.clear),
    ),
    chipTheme: base.chipTheme.copyWith(shape: small),
    popupMenuTheme: base.popupMenuTheme.copyWith(shape: flyout),
    dialogTheme: base.dialogTheme.copyWith(
      shape: flyout,
      titleTextStyle: base.textTheme.titleLarge!.copyWith(
        fontSize: 20,
        color: ink,
      ),
    ),
    bottomSheetTheme: base.bottomSheetTheme.copyWith(
      shape: RoundedRectangleBorder(
        side: BorderSide(color: line),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(8)),
      ),
      constraints: const BoxConstraints(maxWidth: 640),
    ),
    snackBarTheme: base.snackBarTheme.copyWith(
      width: 480,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    ),
    cardTheme: base.cardTheme.copyWith(shape: flyout),
    drawerTheme: const DrawerThemeData(
      endShape: RoundedRectangleBorder(
        borderRadius: BorderRadiusDirectional.horizontal(
          start: Radius.circular(8),
        ),
      ),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: ShapeDecoration(
        color: scheme.surfaceContainerLowest,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: line),
          borderRadius: BorderRadius.circular(4),
        ),
        shadows: const [
          BoxShadow(
            color: Color(0x24000000),
            blurRadius: 6,
            offset: Offset(0, 2),
          ),
        ],
      ),
      textStyle: base.textTheme.bodySmall!.copyWith(color: ink),
      waitDuration: const Duration(milliseconds: 500),
    ),
    scrollbarTheme: ScrollbarThemeData(
      thickness: const WidgetStatePropertyAll(6),
      radius: const Radius.circular(3),
      thumbColor: WidgetStatePropertyAll(scheme.outline.withValues(alpha: .7)),
    ),
  );
}
