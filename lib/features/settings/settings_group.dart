import 'package:material_ui/material_ui.dart';

import '../../app/parts/grouped_row.dart';
import '../../app/parts/shape_badge.dart';
import '../../app/theme/tokens.dart';

/// One group of Settings: a heading, then its rows, each a card of its own
/// with its icon on a [badge].
class SettingsGroup extends StatelessWidget {
  const SettingsGroup({
    super.key,
    required this.title,
    this.badge = BadgeShape.clover,
    required this.children,
  });

  /// Null for the only group on a screen.
  final String? title;

  /// Behind the icons ([SettingsIcon]).
  final BadgeShape badge;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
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
              style: theme.textTheme.titleMedium?.copyWith(fontSize: 18),
            ),
          ),
        ),
    ];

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
                padding: const EdgeInsets.symmetric(horizontal: Tokens.space4),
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
}

/// Tells a group's icons which shape goes behind them.
class _Badge extends InheritedWidget {
  const _Badge({required this.shape, required super.child});

  final BadgeShape shape;

  @override
  bool updateShouldNotify(_Badge old) => old.shape != shape;
}

/// The icon of a row in a [SettingsGroup]: on the group's badge,
/// or plain outside one.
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
/// or how much there is, under the name.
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
    final under = subtitle ?? value;
    return ListTile(
      leading: SettingsIcon(icon),
      title: Text(title),
      subtitle: under == null ? null : Text(under),
      enabled: enabled,
      onTap: onTap,
    );
  }
}
