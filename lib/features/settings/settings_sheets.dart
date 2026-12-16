import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';
import '../../core/storage/tables.dart';
import '../../l10n/app_localizations.dart';
import 'reading_defaults_provider.dart';
import 'theme_mode_provider.dart';

/// Settings' choices, each in a sheet. Like the reader's Page colour sheet
/// (which Settings opens too), they don't dim the screen, so a new style or
/// theme can be seen on it before closing the sheet.
Future<void> _showChoice(BuildContext context, String title, Widget choice) =>
    showModalBottomSheet<void>(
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
    return SegmentedButton<ThemeMode>(
      segments: [
        for (final mode in ThemeMode.values)
          ButtonSegment(value: mode, label: Text(themeModeName(l10n, mode))),
      ],
      selected: {ref.watch(themeModeProvider)},
      // ref.read, not ref.watch, inside callbacks (PLAN.md, rule 5).
      onSelectionChanged: (choice) =>
          ref.read(themeModeProvider.notifier).set(choice.single),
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
        const SizedBox(height: Tokens.space2),
        Text(
          l10n.openWithNote,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

/// Desk blotter or Material, each shown as a small preview drawn with its
/// real colours in the current light or dark mode.
class _StylePicker extends ConsumerWidget {
  const _StylePicker();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final selected = ref.watch(appStyleProvider);
    return Row(
      children: [
        for (final (style, label) in [
          (AppStyle.blotter, l10n.styleBlotter),
          (AppStyle.material, l10n.styleMaterial),
        ]) ...[
          if (style != AppStyle.blotter) const SizedBox(width: Tokens.space3),
          Expanded(
            child: _StyleOption(
              style: style,
              label: label,
              selected: style == selected,
              onTap: () => ref.read(appStyleProvider.notifier).set(style),
            ),
          ),
        ],
      ],
    );
  }
}

class _StyleOption extends StatelessWidget {
  const _StyleOption({
    required this.style,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final AppStyle style;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final current = Theme.of(context);
    final preview = buildTheme(style, current.brightness);
    final scheme = preview.colorScheme;
    final decor = preview.extension<PageWickDecor>()!;
    final radius = BorderRadius.circular(Tokens.blotterRadius);
    return Semantics(
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      label: label,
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
