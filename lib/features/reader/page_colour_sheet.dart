import 'dart:math' as math;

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
    showFloatingSheet<void>(
      context,
      dim: false,
      builder: (_) => const PageColourPanel(),
    );

/// The page colours in one row, for the panel over the reader's dock.
class PageColourPanel extends ConsumerWidget {
  const PageColourPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final current = ref.watch(pageColourProvider);
    const colours = PageColour.values;
    final names = [for (final c in colours) pageColourName(l10n, c)];
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, Tokens.space4, 10, Tokens.space3),
      child: LayoutBuilder(
        builder: (context, constraints) {
          // Two rows when the dots or their names need the room.
          final each = constraints.maxWidth / colours.length;
          final perRow = each < _Dot.size || _widest(context, names) > each
              ? 3
              : colours.length;
          return Column(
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
          );
        },
      ),
    );
  }

  /// How wide the longest of [names] is when it's the chosen one.
  static double _widest(BuildContext context, List<String> names) {
    final painter = TextPainter(
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    );
    var widest = 0.0;
    for (final name in names) {
      painter
        ..text = TextSpan(
          text: name,
          style: DefaultTextStyle.of(context).style.merge(_Dot.nameStyle(true)),
        )
        ..layout();
      widest = math.max(widest, painter.width);
    }
    painter.dispose();
    return widest;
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

  static const size = 52.0;

  static TextStyle nameStyle(bool selected) => TextStyle(
    fontSize: 13,
    height: 16 / 13,
    fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
  );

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
                width: size,
                height: size,
                alignment: Alignment.center,
                decoration: selected
                    ? ShapeDecoration(
                        color: PageWickDecor.of(context).barMark,
                        // Honey alone is faint on a pale sheet.
                        shape: cookieShape(
                          side: BorderSide(color: scheme.outline),
                        ),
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
                style: nameStyle(selected).copyWith(color: scheme.onSurface),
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
