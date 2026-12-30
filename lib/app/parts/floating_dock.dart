import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:material_ui/material_ui.dart';

import '../../core/platform/on_windows.dart';
import '../../l10n/app_localizations.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import '../windows_icons.dart';
import 'in_turn.dart';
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
    this.fillsWidth = true,
  });

  /// What TalkBack calls the group: "Reading", "Drawing tools".
  final String label;

  /// Mostly [DockTool]s.
  final List<Widget> tools;
  final MainButton? button;

  /// Takes the whole width, with the dock in the middle of it. False for a
  /// dock that goes beside something.
  final bool fillsWidth;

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
          mainAxisSize: fillsWidth ? MainAxisSize.max : MainAxisSize.min,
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
    this.roomy = false,
    this.offReason,
    required this.onPressed,
  });

  /// An [Icon], or a picture that takes its colour from the [IconTheme].
  final Widget icon;
  final String label;
  final bool chosen;

  /// Stands out like a chosen one, without being on.
  final bool first;

  /// More room beside the name, on a dock with only a few tools.
  final bool roomy;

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
                horizontal: roomy
                    ? Tokens.space3
                    : first
                    ? Tokens.space2
                    : Tokens.space1,
              ),
              backgroundColor: pill ? decor.barChosen : null,
              foregroundColor: pill ? decor.onBarChosen : decor.onBar,
              disabledForegroundColor: pill
                  ? decor.onBarChosen.withValues(alpha: 0.6)
                  : decor.onBar.withValues(alpha: 0.5),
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
    this.turned = 0,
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

  /// How far a + has turned into the ✕ that closes what it opened, 0 to 1:
  /// the icon turns, and the button becomes [round] and [quiet] with it.
  final double turned;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final decor = PageWickDecor.of(context);
    final scheme = Theme.of(context).colorScheme;
    final colour = quiet
        ? scheme.primary
        : Color.lerp(decor.barMark, scheme.primary, turned)!;
    final onColour = quiet
        ? scheme.onPrimary
        : Color.lerp(decor.onBarMark, scheme.onPrimary, turned)!;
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
            // Solid, as it can lie on any page.
            disabledBackgroundColor: scheme.surfaceContainerHighest,
            disabledForegroundColor: scheme.onSurfaceVariant,
            animationDuration: pressDuration(context),
          ).copyWith(
            elevation: const WidgetStatePropertyAll(6),
            shape: pressedShape(
              BorderRadius.circular(
                round
                    ? dockHeight / 2
                    : lerpDouble(22, dockHeight / 2, turned)!,
              ),
            ),
          ),
      onPressed: onPressed,
      child: switch (name) {
        // Turned, a + is a smaller ✕ than the usual one.
        MainButtonName.hidden => Transform.rotate(
          angle: turned * math.pi / 4,
          child: Icon(icon, size: 28 + 7 * turned),
        ),
        // Another name comes in as the button takes its new shape.
        MainButtonName.under => InTurn(
          duration: pressDuration(context),
          child: _IconOverName(
            key: ValueKey(label),
            icon: Icon(icon),
            label: label,
            bold: true,
          ),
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
    super.key,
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

/// What to do next, in a few words above a dock: "Tap where it goes". On
/// Windows it's by itself at the bottom of the pages.
class DockHint extends StatelessWidget {
  const DockHint(this.text, {super.key, this.picture, this.onCancel});

  final String text;

  /// A small picture before the words.
  final Widget? picture;

  /// Adds a ✕.
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ink = onWindows ? scheme.onSurface : scheme.onInverseSurface;
    return Center(
      heightFactor: 1,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Tokens.space4),
        child: Material(
          color: onWindows
              ? scheme.surfaceContainerLowest
              : scheme.inverseSurface,
          shape: onWindows
              ? RoundedRectangleBorder(
                  side: BorderSide(color: scheme.outlineVariant),
                  borderRadius: BorderRadius.circular(8),
                )
              : const StadiumBorder(),
          elevation: 3,
          child: Padding(
            padding: EdgeInsetsDirectional.only(
              start: Tokens.space4,
              end: onCancel == null ? Tokens.space4 : 0,
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: onWindows ? 40 : 48),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (picture case final picture?) ...[
                    picture,
                    const SizedBox(width: Tokens.space3),
                  ],
                  Flexible(
                    child: Semantics(
                      liveRegion: true,
                      child: Text(text, style: TextStyle(color: ink)),
                    ),
                  ),
                  if (onCancel case final onCancel?)
                    IconButton(
                      icon: Icon(onWindows ? WindowsIcons.clear : Icons.close),
                      color: ink,
                      tooltip: MaterialLocalizations.of(context)
                          .cancelButtonLabel,
                      onPressed: onCancel,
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

/// Takes a dock's place while something is being saved. [value] is how much
/// is done, 0-1; null when that isn't known.
class DockProgress extends StatelessWidget {
  const DockProgress(
    this.label, {
    super.key,
    this.value,
    this.canCancel = false,
    this.onCancel,
  });

  final String label;
  final double? value;

  /// Shows Cancel; null [onCancel] then means it was tapped already.
  final bool canCancel;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    final decor = PageWickDecor.of(context);
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.all(Tokens.space3),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: dockHeight,
            maxWidth: 480,
          ),
          child: Material(
            color: decor.barBackground,
            elevation: 6,
            shape: RoundedRectangleBorder(
              side: decor.barEdge,
              borderRadius: BorderRadius.circular(dockHeight / 2),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: Tokens.space6,
                vertical: Tokens.space3,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: Tokens.space2,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          label,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: decor.onBar,
                          ),
                        ),
                      ),
                      if (canCancel)
                        OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(64, 48),
                            foregroundColor: decor.onBar,
                            disabledForegroundColor: decor.onBar.withValues(
                              alpha: 0.5,
                            ),
                            side: BorderSide(
                              color: decor.onBar.withValues(
                                alpha: onCancel == null ? 0.4 : 1,
                              ),
                            ),
                          ),
                          onPressed: onCancel,
                          child: Text(AppLocalizations.of(context).cancel),
                        ),
                    ],
                  ),
                  // The words above say the same, and better.
                  ExcludeSemantics(
                    child: LinearProgressIndicator(
                      value: value,
                      color: decor.barMark,
                      backgroundColor: decor.onBar.withValues(alpha: 0.25),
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
