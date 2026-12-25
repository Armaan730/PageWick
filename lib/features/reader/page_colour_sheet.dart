import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/parts/floating_panel.dart';
import '../../app/parts/shape_badge.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/page_colour.dart';
import '../../app/theme/tokens.dart';
import '../../l10n/app_localizations.dart';
import '../settings/reading_defaults_provider.dart';

/// The colour of the pages, from white to black. The sheet doesn't dim the page, so each
/// choice can be seen on the real page before closing it.
Future<void> showPageColourSheet(BuildContext context) =>
    PageWickDecor.of(context).floatingBars
    ? showFloatingSheet<void>(
        context,
        dim: false,
        builder: (_) => const PageColourPanel(),
      )
    : showModalBottomSheet<void>(
        context: context,
        barrierColor: Colors.transparent,
        showDragHandle: true,
        // As tall as it needs: two rows are more than 9/16 of a small screen.
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => const PageColourChooser(),
      );

class PageColourChooser extends ConsumerWidget {
  const PageColourChooser({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final current = ref.watch(pageColourProvider);
    // Scrolls when it doesn't fit, as with large text in landscape.
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          Tokens.space6,
          0,
          Tokens.space6,
          Tokens.space6,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.pageColourTitle,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: Tokens.space4),
            // Three to a row: the pale pages, then green and the dark ones.
            for (final row in [
              PageColour.values.sublist(0, 3),
              PageColour.values.sublist(3),
            ]) ...[
              if (row.first != PageColour.values.first)
                const SizedBox(height: Tokens.space2),
              Row(
                children: [
                  for (final colour in row) ...[
                    if (colour != row.first)
                      const SizedBox(width: Tokens.space3),
                    Expanded(
                      child: _Swatch(
                        colour: colour,
                        label: pageColourName(l10n, colour),
                        selected: colour == current,
                        onTap: () =>
                            ref.read(pageColourProvider.notifier).set(colour),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// The page colours in one row, for the panel over the reader's dock.
class PageColourPanel extends ConsumerWidget {
  const PageColourPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final current = ref.watch(pageColourProvider);
    const colours = PageColour.values;
    // Two rows once the names need the room. Measured at their size:
    // Android enlarges big text less than small.
    final perRow = MediaQuery.textScalerOf(context).scale(12) > 12 * 1.3
        ? 3
        : colours.length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, Tokens.space4, 10, Tokens.space3),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Semantics(
              header: true,
              namesRoute: true,
              child: Text(
                l10n.pageColourTitle,
                style: theme.textTheme.titleLarge?.copyWith(fontSize: 20),
              ),
            ),
          ),
          const SizedBox(height: Tokens.space2),
          for (var i = 0; i < colours.length; i += perRow)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final colour in colours.sublist(i, i + perRow))
                  Expanded(
                    child: _Dot(
                      colour: colour,
                      label: pageColourName(l10n, colour),
                      selected: colour == current,
                      onTap: () =>
                          ref.read(pageColourProvider.notifier).set(colour),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

/// A round bit of paper in that colour, with type on it. The chosen one has
/// a honey rim of another shape.
class _Dot extends StatelessWidget {
  const _Dot({
    required this.colour,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final PageColour colour;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final paper = ShapeDecoration(
      color: colour.apply(Colors.white),
      shape: selected
          ? cookieShape()
          : CircleBorder(side: BorderSide(color: scheme.outline)),
    );
    return Semantics(
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: Tokens.space1),
          child: Column(
            children: [
              Container(
                width: 52,
                height: 52,
                alignment: Alignment.center,
                decoration: selected
                    ? ShapeDecoration(
                        color: PageWickDecor.of(context).barMark,
                        shape: cookieShape(),
                      )
                    : null,
                child: Container(
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  decoration: paper,
                  child: Text(
                    'Aa',
                    textScaler: TextScaler.noScaling,
                    style: TextStyle(
                      fontFamily: Tokens.serif,
                      fontSize: 17,
                      color: colour.apply(Colors.black),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: Tokens.space1),
              Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  height: 16 / 13,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
                  color: scheme.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String pageColourName(AppLocalizations l10n, PageColour colour) =>
    switch (colour) {
      PageColour.normal => l10n.pageColourNormal,
      PageColour.grey => l10n.pageColourGrey,
      PageColour.sepia => l10n.pageColourSepia,
      PageColour.green => l10n.pageColourGreen,
      PageColour.night => l10n.pageColourNight,
      PageColour.black => l10n.pageColourBlack,
    };

/// A small page in that colour, with a line of type on it.
class _Swatch extends StatelessWidget {
  const _Swatch({
    required this.colour,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final PageColour colour;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final decor = PageWickDecor.of(context);
    final paper = colour.apply(Colors.white);
    final ink = colour.apply(Colors.black);
    return Semantics(
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(Tokens.blotterRadius),
        child: Padding(
          padding: const EdgeInsets.all(Tokens.space1),
          child: Column(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                height: 60,
                decoration: BoxDecoration(
                  color: paper,
                  borderRadius: BorderRadius.circular(decor.thumbnailRadius),
                  border: Border.all(
                    color: selected
                        ? theme.colorScheme.primary
                        : decor.thumbnailBorder,
                    width: selected ? 2 : 1,
                  ),
                ),
                alignment: Alignment.center,
                child: Text(
                  'Aa',
                  style: TextStyle(
                    fontFamily: Tokens.serif,
                    fontSize: 24,
                    color: ink,
                  ),
                ),
              ),
              const SizedBox(height: Tokens.space2),
              Text(
                label,
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
