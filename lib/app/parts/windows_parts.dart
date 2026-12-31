import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../windows_icons.dart';

/// The controls of Windows 11's own apps that Material has no match for.
/// Their colours come from `buildWindowsTheme`.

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
  const MenuChoice(this.icon, this.name, this.onTap, {this.keys});

  final IconData icon;
  final String name;
  final VoidCallback onTap;

  /// The keys that do it too. Said beside it, not taken.
  final MenuSerializableShortcut? keys;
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
  chosen?.onTap();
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
    onPressed: () => Navigator.of(context).pop(widget.choice),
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
