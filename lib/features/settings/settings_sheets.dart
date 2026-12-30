import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/parts/joined_buttons.dart';
import '../../app/parts/shape_badge.dart';
import '../../app/theme/tokens.dart';
import '../../core/storage/tables.dart';
import '../../l10n/app_localizations.dart';
import '../tools/tool_sheets.dart';
import 'reading_defaults_provider.dart';
import 'theme_mode_provider.dart';

/// Settings' choices, each in a sheet. Like the reader's Page colour sheet
/// (which Settings opens too), they don't dim the screen, so a new style or
/// theme can be seen on it before closing the sheet.
Future<void> _showChoice(BuildContext context, String title, Widget choice) =>
    showToolSheet<void>(
      context,
      title: title,
      dim: false,
      children: (_) => [const SizedBox(height: Tokens.space2), choice],
    );

Future<void> showStyleSheet(BuildContext context) => _showChoice(
  context,
  AppLocalizations.of(context).styleLabel,
  const _StylePicker(),
);

Future<void> showThemeSheet(BuildContext context) => _showChoice(
  context,
  AppLocalizations.of(context).themeLabel,
  const _ThemePicker(),
);

Future<void> showOpenWithSheet(BuildContext context) => _showChoice(
  context,
  AppLocalizations.of(context).pdfsOpenWith,
  const _OpenWithPicker(),
);

String themeModeName(AppLocalizations l10n, ThemeMode mode) => switch (mode) {
  ThemeMode.system => l10n.themeSystem,
  ThemeMode.light => l10n.themeLight,
  ThemeMode.dark => l10n.themeDark,
};

String appStyleName(AppLocalizations l10n, AppStyle style) => switch (style) {
  AppStyle.material => l10n.styleMaterial,
  AppStyle.expressive => l10n.styleExpressive,
};

/// "Dark, black". Black backgrounds go unsaid while the theme is Light,
/// where they change nothing.
String themeSummary(
  AppLocalizations l10n,
  ThemeMode mode, {
  required bool black,
}) => switch (mode) {
  ThemeMode.dark when black => l10n.themeDarkBlack,
  ThemeMode.system when black => l10n.themeSystemBlack,
  _ => themeModeName(l10n, mode),
};

/// "Scroll, fit width". One page always shows the whole page, so it has no
/// fit to name.
String openWithSummary(
  AppLocalizations l10n, {
  required ScrollMode mode,
  required bool fitWidth,
}) => switch (mode) {
  ScrollMode.paged => l10n.menuOnePage,
  ScrollMode.continuous when fitWidth => l10n.openWithScrollFitWidth,
  ScrollMode.continuous => l10n.openWithScrollFitPage,
};

class _ThemePicker extends ConsumerWidget {
  const _ThemePicker();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final chosen = ref.watch(themeModeProvider);
    // ref.read, not ref.watch, inside callbacks (PLAN.md, rule 5).
    void choose(ThemeMode mode) =>
        ref.read(themeModeProvider.notifier).set(mode);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        JoinedButtons(
          fill: true,
          choices: [
            for (final mode in ThemeMode.values)
              (mode, themeModeName(l10n, mode)),
          ],
          chosen: chosen,
          onChosen: choose,
        ),
        const SizedBox(height: Tokens.space2),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.blackBackgrounds),
          subtitle: Text(l10n.blackBackgroundsNote),
          value: ref.watch(blackBackgroundsProvider),
          onChanged: ref.read(blackBackgroundsProvider.notifier).set,
        ),
      ],
    );
  }
}

/// The same two toggles as the reader's ⋮ menu. Each PDF remembers its own
/// Scroll or One page once opened; the fit is for all of them.
class _OpenWithPicker extends ConsumerWidget {
  const _OpenWithPicker();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final mode = ref.watch(defaultModeProvider);
    final fitWidth = ref.watch(defaultFitWidthProvider);
    final scrolls = mode == ScrollMode.continuous;
    final note = [
      const SizedBox(height: Tokens.space2),
      Text(
        l10n.openWithNote,
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        JoinedButtons(
          fill: true,
          choices: [
            (ScrollMode.continuous, l10n.menuScroll),
            (ScrollMode.paged, l10n.menuOnePage),
          ],
          chosen: mode,
          onChosen: ref.read(defaultModeProvider.notifier).set,
        ),
        const SizedBox(height: Tokens.space2),
        JoinedButtons(
          fill: true,
          choices: [(true, l10n.menuFitWidth), (false, l10n.menuFitPage)],
          chosen: scrolls && fitWidth,
          // One page always shows the whole page.
          onChosen: scrolls
              ? ref.read(defaultFitWidthProvider.notifier).set
              : null,
        ),
        ...note,
      ],
    );
  }
}

/// The styles, with the chosen one's own choices under them.
class _StylePicker extends ConsumerWidget {
  const _StylePicker();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final selected = ref.watch(appStyleProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        JoinedButtons(
          fill: true,
          choices: [
            for (final style in AppStyle.values)
              (style, appStyleName(l10n, style)),
          ],
          chosen: selected,
          onChosen: ref.read(appStyleProvider.notifier).set,
        ),
        const SizedBox(height: Tokens.space6),
        // The two aren't the same height, so the sheet grows or shrinks.
        AnimatedSize(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : Tokens.barSlide,
          curve: Tokens.enterCurve,
          alignment: Alignment.topCenter,
          child: switch (selected) {
            AppStyle.expressive => const _ExpressivePicker(),
            AppStyle.material => const _MaterialPicker(),
          },
        ),
      ],
    );
  }
}

String expressiveColourName(AppLocalizations l10n, ExpressiveColour colour) =>
    switch (colour) {
      ExpressiveColour.green => l10n.expressiveGreen,
      ExpressiveColour.oxblood => l10n.expressiveOxblood,
      ExpressiveColour.navy => l10n.expressiveNavy,
      ExpressiveColour.walnut => l10n.expressiveWalnut,
      ExpressiveColour.teal => l10n.expressiveTeal,
      ExpressiveColour.dusk => l10n.expressiveDusk,
      ExpressiveColour.black => l10n.expressiveBlack,
    };

/// The style, with its colour where that's part of the choice: "Expressive,
/// green".
String styleSummary(
  AppLocalizations l10n,
  AppStyle style,
  ExpressiveColour colour,
) => style == AppStyle.expressive
    ? l10n.styleWithColour(
        appStyleName(l10n, style),
        expressiveColourName(l10n, colour).toLowerCase(),
      )
    : appStyleName(l10n, style);

/// Expressive's colours, each a shape in the main one with its other two on
/// it.
class _ExpressivePicker extends ConsumerWidget {
  const _ExpressivePicker();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final current = ref.watch(expressiveColourProvider);
    // Three to a row once large text needs the width.
    final columns = MediaQuery.textScalerOf(context).scale(14) > 14 * 1.3
        ? 3
        : 4;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ChoiceHeading(l10n.materialColourLabel),
        const SizedBox(height: Tokens.space3),
        LayoutBuilder(
          builder: (context, constraints) => Wrap(
            runSpacing: Tokens.space3,
            children: [
              for (final colour in ExpressiveColour.values)
                SizedBox(
                  width: constraints.maxWidth / columns,
                  child: _ExpressiveSwatch(
                    colours: colour.light,
                    name: expressiveColourName(l10n, colour),
                    selected: colour == current,
                    onTap: () =>
                        ref.read(expressiveColourProvider.notifier).set(colour),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Round a dark colour on a dark sheet, which it hardly shows on.
BorderSide _edge(ColorScheme scheme) => scheme.brightness == Brightness.dark
    ? BorderSide(color: scheme.outline)
    : BorderSide.none;

class _ExpressiveSwatch extends StatelessWidget {
  const _ExpressiveSwatch({
    required this.colours,
    required this.name,
    required this.selected,
    required this.onTap,
  });

  static const double _size = 68;

  final ExpressivePalette colours;
  final String name;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      label: AppLocalizations.of(context).annotationColour(name),
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: Tokens.space1),
          child: Column(
            children: [
              SizedBox.square(
                dimension: _size,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    DecoratedBox(
                      decoration: ShapeDecoration(
                        color: colours.primary,
                        shape: selected
                            ? cookieShape(side: _edge(scheme))
                            : CircleBorder(side: _edge(scheme)),
                      ),
                      child: Center(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          spacing: 2,
                          children: [
                            _dot(colours.honey, 23, 12),
                            _dot(colours.lilac, 19, 7),
                          ],
                        ),
                      ),
                    ),
                    if (selected)
                      PositionedDirectional(
                        end: -5,
                        top: -5,
                        child: Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            color: scheme.onSurface,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: scheme.surfaceContainerLow,
                              width: 3,
                            ),
                          ),
                          child: Icon(
                            Icons.check,
                            size: 18,
                            color: scheme.surface,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  name,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
                    color: scheme.onSurface,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _dot(Color colour, double width, double radius) => Container(
    width: width,
    height: 23,
    decoration: BoxDecoration(
      color: colour,
      borderRadius: BorderRadius.circular(radius),
    ),
  );
}

/// A heading in the Style sheet, with what's chosen after it where the
/// choices under it have no names.
class _ChoiceHeading extends StatelessWidget {
  const _ChoiceHeading(this.title, {this.chosen});

  final String title;
  final String? chosen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      header: true,
      child: Text.rich(
        TextSpan(
          text: title,
          style: theme.textTheme.titleMedium?.copyWith(fontSize: 18),
          children: [
            if (chosen != null)
              TextSpan(
                text: '  $chosen',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

String _colourName(AppLocalizations l10n, MaterialColour colour) =>
    switch (colour) {
      MaterialColour.brown => l10n.materialColourBrown,
      MaterialColour.slate => l10n.materialColourSlate,
      MaterialColour.teal => l10n.materialColourTeal,
      MaterialColour.mist => l10n.materialColourMist,
      MaterialColour.sage => l10n.materialColourSage,
      MaterialColour.dusk => l10n.materialColourDusk,
    };

/// A scheme's name, and what it does in a few words.
(String, String) _schemeText(AppLocalizations l10n, MaterialScheme scheme) =>
    switch (scheme) {
      MaterialScheme.tonalSpot => (
        l10n.materialSchemeTonalSpot,
        l10n.materialSchemeTonalSpotNote,
      ),
      MaterialScheme.neutral => (
        l10n.materialSchemeNeutral,
        l10n.materialSchemeNeutralNote,
      ),
      MaterialScheme.vibrant => (
        l10n.materialSchemeVibrant,
        l10n.materialSchemeVibrantNote,
      ),
      MaterialScheme.expressive => (
        l10n.materialSchemeExpressive,
        l10n.materialSchemeExpressiveNote,
      ),
      MaterialScheme.fidelity => (
        l10n.materialSchemeFidelity,
        l10n.materialSchemeFidelityNote,
      ),
      MaterialScheme.monochrome => (
        l10n.materialSchemeMonochrome,
        l10n.materialSchemeMonochromeNote,
      ),
    };

/// The Material style's colour and scheme. Any colour goes with any scheme,
/// except Monochrome, which has no use for one.
class _MaterialPicker extends ConsumerWidget {
  const _MaterialPicker();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final soft = Theme.of(context).colorScheme.onSurfaceVariant;
    final colour = ref.watch(materialColourProvider);
    final scheme = ref.watch(materialSchemeProvider);
    final usesColour = scheme != MaterialScheme.monochrome;
    const margin = (48 - _ColourCircle.size) / 2;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ChoiceHeading(
          l10n.materialColourLabel,
          chosen: usesColour ? _colourName(l10n, colour) : null,
        ),
        // Moved by the circles' own margin, so they line up with the heading.
        Transform.translate(
          offset: Offset(
            Directionality.of(context) == TextDirection.ltr ? -margin : margin,
            0,
          ),
          child: Wrap(
            children: [
              for (final c in MaterialColour.values)
                _ColourCircle(
                  colour: c.seed,
                  label: l10n.annotationColour(_colourName(l10n, c)),
                  selected: usesColour && c == colour,
                  onTap: usesColour
                      ? () => ref.read(materialColourProvider.notifier).set(c)
                      : null,
                ),
            ],
          ),
        ),
        const SizedBox(height: Tokens.space2),
        _ChoiceHeading(l10n.materialSchemeLabel),
        Wrap(
          spacing: Tokens.space2,
          children: [
            for (final s in MaterialScheme.values)
              ChoiceChip(
                label: Text(_schemeText(l10n, s).$1),
                selected: s == scheme,
                onSelected: (_) =>
                    ref.read(materialSchemeProvider.notifier).set(s),
              ),
          ],
        ),
        const SizedBox(height: Tokens.space1),
        Text(
          _schemeText(l10n, scheme).$2,
          style: text.bodyMedium?.copyWith(color: soft),
        ),
      ],
    );
  }
}

/// One seed colour: a circle in a 48 dp target, ticked when chosen.
class _ColourCircle extends StatelessWidget {
  const _ColourCircle({
    required this.colour,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  static const double size = 36;

  final Color colour;
  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    enabled: onTap != null,
    selected: selected,
    inMutuallyExclusiveGroup: true,
    label: label,
    onTap: onTap,
    excludeSemantics: true,
    child: InkResponse(
      onTap: onTap,
      radius: 24,
      child: SizedBox.square(
        dimension: 48,
        child: Center(
          child: Opacity(
            opacity: onTap == null ? 0.38 : 1,
            child: Container(
              width: size,
              height: size,
              decoration: ShapeDecoration(
                color: colour,
                shape: CircleBorder(side: _edge(Theme.of(context).colorScheme)),
              ),
              child: selected
                  ? const Icon(Icons.check, size: 20, color: Colors.white)
                  : null,
            ),
          ),
        ),
      ),
    ),
  );
}
