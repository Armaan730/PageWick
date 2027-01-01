import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../windows_icons.dart';

/// The controls of Windows 11's own apps that Material has no match for.
/// Their colours come from `buildWindowsTheme`.

/// The lighter panel on the window, with what it's showing.
class WindowsPanel extends StatelessWidget {
  const WindowsPanel({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerLow,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: scheme.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: child,
    );
  }
}

/// The name of what a [WindowsPanel] shows.
TextStyle windowsTitleStyle(BuildContext context) =>
    Theme.of(context).textTheme.headlineMedium!
        .copyWith(fontSize: 28, height: 36 / 28);

/// The thin accent-coloured bar at the start of a chosen row.
class ChosenMark extends StatelessWidget {
  const ChosenMark({super.key, required this.chosen, required this.child});

  final bool chosen;
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      child,
      if (chosen)
        PositionedDirectional(
          start: 0,
          top: 0,
          bottom: 0,
          child: Center(
            child: Container(
              width: 3,
              height: 16,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primary,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
        ),
    ],
  );
}

/// Something to do, in a menu or a list of them.
class MenuChoice {
  const MenuChoice(
    this.icon,
    this.name,
    this.onTap, {
    this.keys,
    this.offReason,
    this.bare = false,
  });

  final IconData icon;
  final String name;

  /// Null when it can't be done now.
  final VoidCallback? onTap;

  /// The keys that do it too. A menu only says them; a page tool's commands
  /// are done by them.
  final MenuSerializableShortcut? keys;

  /// Why it can't be done.
  final String? offReason;

  /// Whether a page tool shows its icon alone.
  final bool bare;
}

/// A menu of [choices] with its corner [at] a point of the window, as the
/// right mouse button opens it. Null is a line between two. [byKey] for one
/// opened from the keyboard, which starts on the first choice.
Future<void> showMenuAt(
  BuildContext context,
  Offset at,
  List<MenuChoice?> choices, {
  bool byKey = false,
}) async {
  if (choices.isEmpty) return;
  // Over the whole window, tabs and all.
  final overlay =
      Navigator.of(
            context,
            rootNavigator: true,
          ).overlay!.context.findRenderObject()!
          as RenderBox;
  final chosen = await showMenu<MenuChoice>(
    context: context,
    useRootNavigator: true,
    menuPadding: const EdgeInsets.all(4),
    // Wide enough for large text; a folder's name can still be longer.
    constraints: const BoxConstraints(minWidth: 112, maxWidth: 480),
    popUpAnimationStyle: AnimationStyle.noAnimation,
    position: RelativeRect.fromSize(
      overlay.globalToLocal(at) & Size.zero,
      overlay.size,
    ),
    items: [
      for (final choice in choices)
        if (choice == null)
          const PopupMenuDivider(height: 9)
        else
          _MenuRow(choice, autofocus: byKey && choice == choices.first),
    ],
  );
  chosen?.onTap?.call();
}

/// A choice as `MenuAnchor`'s menus show it.
class _MenuRow extends PopupMenuEntry<MenuChoice> {
  const _MenuRow(this.choice, {required this.autofocus});

  final MenuChoice choice;
  final bool autofocus;

  @override
  double get height => 34;

  @override
  bool represents(MenuChoice? value) => false;

  @override
  State<_MenuRow> createState() => _MenuRowState();
}

class _MenuRowState extends State<_MenuRow> {
  @override
  Widget build(BuildContext context) => MenuItemButton(
    autofocus: widget.autofocus,
    leadingIcon: Icon(widget.choice.icon),
    shortcut: widget.choice.keys,
    onPressed: widget.choice.onTap == null
        ? null
        : () => Navigator.of(context).pop(widget.choice),
    // The name gives way, not what's beside it.
    overflowAxis: Axis.vertical,
    child: Text(
      widget.choice.name,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    ),
  );
}

/// [child] with a menu of [choices] at the right mouse button, or at the
/// keyboard's Menu key while the focus is in it.
class RightClickMenu extends StatelessWidget {
  const RightClickMenu({super.key, required this.choices, required this.child});

  final ValueGetter<List<MenuChoice?>> choices;
  final Widget child;

  void _byKey(BuildContext context) {
    final box = context.findRenderObject()! as RenderBox;
    unawaited(
      showMenuAt(
        context,
        box.localToGlobal(Offset(24, box.size.height / 2)),
        choices(),
        byKey: true,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
    bindings: {for (final key in menuKeys) key: () => _byKey(context)},
    child: GestureDetector(
      excludeFromSemantics: true,
      onSecondaryTapUp: (details) =>
          showMenuAt(context, details.globalPosition, choices()),
      child: child,
    ),
  );
}

/// What opens the menu of what has the focus.
const menuKeys = [
  SingleActivator(LogicalKeyboardKey.contextMenu, includeRepeats: false),
  SingleActivator(LogicalKeyboardKey.f10, shift: true, includeRepeats: false),
];

/// A card with a thin line round it, that can be clicked with [onTap].
class WindowsCard extends StatelessWidget {
  const WindowsCard({
    super.key,
    this.onTap,
    this.padding = EdgeInsets.zero,
    required this.child,
  });

  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final inside = Padding(padding: padding, child: child);
    return Material(
      color: scheme.surfaceContainerLowest,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: scheme.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: onTap == null ? inside : InkWell(onTap: onTap, child: inside),
    );
  }
}

/// A button with the choice made on it, that opens a list of [choices]
/// under it.
class WindowsChoice<T> extends StatelessWidget {
  const WindowsChoice({
    super.key,
    required this.label,
    required this.choices,
    required this.chosen,
    required this.onChosen,
  });

  /// What's being chosen, for a screen reader.
  final String label;
  final List<(T, String)> choices;
  final T chosen;
  final ValueChanged<T> onChosen;

  @override
  Widget build(BuildContext context) {
    final name = choices.firstWhere((choice) => choice.$1 == chosen).$2;
    return MenuAnchor(
      menuChildren: [
        for (final (value, name) in choices)
          MenuItemButton(
            leadingIcon: SizedBox(
              width: 20,
              child: value == chosen
                  ? const Icon(WindowsIcons.check, size: 16)
                  : null,
            ),
            onPressed: () => onChosen(value),
            child: Semantics(selected: value == chosen, child: Text(name)),
          ),
      ],
      builder: (context, menu, _) => Semantics(
        button: true,
        label: label,
        value: name,
        excludeSemantics: true,
        onTap: menu.open,
        child: OutlinedButton(
          onPressed: () => menu.isOpen ? menu.close() : menu.open(),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 12,
            children: [
              Flexible(
                child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
              const Icon(WindowsIcons.chevronDown, size: 12),
            ],
          ),
        ),
      ),
    );
  }
}

/// Windows' own kind of switch. Only its picture: what it's on is clicked.
class WindowsSwitch extends StatelessWidget {
  const WindowsSwitch({super.key, required this.on});

  final bool on;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 120);
    return AnimatedContainer(
      duration: duration,
      width: 40,
      height: 20,
      padding: const EdgeInsets.all(3),
      alignment: on
          ? AlignmentDirectional.centerEnd
          : AlignmentDirectional.centerStart,
      decoration: BoxDecoration(
        color: on ? scheme.primary : null,
        border: Border.all(
          color: on ? scheme.primary : scheme.onSurfaceVariant,
        ),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Container(
        width: 12,
        height: 12,
        decoration: BoxDecoration(
          color: on ? scheme.onPrimary : scheme.onSurfaceVariant,
          shape: BoxShape.circle,
        ),
      ),
    );
  }
}

/// Windows' own tick box. Only its picture: what it's on is clicked.
class WindowsTick extends StatelessWidget {
  const WindowsTick({super.key, required this.on});

  final bool on;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: 20,
      height: 20,
      decoration: BoxDecoration(
        color: on ? scheme.primary : scheme.surfaceContainerLowest,
        border: Border.all(color: on ? scheme.primary : scheme.outline),
        borderRadius: BorderRadius.circular(4),
      ),
      child: on
          ? Icon(WindowsIcons.check, size: 14, color: scheme.onPrimary)
          : null,
    );
  }
}

/// One of several choices, of which one can be made.
class WindowsRadio<T> {
  const WindowsRadio(
    this.value,
    this.name, {
    this.note,
    this.end,
    this.enabled = true,
  });

  final T value;
  final String name;

  /// Under the name.
  final String? note;

  /// Across from it.
  final String? end;
  final bool enabled;
}

/// A card with [choices] under each other, and which one is [chosen].
class WindowsRadios<T> extends StatelessWidget {
  const WindowsRadios({
    super.key,
    required this.choices,
    required this.chosen,
    required this.onChosen,
  });

  final List<WindowsRadio<T>> choices;
  final T chosen;

  /// Null while nothing can be chosen.
  final ValueChanged<T>? onChosen;

  @override
  Widget build(BuildContext context) => WindowsCard(
    padding: const EdgeInsets.all(4),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 2,
      children: [for (final choice in choices) _row(context, choice)],
    ),
  );

  Widget _row(BuildContext context, WindowsRadio<T> choice) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final on = choice.value == chosen;
    final onChosen = choice.enabled ? this.onChosen : null;
    final corners = BorderRadius.circular(4);
    final ink = choice.enabled ? scheme.onSurface : scheme.outline;
    final soft = theme.textTheme.bodySmall!.copyWith(
      color: choice.enabled ? scheme.onSurfaceVariant : scheme.outline,
    );
    return MergeSemantics(
      child: Semantics(
        inMutuallyExclusiveGroup: true,
        checked: on,
        enabled: onChosen != null,
        child: Material(
          color: on ? scheme.primaryContainer : Colors.transparent,
          borderRadius: corners,
          child: InkWell(
            borderRadius: corners,
            onTap: onChosen == null ? null : () => onChosen(choice.value),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Row(
                spacing: 12,
                children: [
                  Container(
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: on ? scheme.primary : scheme.outline,
                        width: on ? 5 : 1,
                      ),
                    ),
                  ),
                  Expanded(
                    // The end goes under the name when there's no room.
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 12,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(choice.name, style: TextStyle(color: ink)),
                            if (choice.note case final note?)
                              Text(note, style: soft),
                          ],
                        ),
                        if (choice.end case final end?)
                          Text(end, style: TextStyle(color: ink)),
                      ],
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

/// A dialog with its buttons on a strip along the bottom. [child] scrolls
/// itself where it's too high for the window.
class WindowsDialog extends StatelessWidget {
  const WindowsDialog({
    super.key,
    required this.title,
    required this.width,
    this.start,
    required this.actions,
    required this.child,
  });

  final String title;
  final double width;

  /// Across from the [actions].
  final Widget? start;
  final List<Widget> actions;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      clipBehavior: Clip.antiAlias,
      backgroundColor: scheme.surfaceContainerLow,
      constraints: BoxConstraints(maxWidth: width),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 12),
            child: Semantics(
              header: true,
              namesRoute: true,
              child: Text(title, style: theme.dialogTheme.titleTextStyle),
            ),
          ),
          Flexible(child: child),
          DecoratedBox(
            decoration: BoxDecoration(
              color: scheme.surface,
              border: Border(top: BorderSide(color: scheme.outlineVariant)),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              child: Wrap(
                alignment: start == null
                    ? WrapAlignment.end
                    : WrapAlignment.spaceBetween,
                spacing: 8,
                runSpacing: 8,
                children: [
                  ?start,
                  Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final action in actions)
                        ConstrainedBox(
                          constraints: const BoxConstraints(minWidth: 96),
                          child: action,
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The look of a one-line text box: a thin box with a stronger line under
/// it, in the accent colour with the focus.
InputDecoration windowsTextBox(
  BuildContext context, {
  String? hint,
  Widget? suffix,
}) {
  final scheme = Theme.of(context).colorScheme;
  InputBorder edge(Color under, double width) =>
      _TextBoxEdge(line: scheme.outlineVariant, under: under, width: width);
  return InputDecoration(
    hintText: hint,
    hintStyle: TextStyle(color: scheme.onSurfaceVariant),
    suffixIconConstraints: const BoxConstraints(minWidth: 32),
    suffixIcon: suffix,
    filled: true,
    fillColor: scheme.surfaceContainerLowest,
    hoverColor: Colors.transparent,
    isDense: true,
    contentPadding: EdgeInsets.fromLTRB(10, 7, suffix == null ? 10 : 0, 7),
    enabledBorder: edge(scheme.outline, 1),
    disabledBorder: edge(scheme.outlineVariant, 1),
    focusedBorder: edge(scheme.primary, 2),
  );
}

/// The edge of Windows 11's text boxes.
class _TextBoxEdge extends OutlineInputBorder {
  _TextBoxEdge({required this.line, required this.under, required this.width})
    : super(
        borderRadius: BorderRadius.circular(4),
        borderSide: BorderSide(color: line),
      );

  final Color line;
  final Color under;
  final double width;

  // Without these, the edge with the focus is equal to the one without, and
  // Flutter doesn't draw it.
  @override
  bool operator ==(Object other) =>
      other is _TextBoxEdge &&
      other.line == line &&
      other.under == under &&
      other.width == width;

  @override
  int get hashCode => Object.hash(line, under, width);

  /// Changes at once: halfway it would be an edge without the line.
  @override
  ShapeBorder? lerpFrom(ShapeBorder? a, double t) => this;

  @override
  void paint(
    Canvas canvas,
    Rect rect, {
    double? gapStart,
    double gapExtent = 0,
    double gapPercentage = 0,
    TextDirection? textDirection,
  }) {
    super.paint(canvas, rect, textDirection: textDirection);
    canvas
      ..save()
      ..clipRRect(borderRadius.toRRect(rect))
      ..drawRect(
        Rect.fromLTRB(rect.left, rect.bottom - width, rect.right, rect.bottom),
        Paint()..color = under,
      )
      ..restore();
  }
}
