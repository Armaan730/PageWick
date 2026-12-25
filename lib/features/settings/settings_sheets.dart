import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/parts/joined_buttons.dart';
import '../../app/theme/app_theme.dart';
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
    PageWickDecor.of(context).floatingBars
    ? showToolSheet<void>(
        context,
        title: title,
        dim: false,
        children: (_) => [const SizedBox(height: Tokens.space2), choice],
      )
    : showModalBottomSheet<void>(
        context: context,
        barrierColor: Colors.transparent,
        showDragHandle: true,
        // As tall as it needs: large text in landscape fills more than the
        // usual 9/16 of the screen.
        isScrollControlled: true,
        useSafeArea: true,
        builder: (context) => SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              Tokens.space6,
              0,
              Tokens.space6,
              Tokens.space6,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(title, style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: Tokens.space4),
                choice,
              ],
            ),
          ),
        ),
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
  AppStyle.blotter => l10n.styleBlotter,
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
        if (PageWickDecor.of(context).floatingBars)
          JoinedButtons(
            fill: true,
            choices: [
              for (final mode in ThemeMode.values)
                (mode, themeModeName(l10n, mode)),
            ],
            chosen: chosen,
            onChosen: choose,
          )
        else
          SegmentedButton<ThemeMode>(
            segments: [
              for (final mode in ThemeMode.values)
                ButtonSegment(
                  value: mode,
                  label: Text(themeModeName(l10n, mode)),
                ),
            ],
            selected: {chosen},
            onSelectionChanged: (choice) => choose(choice.single),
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
    if (PageWickDecor.of(context).floatingBars) {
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SegmentedButton<ScrollMode>(
          segments: [
            ButtonSegment(
              value: ScrollMode.continuous,
              icon: const Icon(Icons.swap_vert),
              label: Text(l10n.menuScroll),
            ),
            ButtonSegment(
              value: ScrollMode.paged,
              icon: const Icon(Icons.crop_portrait),
              label: Text(l10n.menuOnePage),
            ),
          ],
          selected: {mode},
          onSelectionChanged: (choice) =>
              ref.read(defaultModeProvider.notifier).set(choice.single),
        ),
        SegmentedButton<bool>(
          segments: [
            ButtonSegment(
              value: true,
              icon: const Icon(Icons.swap_horiz),
              label: Text(l10n.menuFitWidth),
            ),
            ButtonSegment(
              value: false,
              icon: const Icon(Icons.fit_screen_outlined),
              label: Text(l10n.menuFitPage),
            ),
          ],
          selected: {scrolls && fitWidth},
          // One page always shows the whole page.
          onSelectionChanged: scrolls
              ? (choice) => ref
                    .read(defaultFitWidthProvider.notifier)
                    .set(choice.single)
              : null,
        ),
        ...note,
      ],
    );
  }
}

/// The styles, each shown as a small preview drawn with its real colours in
/// the current light or dark mode.
class _StylePicker extends ConsumerWidget {
  const _StylePicker();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final selected = ref.watch(appStyleProvider);
    if (PageWickDecor.of(context).floatingBars) {
      // Only green so far, so there's nothing more to choose.
      return JoinedButtons(
        choices: [
          for (final style in AppStyle.values)
            (style, appStyleName(l10n, style)),
        ],
        chosen: selected,
        onChosen: ref.read(appStyleProvider.notifier).set,
      );
    }
    final leather = ref.watch(leatherProvider);
    final black = ref.watch(blackBackgroundsProvider);
    final colour = ref.watch(materialColourProvider);
    final scheme = ref.watch(materialSchemeProvider);
    final brightness = Theme.of(context).brightness;
    final styles = Row(
      children: [
        for (final (style, label) in [
          (AppStyle.blotter, l10n.styleBlotter),
          (AppStyle.material, l10n.styleMaterial),
          (AppStyle.expressive, l10n.styleExpressive),
        ]) ...[
          if (style != AppStyle.blotter) const SizedBox(width: Tokens.space3),
          Expanded(
            child: _StyleOption(
              preview: buildTheme(
                style,
                brightness,
                leather: leather,
                colour: colour,
                scheme: scheme,
                black: black,
              ),
              label: label,
              selected: style == selected,
              onTap: () => ref.read(appStyleProvider.notifier).set(style),
            ),
          ),
        ],
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        styles,
        // Each style's own choices. Material has more, so the sheet grows
        // for it and shrinks back.
        AnimatedSize(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : Tokens.barSlide,
          curve: Tokens.enterCurve,
          alignment: Alignment.topCenter,
          child: switch (selected) {
            AppStyle.blotter => const _LeatherPicker(),
            AppStyle.material => const _MaterialPicker(),
            // The picker above, once the theme has changed.
            AppStyle.expressive => const SizedBox(width: double.infinity),
          },
        ),
      ],
    );
  }
}

String _leatherName(AppLocalizations l10n, Leather leather) =>
    switch (leather) {
      Leather.green => l10n.leatherGreen,
      Leather.oxblood => l10n.leatherOxblood,
      Leather.navy => l10n.leatherNavy,
      Leather.walnut => l10n.leatherWalnut,
      Leather.black => l10n.leatherBlack,
    };

/// A heading in the Style sheet, with what's chosen after it: the swatches
/// under it have no names.
class _ChoiceHeading extends StatelessWidget {
  const _ChoiceHeading(this.title, {this.chosen});

  final String title;
  final String? chosen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text.rich(
      TextSpan(
        text: title,
        style: theme.textTheme.titleSmall,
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
    );
  }
}

/// Desk blotter's leather, each a swatch with its metal on it.
class _LeatherPicker extends ConsumerWidget {
  const _LeatherPicker();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final current = ref.watch(leatherProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: Tokens.space4),
        _ChoiceHeading(l10n.leatherLabel, chosen: _leatherName(l10n, current)),
        const SizedBox(height: Tokens.space2),
        Row(
          children: [
            for (final leather in Leather.values) ...[
              if (leather != Leather.values.first)
                const SizedBox(width: Tokens.space2),
              Expanded(
                child: _LeatherSwatch(
                  leather: leather,
                  label: l10n.leatherNamed(_leatherName(l10n, leather)),
                  selected: leather == current,
                  onTap: () => ref.read(leatherProvider.notifier).set(leather),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

class _LeatherSwatch extends StatelessWidget {
  const _LeatherSwatch({
    required this.leather,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final Leather leather;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final radius = BorderRadius.circular(Tokens.blotterRadius);
    return Semantics(
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        // A ring round the chosen one, with a gap so it shows on any leather.
        child: Container(
          height: 56,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            borderRadius: radius,
            border: Border.all(
              width: 2,
              color: selected ? scheme.primary : Colors.transparent,
            ),
          ),
          child: Container(
            alignment: Alignment.bottomCenter,
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 9),
            decoration: BoxDecoration(
              color: leather.light.leather,
              borderRadius: BorderRadius.circular(Tokens.blotterRadius - 4),
              // Dark leather on a dark sheet needs an edge.
              border: dark ? Border.all(color: scheme.outlineVariant) : null,
            ),
            child: Container(height: 3, color: leather.light.metal),
          ),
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: Tokens.space4),
        _ChoiceHeading(
          l10n.materialColourLabel,
          chosen: usesColour ? _colourName(l10n, colour) : null,
        ),
        // Moved by the circles' own margin, so they line up with the heading.
        Transform.translate(
          offset: const Offset(-(48 - _ColourCircle.size) / 2, 0),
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
              decoration: BoxDecoration(color: colour, shape: BoxShape.circle),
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

class _StyleOption extends StatelessWidget {
  const _StyleOption({
    required this.preview,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  /// The theme this choice gives.
  final ThemeData preview;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final current = Theme.of(context);
    final scheme = preview.colorScheme;
    final decor = preview.extension<PageWickDecor>()!;
    final radius = BorderRadius.circular(Tokens.blotterRadius);
    return Semantics(
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        child: Column(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOut,
              height: 88,
              decoration: BoxDecoration(
                color: scheme.surface,
                borderRadius: radius,
                border: Border.all(
                  color: selected
                      ? current.colorScheme.primary
                      : current.colorScheme.outlineVariant,
                  width: selected ? 2 : 1,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: _MiniScreen(scheme: scheme, decor: decor, theme: preview),
            ),
            const SizedBox(height: Tokens.space2),
            Text(
              label,
              style: current.textTheme.labelLarge?.copyWith(
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A few strokes of the style: its top bar, a list row with a
/// reading-progress line, and the tab bar with the selected tab's mark.
class _MiniScreen extends StatelessWidget {
  const _MiniScreen({
    required this.scheme,
    required this.decor,
    required this.theme,
  });

  final ColorScheme scheme;
  final PageWickDecor decor;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    Widget bar(double width, Color color, {double height = 4}) => Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(height / 2),
      ),
    );
    final barColor = theme.appBarTheme.backgroundColor ?? scheme.surface;
    final onBar = theme.appBarTheme.foregroundColor ?? scheme.onSurface;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          color: barColor,
          padding: const EdgeInsets.fromLTRB(
            Tokens.space2,
            Tokens.space2,
            Tokens.space2,
            0,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                AppLocalizations.of(context).appTitle,
                maxLines: 1,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontFamily: theme.textTheme.titleLarge?.fontFamily,
                  color: onBar,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.all(Tokens.space2),
            child: Row(
              children: [
                Container(
                  width: 14,
                  height: 20,
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerLowest,
                    border: Border.all(color: decor.thumbnailBorder),
                    borderRadius: BorderRadius.circular(
                      decor.thumbnailRadius / 2,
                    ),
                  ),
                ),
                const SizedBox(width: Tokens.space2),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      bar(48, scheme.onSurface.withValues(alpha: 0.7)),
                      const SizedBox(height: Tokens.space1),
                      Stack(
                        children: [
                          bar(double.infinity, decor.progressTrack, height: 2),
                          bar(22, decor.progressFill, height: 2),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        // Home's tab bar, with the selected tab's pill.
        Container(
          height: 10,
          color: decor.barBackground,
          alignment: AlignmentDirectional.centerStart,
          padding: const EdgeInsetsDirectional.only(start: Tokens.space2),
          child: bar(14, decor.tabPill, height: 6),
        ),
      ],
    );
  }
}
