import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import 'pressed_shape.dart';

/// Names on a dock grow with the phone's text size, but only this far, so
/// that all of them fit. Holding a tool shows its name at full size.
const maxDockNameScale = 1.3;

/// How tall a dock and the button beside it are.
const dockHeight = 64.0;

/// A bar that floats over the bottom of the screen, with the main [button]
/// beside it. It's as wide as its [tools]; on a narrow screen they share the
/// room there is.
class FloatingDock extends StatelessWidget {
  const FloatingDock({
    super.key,
    required this.label,
    required this.tools,
    this.button,
  });

  /// What TalkBack calls the group: "Reading", "Drawing tools".
  final String label;

  /// Mostly [DockTool]s.
  final List<Widget> tools;
  final MainButton? button;

  @override
  Widget build(BuildContext context) {
    final decor = PageWickDecor.of(context);
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.all(Tokens.space3),
      child: Semantics(
        container: true,
        explicitChildNodes: true,
        label: label,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(
              child: Material(
                color: decor.barBackground,
                elevation: 6,
                shape: StadiumBorder(side: decor.barEdge),
                child: SizedBox(
                  height: dockHeight,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final tool in tools) Flexible(child: tool),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (button case final button?) ...[
              const SizedBox(width: Tokens.space2),
              button,
            ],
          ],
        ),
      ),
    );
  }
}

/// A tool on a [FloatingDock]: an icon over its name, on a pill when it's
/// [chosen], or when it's the one most wanted ([first]). Off when
/// [onPressed] is null.
class DockTool extends StatelessWidget {
  const DockTool({
    super.key,
    required this.icon,
    required this.label,
    this.chosen = false,
    this.first = false,
    this.offReason,
    required this.onPressed,
  });

  /// An [Icon], or a picture that takes its colour from the [IconTheme].
  final Widget icon;
  final String label;
  final bool chosen;

  /// Stands out like a chosen one, without being on.
  final bool first;

  /// Why it's off for now, which a tap then says; null when it's on.
  final String? offReason;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final decor = PageWickDecor.of(context);
    final offReason = this.offReason;
    final onPressed = offReason == null ? this.onPressed : null;
    final pill = chosen || first;
    return MergeSemantics(
      child: Semantics(
        selected: chosen,
        enabled: onPressed != null,
        hint: offReason,
        child: Tooltip(
          message: offReason ?? label,
          triggerMode: offReason == null ? null : TooltipTriggerMode.tap,
          excludeFromSemantics: true,
          child: TextButton(
            style: TextButton.styleFrom(
              minimumSize: const Size(48, 52),
              padding: EdgeInsets.symmetric(
                horizontal: first ? Tokens.space2 : Tokens.space1,
              ),
              backgroundColor: pill ? decor.barChosen : null,
              foregroundColor: pill ? decor.onBarChosen : decor.onBar,
              disabledForegroundColor: decor.onBar.withValues(alpha: 0.5),
              animationDuration: pressDuration(context),
            ).copyWith(shape: pressedShape(BorderRadius.circular(26))),
            onPressed: onPressed,
            child: _IconOverName(icon: icon, label: label),
          ),
        ),
      ),
    );
  }
}

/// Where a [MainButton]'s name goes. [hidden] leaves it to TalkBack and to
/// holding the button.
enum MainButtonName { hidden, under, beside }

/// The one thing a screen is for (New PDF, Draw, Save), in the style's
/// brightest colour. Floating, beside a [FloatingDock] or by itself.
class MainButton extends StatelessWidget {
  const MainButton({
    super.key,
    required this.icon,
    required this.label,
    this.name = MainButtonName.hidden,
    this.round = false,
    this.quiet = false,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final MainButtonName name;

  /// A circle: for Done and Close, which end what a square one began.
  final bool round;

  /// In the style's own colour rather than its brightest: Close, which
  /// makes nothing.
  final bool quiet;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final decor = PageWickDecor.of(context);
    final scheme = Theme.of(context).colorScheme;
    final colour = quiet ? scheme.primary : decor.barMark;
    final onColour = quiet ? scheme.onPrimary : decor.onBarMark;
    final beside = name == MainButtonName.beside;
    final button = FilledButton(
      style:
          FilledButton.styleFrom(
            minimumSize: const Size.square(dockHeight),
            maximumSize: beside ? null : const Size.square(dockHeight),
            padding: beside
                ? const EdgeInsetsDirectional.only(start: 18, end: 22)
                : const EdgeInsets.all(Tokens.space1),
            backgroundColor: colour,
            foregroundColor: onColour,
            disabledBackgroundColor: colour.withValues(alpha: 0.45),
            disabledForegroundColor: onColour.withValues(alpha: 0.6),
            animationDuration: pressDuration(context),
          ).copyWith(
            // See-through when it's off, so a shadow would show inside it.
            elevation: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.disabled) ? 0 : 6,
            ),
            shape: pressedShape(
              BorderRadius.circular(round ? dockHeight / 2 : 22),
            ),
          ),
      onPressed: onPressed,
      child: switch (name) {
        MainButtonName.hidden => Icon(icon, size: 28),
        MainButtonName.under => _IconOverName(
          icon: Icon(icon),
          label: label,
          bold: true,
        ),
        MainButtonName.beside => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 26),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      },
    );
    if (beside) return button;
    // One thing to TalkBack: the button, called by its name.
    return MergeSemantics(
      child: Tooltip(
        message: label,
        excludeFromSemantics: name == MainButtonName.under,
        child: button,
      ),
    );
  }
}

/// A name too wide for its button is drawn smaller, never cut off.
class _IconOverName extends StatelessWidget {
  const _IconOverName({
    required this.icon,
    required this.label,
    this.bold = false,
  });

  final Widget icon;
  final String label;
  final bool bold;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      IconTheme.merge(data: const IconThemeData(size: 24), child: icon),
      const SizedBox(height: 2),
      FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          label,
          maxLines: 1,
          textScaler: MediaQuery.textScalerOf(context)
              .clamp(maxScaleFactor: maxDockNameScale),
          style: TextStyle(
            fontSize: 12,
            height: 14 / 12,
            letterSpacing: 0,
            fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
          ),
        ),
      ),
    ],
  );
}
