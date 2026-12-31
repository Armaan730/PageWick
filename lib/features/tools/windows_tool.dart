import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/parts/windows_parts.dart';
import '../../app/typing.dart';
import '../../app/windows_icons.dart';
import '../../l10n/app_localizations.dart';

/// A page tool on Windows: the pages in a panel on the left, under the
/// tool's name and its commands, and on the right the choices, with the main
/// button always in sight at the bottom.
class WindowsTool extends StatelessWidget {
  const WindowsTool({
    super.key,
    required this.title,
    required this.subtitle,
    this.end,
    this.commands = const [],
    this.status,
    this.onUnselect,
    this.side = const [],
    this.bottom = const [],
    required this.child,
  });

  final String title;

  /// What it's working on.
  final String subtitle;

  /// Across from its name.
  final Widget? end;

  /// In a row over the pages, and done by their keys. Null is a line between
  /// two.
  final List<MenuChoice?> commands;

  /// Across from the commands: how much is selected.
  final String? status;

  /// Escape, while something is selected; without it, Escape closes the tool.
  final VoidCallback? onUnselect;

  /// The choices, from the top. With none, and nothing at the [bottom], the
  /// pages have the whole window.
  final List<Widget> side;

  /// The main button and what's said about it.
  final List<Widget> bottom;
  final Widget child;

  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (onUnselect case final onUnselect?
        when event.logicalKey == LogicalKeyboardKey.escape) {
      onUnselect();
      return KeyEventResult.handled;
    }
    if (isTyping) return KeyEventResult.ignored;
    for (final command in commands) {
      final onTap = command?.onTap;
      final accepted =
          command?.keys?.accepts(event, HardwareKeyboard.instance) ?? false;
      if (onTap != null && accepted) {
        onTap();
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final alone = side.isEmpty && bottom.isEmpty;
    return FocusScope(
      autofocus: true,
      onKeyEvent: _onKey,
      child: Scaffold(
        body: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: FocusTraversalGroup(
                child: Padding(
                  padding: const EdgeInsetsDirectional.only(
                    start: 8,
                    bottom: 8,
                  ),
                  child: WindowsPanel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 16, 24, 8),
                          child: _Header(
                            title: title,
                            subtitle: subtitle,
                            end: end,
                          ),
                        ),
                        if (commands.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: _Commands(
                              commands: commands,
                              status: status,
                            ),
                          ),
                        Expanded(child: child),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (alone)
              const SizedBox(width: 8)
            else
              SizedBox(
                width: wide ? 300 : 240,
                child: FocusTraversalGroup(child: _side(wide ? 20 : 12)),
              ),
          ],
        ),
      ),
    );
  }

  Widget _side(double margin) => LayoutBuilder(
    builder: (context, constraints) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(margin, 16, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: side,
            ),
          ),
        ),
        // With large text in a low window it leaves room for the choices.
        ConstrainedBox(
          constraints: BoxConstraints(maxHeight: constraints.maxHeight * .7),
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(margin, 12, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: bottom,
            ),
          ),
        ),
      ],
    ),
  );
}

class _Header extends StatelessWidget {
  const _Header({
    required this.title,
    required this.subtitle,
    required this.end,
  });

  final String title;
  final String subtitle;
  final Widget? end;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => Row(
      children: [
        IconButton(
          icon: const Icon(WindowsIcons.back),
          tooltip: MaterialLocalizations.of(context).backButtonTooltip,
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: constraints.maxWidth * (end == null ? .75 : .5),
                ),
                child: Semantics(
                  header: true,
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: windowsTitleStyle(context),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (end case final end?) ...[const SizedBox(width: 12), end],
      ],
    ),
  );
}

/// The commands, by name while there's room and otherwise by their icons.
class _Commands extends StatelessWidget {
  const _Commands({required this.commands, required this.status});

  final List<MenuChoice?> commands;
  final String? status;

  static const _icon = 36.0;
  static const _line = 17.0;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final style = Theme.of(context).textTheme.bodyMedium!;
    final statusStyle = style.copyWith(color: scheme.onSurfaceVariant);
    double widthOf(String text) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      )..layout();
      final width = painter.width;
      painter.dispose();
      return width;
    }

    // An icon, its name and what's round them.
    final needed =
        commands.fold(
          0.0,
          (sum, command) =>
              sum +
              switch (command) {
                null => _line,
                MenuChoice(bare: true) => _icon,
                _ => widthOf(command.name) + 52,
              },
        ) +
        (status == null ? 0 : widthOf(status!) + 24);
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: scheme.outlineVariant)),
      ),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: LayoutBuilder(
          builder: (context, constraints) => Row(
            children: [
              for (final command in commands)
                if (command == null)
                  SizedBox(
                    width: _line,
                    height: 20,
                    child: VerticalDivider(color: scheme.outlineVariant),
                  )
                else
                  _button(
                    command,
                    named: !command.bare && needed <= constraints.maxWidth,
                  ),
              if (status case final status?)
                Expanded(
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      status,
                      textAlign: TextAlign.end,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: statusStyle,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _button(MenuChoice command, {required bool named}) {
    final off = command.onTap == null ? command.offReason : null;
    if (!named) {
      return IconButton(
        icon: Icon(command.icon),
        tooltip: off == null ? command.name : '${command.name}. $off',
        onPressed: command.onTap,
      );
    }
    final button = TextButton.icon(
      style: const ButtonStyle(
        iconSize: WidgetStatePropertyAll(20),
        padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 10)),
        minimumSize: WidgetStatePropertyAll(Size(0, 36)),
      ),
      icon: Icon(command.icon),
      label: Text(command.name, maxLines: 1),
      onPressed: command.onTap,
    );
    return _Inked(
      child: off == null ? button : Tooltip(message: off, child: button),
    );
  }
}

/// Text buttons in the text's own colour rather than the accent.
class _Inked extends StatelessWidget {
  const _Inked({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ink = WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.disabled)
          ? scheme.outline
          : scheme.onSurface,
    );
    return TextButtonTheme(
      data: TextButtonThemeData(
        style: TextButtonTheme.of(context).style
            ?.copyWith(foregroundColor: ink, iconColor: ink),
      ),
      child: child,
    );
  }
}

/// A heading at the side.
class ToolHeading extends StatelessWidget {
  const ToolHeading(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Semantics(
      header: true,
      child: Text(text, style: const TextStyle(fontWeight: FontWeight.w600)),
    ),
  );
}

/// Something said in small, soft letters at the side, or what's wrong.
class ToolNote extends StatelessWidget {
  const ToolNote(this.text, {super.key, this.isError = false});

  final String text;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Semantics(
      liveRegion: isError,
      child: Text(
        text,
        style: theme.textTheme.bodySmall?.copyWith(
          color: isError ? scheme.error : scheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

/// Takes the main button's place while something is saved. [value] is how
/// much is done, 0-1; null when that isn't known.
class ToolProgress extends StatelessWidget {
  const ToolProgress(this.label, {super.key, this.value, this.onCancel});

  final String label;
  final double? value;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 12,
    children: [
      Semantics(liveRegion: true, child: Text(label)),
      ExcludeSemantics(
        child: LinearProgressIndicator(
          value: value,
          minHeight: 3,
          borderRadius: BorderRadius.circular(2),
        ),
      ),
      if (onCancel case final onCancel?)
        OutlinedButton(
          onPressed: onCancel,
          child: Text(AppLocalizations.of(context).cancel),
        ),
    ],
  );
}

/// A small box for a number, with buttons at its end to make
/// it less or more.
class ToolNumberBox extends StatelessWidget {
  const ToolNumberBox({
    super.key,
    required this.label,
    required this.controller,
    this.autofocus = false,
    this.unit,
    this.onChanged,
    this.onDone,
    this.onLess,
    this.onMore,
  });

  final String label;
  final TextEditingController controller;
  final bool autofocus;

  /// After the number: "%".
  final String? unit;
  final ValueChanged<String>? onChanged;

  /// Enter was pressed.
  final VoidCallback? onDone;
  final VoidCallback? onLess;
  final VoidCallback? onMore;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    Widget step(IconData icon, String tip, VoidCallback? onTap) => IconButton(
      style: const ButtonStyle(
        minimumSize: WidgetStatePropertyAll(Size.square(28)),
        padding: WidgetStatePropertyAll(EdgeInsets.all(6)),
        iconSize: WidgetStatePropertyAll(14),
      ),
      icon: Icon(icon),
      tooltip: tip,
      onPressed: onTap,
    );
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowDown): ?onLess,
        const SingleActivator(LogicalKeyboardKey.arrowUp): ?onMore,
      },
      child: Semantics(
        label: label,
        child: TextField(
          controller: controller,
          autofocus: autofocus,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          style: Theme.of(context).textTheme.bodyMedium,
          decoration: windowsTextBox(
            context,
            suffix: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                step(WindowsIcons.chevronDown, l10n.toolLess(label), onLess),
                step(WindowsIcons.chevronUp, l10n.toolMore(label), onMore),
                const SizedBox(width: 2),
              ],
            ),
          ).copyWith(suffixText: unit),
          onChanged: onChanged,
          onSubmitted: onDone == null ? null : (_) => onDone!(),
        ),
      ),
    );
  }
}
