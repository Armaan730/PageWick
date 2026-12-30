import 'package:material_ui/material_ui.dart';

import '../../app/parts/grouped_row.dart';
import '../../app/parts/shape_badge.dart';
import '../../app/parts/windows_parts.dart';
import '../../app/theme/tokens.dart';
import '../../app/windows_icons.dart';
import '../../core/platform/on_windows.dart';

/// One group of Settings: a heading, then its rows, each a card of its own
/// with its icon on a [badge]; on Windows, Windows' own cards and icons.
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
    if (onWindows) return _onWindows(theme);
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

  Widget _onWindows(ThemeData theme) => ListTileTheme.merge(
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
    minTileHeight: 48,
    visualDensity: VisualDensity.standard,
    horizontalTitleGap: 16,
    minLeadingWidth: 20,
    titleTextStyle: theme.textTheme.bodyMedium?.copyWith(height: 20 / 14),
    subtitleTextStyle: theme.textTheme.bodySmall?.copyWith(
      fontSize: 12,
      height: 16 / 12,
      color: theme.colorScheme.onSurfaceVariant,
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: Tokens.space4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 4,
        children: [
          if (title case final title?)
            Semantics(
              header: true,
              child: Padding(
                padding: const EdgeInsets.only(top: 18, bottom: 4),
                child: Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(height: 20 / 14),
                ),
              ),
            ),
          for (final child in children) WindowsCard(child: child),
        ],
      ),
    ),
  );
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
  Widget build(BuildContext context) => onWindows
      ? Icon(_windowsIcons[icon] ?? icon, size: 20)
      : switch (context.dependOnInheritedWidgetOfExactType<_Badge>()) {
          final badge? => ShapeBadge(icon: icon, shape: badge.shape),
          null => Icon(icon),
        };

  static final _windowsIcons = {
    Icons.brightness_6_outlined: WindowsIcons.theme,
    Icons.palette_outlined: WindowsIcons.accent,
    Icons.contrast: WindowsIcons.pageColour,
    Icons.menu_book_outlined: WindowsIcons.pdf,
    Icons.auto_stories_outlined: WindowsIcons.twoPages,
    Icons.brightness_high_outlined: WindowsIcons.display,
    Icons.file_copy_outlined: WindowsIcons.copies,
    Icons.history: WindowsIcons.history,
    Icons.playlist_remove: WindowsIcons.remove,
    Icons.backup_outlined: WindowsIcons.backup,
    Icons.settings_backup_restore: WindowsIcons.restore,
    Icons.update: WindowsIcons.update,
    Icons.system_update_outlined: WindowsIcons.update,
    Icons.new_releases_outlined: WindowsIcons.news,
    Icons.info_outline: WindowsIcons.info,
    Icons.code: WindowsIcons.code,
    Icons.bug_report_outlined: WindowsIcons.bug,
    Icons.privacy_tip_outlined: WindowsIcons.privacy,
    Icons.description_outlined: WindowsIcons.licence,
    Icons.receipt_long_outlined: WindowsIcons.log,
  };
}

/// A row of Settings that is on or off.
class SettingsSwitch extends StatelessWidget {
  const SettingsSwitch({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final under = switch (subtitle) {
      final subtitle? => Text(subtitle),
      null => null,
    };
    if (!onWindows) {
      return SwitchListTile(
        secondary: SettingsIcon(icon),
        title: Text(title),
        subtitle: under,
        value: value,
        onChanged: onChanged,
      );
    }
    return MergeSemantics(
      child: Semantics(
        toggled: value,
        child: ListTile(
          leading: SettingsIcon(icon),
          title: Text(title),
          subtitle: under,
          trailing: WindowsSwitch(on: value),
          onTap: () => onChanged(!value),
        ),
      ),
    );
  }
}

/// Settings on Windows: one of a few [choices], made on the row itself.
class SettingsChoice<T> extends StatelessWidget {
  const SettingsChoice({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    required this.choices,
    required this.chosen,
    required this.onChosen,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final List<(T, String)> choices;
  final T chosen;
  final ValueChanged<T> onChosen;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
    child: LayoutBuilder(
      builder: (context, constraints) {
        final choice = WindowsChoice(
          label: title,
          choices: choices,
          chosen: chosen,
          onChosen: onChosen,
        );
        final theme = ListTileTheme.of(context);
        final words = Row(
          spacing: 16,
          children: [
            SettingsIcon(icon),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: theme.titleTextStyle),
                  if (subtitle case final subtitle?)
                    Text(subtitle, style: theme.subtitleTextStyle),
                ],
              ),
            ),
          ],
        );
        // The button goes under the words when it would squeeze them.
        final large = MediaQuery.textScalerOf(context).scale(14) / 14;
        return constraints.maxWidth < 420 * large
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 8,
                children: [words, choice],
              )
            : Row(
                spacing: 16,
                children: [
                  Expanded(child: words),
                  choice,
                ],
              );
      },
    ),
  );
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
      trailing: onWindows
          ? const Icon(WindowsIcons.chevronRight, size: 16)
          : null,
      enabled: enabled,
      onTap: onTap,
    );
  }
}
