import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../app/parts/floating_panel.dart';
import '../../app/parts/grouped_row.dart';
import '../../app/theme/tokens.dart';
import '../../l10n/app_localizations.dart';
import '../reader/reader_bars.dart' show ReaderInsets;
import '../tools/tool_sheets.dart';
import 'form_filling.dart';

/// The choices of a list field, with [chosen] marked. Gives the index of
/// the one tapped, or null when the sheet is closed without choosing.
Future<int?> showFieldChoices(
  BuildContext context, {
  required FillableField field,
  required int? chosen,
}) => showToolSheet<int>(
  context,
  title: field.label,
  children: (context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return [
      for (final (index, option) in field.choices)
        _Choice(
          label: option,
          chosen: index == chosen,
          onTap: () => Navigator.of(context).pop(index),
        ),
      const SizedBox(height: Tokens.space3),
      Text(
        AppLocalizations.of(context).formChoicesNote,
        style: theme.textTheme.bodySmall?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
      ),
    ];
  },
);

/// The choices of a list field over the dock, where bars float. The page
/// and the dock can still be used.
class FieldChoicesPanel extends StatelessWidget {
  const FieldChoicesPanel({
    super.key,
    required this.field,
    required this.chosen,
    required this.onChosen,
  });

  final FillableField field;
  final int? chosen;
  final ValueChanged<int> onChosen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final choices = field.choices;
    final insets = ReaderInsets.of(context);
    final height = MediaQuery.sizeOf(context).height;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Tokens.space3),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 480,
          // Long lists scroll, and leave some of the page in sight.
          maxHeight: math.min(
            height * 0.55,
            height - insets.top - insets.bottom,
          ),
        ),
        child: FloatingPanel(
          radius: 36,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 4, 8, 12),
                  child: Semantics(
                    // Said when it opens: nothing else tells TalkBack.
                    liveRegion: true,
                    child: Text(
                      field.label,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontSize: 20,
                        height: 24 / 20,
                      ),
                    ),
                  ),
                ),
                for (final (i, (index, option)) in choices.indexed)
                  _GroupedChoice(
                    at: i,
                    count: choices.length,
                    label: option,
                    chosen: index == chosen,
                    onTap: () => onChosen(index),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A row of a group; the chosen one is a full pill in the style's green.
class _GroupedChoice extends StatelessWidget {
  const _GroupedChoice({
    required this.at,
    required this.count,
    required this.label,
    required this.chosen,
    required this.onTap,
  });

  final int at;
  final int count;
  final String label;
  final bool chosen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ink = chosen ? scheme.onSecondaryContainer : scheme.onSurface;
    const outer = Radius.circular(24);
    const inner = Radius.circular(8);
    return Padding(
      padding: EdgeInsets.only(top: at == 0 ? 0 : GroupedRow.gap),
      child: Semantics(
        inMutuallyExclusiveGroup: true,
        checked: chosen,
        button: true,
        excludeSemantics: true,
        label: label,
        onTap: onTap,
        child: Material(
          color: chosen ? scheme.secondaryContainer : scheme.surfaceContainer,
          clipBehavior: Clip.antiAlias,
          borderRadius: chosen
              ? BorderRadius.circular(28)
              : BorderRadius.vertical(
                  top: at == 0 ? outer : inner,
                  bottom: at == count - 1 ? outer : inner,
                ),
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: Tokens.space2,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        label,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: chosen
                              ? FontWeight.w700
                              : FontWeight.w400,
                          color: ink,
                        ),
                      ),
                    ),
                    const SizedBox(width: Tokens.space3),
                    Icon(
                      chosen
                          ? Icons.check_circle
                          : Icons.radio_button_unchecked,
                      color: ink,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Choice extends StatelessWidget {
  const _Choice({
    required this.label,
    required this.chosen,
    required this.onTap,
  });

  final String label;
  final bool chosen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: chosen,
      button: true,
      excludeSemantics: true,
      label: label,
      onTap: onTap,
      child: Material(
        color: chosen ? scheme.secondaryContainer : Colors.transparent,
        borderRadius: BorderRadius.circular(Tokens.space2),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 52),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Tokens.space3),
              child: Row(
                children: [
                  Icon(
                    chosen
                        ? Icons.radio_button_checked
                        : Icons.radio_button_unchecked,
                    color: scheme.primary,
                  ),
                  const SizedBox(width: Tokens.space4),
                  Expanded(
                    child: Text(
                      label,
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        color: chosen
                            ? scheme.onSecondaryContainer
                            : scheme.onSurface,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
