import 'package:material_ui/material_ui.dart';

import '../../app/theme/tokens.dart';
import '../../l10n/app_localizations.dart';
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
