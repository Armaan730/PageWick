import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';

/// One group of Settings: a heading, then its rows on a bordered panel with
/// a line between each (the same panel as Home's Tools).
class SettingsGroup extends StatelessWidget {
  const SettingsGroup({super.key, required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              Tokens.space4,
              Tokens.space4 + Tokens.space1,
              Tokens.space4,
              Tokens.space2,
            ),
            child: Text(
              title,
              style: theme.textTheme.titleSmall?.copyWith(
                color: scheme.primary,
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Tokens.space4),
          // A Material, so a tapped row's ripple shows on the panel.
          child: Material(
            color: scheme.surfaceContainerLowest,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              side: BorderSide(color: scheme.outlineVariant),
              borderRadius: BorderRadius.circular(
                PageWickDecor.of(context).cardRadius,
              ),
            ),
            child: Column(
              children: [
                for (final (i, child) in children.indexed) ...[
                  if (i > 0)
                    const Divider(
                      height: 1,
                      indent: Tokens.space4,
                      endIndent: Tokens.space4,
                    ),
                  child,
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// A row of Settings that opens something. [value] is what it's set to now,
/// or how much there is, at the row's end; with large text it goes under
/// the name instead, where there's room for it.
class SettingsRow extends StatelessWidget {
  const SettingsRow({
    super.key,
    required this.icon,
    required this.title,
    this.value,
    this.subtitle,
    this.enabled = true,
    required this.onTap,
  }) : assert(value == null || subtitle == null);

  final IconData icon;
  final String title;
  final String? value;
  final String? subtitle;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final largeText = MediaQuery.textScalerOf(context).scale(10) > 13;
    final under = subtitle ?? (largeText ? value : null);
    return ListTile(
      leading: Icon(icon),
      title: Text(title),
      subtitle: under == null ? null : Text(under),
      trailing: value == null || largeText
          ? null
          : Text(
              value!,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
      enabled: enabled,
      onTap: onTap,
    );
  }
}
