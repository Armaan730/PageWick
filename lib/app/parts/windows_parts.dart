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

/// A card with a thin line round it, that can be clicked with [onTap].
class WindowsCard extends StatelessWidget {
  const WindowsCard({
    super.key,
    this.onTap,
    this.onSecondaryTap,
    this.padding = EdgeInsets.zero,
    required this.child,
  });

  final VoidCallback? onTap;

  /// The right mouse button.
  final VoidCallback? onSecondaryTap;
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
      child: onTap == null
          ? inside
          : InkWell(
              onTap: onTap,
              onSecondaryTap: onSecondaryTap,
              child: inside,
            ),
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
