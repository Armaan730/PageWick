import 'package:material_ui/material_ui.dart';

import '../../app/parts/grouped_row.dart';
import '../../app/parts/shape_badge.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';

/// One group of Settings: a heading, then its rows on a bordered panel with
/// a line between each (the same panel as Home's Tools). Where bars float
/// each row is a card of its own, and its icon on a [badge].
class SettingsGroup extends StatelessWidget {
  const SettingsGroup({
    super.key,
    required this.title,
    this.badge = BadgeShape.clover,
    required this.children,
  });

  /// Null for the only group on a screen.
  final String? title;

  /// Behind the icons ([SettingsIcon]) where bars float.
  final BadgeShape badge;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final floating = PageWickDecor.of(context).floatingBars;
    final heading = [
      if (title case final title?)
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
              style: floating
                  ? theme.textTheme.titleMedium?.copyWith(fontSize: 18)
                  : theme.textTheme.titleSmall?.copyWith(color: scheme.primary),
            ),
          ),
        ),
    ];
    if (floating) {
      return _Badge(
        shape: badge,
        child: ListTileTheme.merge(
          contentPadding: const EdgeInsetsDirectional.only(
            start: Tokens.space3,
            end: Tokens.space4,
          ),
          minTileHeight: 64,
          horizontalTitleGap: 14,
          titleTextStyle: theme.textTheme.titleMedium?.copyWith(
            fontSize: 16,
            height: 20 / 16,
          ),
          subtitleTextStyle: theme.textTheme.bodySmall?.copyWith(
            fontSize: 13,
            height: 17 / 13,
            color: scheme.onSurfaceVariant,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ...heading,
              for (final (i, child) in children.indexed)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: Tokens.space4,
                  ),
                  child: GroupedRow(
                    index: i,
                    count: children.length,
                    child: child,
                  ),
                ),
            ],
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ...heading,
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

/// Tells a group's icons which shape goes behind them.
class _Badge extends InheritedWidget {
  const _Badge({required this.shape, required super.child});

  final BadgeShape shape;

  @override
  bool updateShouldNotify(_Badge old) => old.shape != shape;
}

/// The icon of a row in a [SettingsGroup]: on the group's badge where bars
/// float, else plain.
class SettingsIcon extends StatelessWidget {
  const SettingsIcon(this.icon, {super.key});

  final IconData icon;

  @override
  Widget build(BuildContext context) =>
      switch (context.dependOnInheritedWidgetOfExactType<_Badge>()) {
        final badge? => ShapeBadge(icon: icon, shape: badge.shape),
        null => Icon(icon),
      };
}

/// A row of Settings that opens something. [value] is what it's set to now,
/// or how much there is, at the row's end; with large text, and where bars
/// float, it goes under the name instead, where there's room for it.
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
    final valueUnder =
        PageWickDecor.of(context).floatingBars ||
        MediaQuery.textScalerOf(context).scale(10) > 13;
    final under = subtitle ?? (valueUnder ? value : null);
    return ListTile(
      leading: SettingsIcon(icon),
      title: Text(title),
      subtitle: under == null ? null : Text(under),
      trailing: value == null || valueUnder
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
