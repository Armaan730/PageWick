import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_theme.dart';
import '../../app/theme/page_colour.dart';
import '../../app/theme/tokens.dart';
import '../../l10n/app_localizations.dart';
import '../settings/reading_defaults_provider.dart';

/// The colour of the pages, from white to black. The sheet doesn't dim the page, so each
/// choice can be seen on the real page before closing it.
Future<void> showPageColourSheet(BuildContext context) =>
    showModalBottomSheet<void>(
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
