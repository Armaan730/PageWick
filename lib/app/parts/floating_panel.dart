import 'package:material_ui/material_ui.dart';

import '../../core/platform/on_windows.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import 'floating_dock.dart';
import 'pressed_shape.dart';

/// Something small that floats over the page beside a dock: a title, a few
/// buttons, a row of colours. Pale where the dock is dark, so the two read
/// as different things. On Windows, a flyout like any other there.
class FloatingPanel extends StatelessWidget {
  const FloatingPanel({super.key, this.radius, required this.child});

  /// Its corners; fully round when null.
  final double? radius;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final decor = PageWickDecor.of(context);
    if (onWindows) {
      return Material(
        color: theme.colorScheme.surfaceContainerLowest,
        elevation: 6,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: theme.colorScheme.outlineVariant),
          borderRadius: BorderRadius.circular(8),
        ),
        child: child,
      );
    }
    return Material(
      color: theme.brightness == Brightness.light
          ? theme.colorScheme.surface
          : decor.barBackground,
      elevation: 4,
      // A round one holds only buttons and a line of text, which fit, and is
      // cheaper to draw over a scrolling page without a clip.
      clipBehavior: radius == null ? Clip.none : Clip.antiAlias,
      shape: switch (radius) {
        final radius? => RoundedRectangleBorder(
          side: decor.barEdge,
          borderRadius: BorderRadius.circular(radius),
        ),
        null => StadiumBorder(side: decor.barEdge),
      },
      child: child,
    );
  }
}

/// Shows a [FloatingPanel] just above the dock, which stays in sight, as
/// does the page. A tap beside it, or Back, closes it.
Future<T?> showAboveDock<T>(
  BuildContext context, {
  required WidgetBuilder builder,
}) => showGeneralDialog<T>(
  context: context,
  barrierDismissible: true,
  barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
  barrierColor: Colors.transparent,
  transitionDuration: pressDuration(context),
  pageBuilder: (context, _, _) => SafeArea(
    minimum: const EdgeInsets.all(Tokens.space3),
    child: Padding(
      padding: const EdgeInsets.only(bottom: dockHeight + Tokens.space3),
      child: Align(
        alignment: Alignment.bottomCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: FloatingPanel(
            radius: 32,
            // With large text on a phone on its side it can be too tall.
            child: SingleChildScrollView(child: builder(context)),
          ),
        ),
      ),
    ),
  ),
);

/// A sheet from the bottom that keeps clear of the screen's edges, as tall
/// as what's in it. Without [dim] the screen behind it stays as bright, to
/// see a choice on it. On Windows, a dialog.
Future<T?> showFloatingSheet<T>(
  BuildContext context, {
  bool dim = true,
  required WidgetBuilder builder,
}) {
  if (onWindows) {
    return showDialog<T>(
      context: context,
      barrierColor: dim ? null : Colors.transparent,
      builder: (context) => Dialog(
        insetPadding: const EdgeInsets.all(Tokens.space4),
        clipBehavior: Clip.antiAlias,
        backgroundColor: Theme.of(context).colorScheme.surfaceContainerLow,
        constraints: const BoxConstraints(maxWidth: 480),
        child: builder(context),
      ),
    );
  }
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    barrierColor: dim ? null : Colors.transparent,
    elevation: 0,
    backgroundColor: Colors.transparent,
    // Without the theme's outline, which would go round the margins.
    shape: const RoundedRectangleBorder(),
    builder: (context) {
      final theme = Theme.of(context);
      return Padding(
        // Above the keyboard.
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SafeArea(
          top: false,
          minimum: const EdgeInsets.all(Tokens.space3),
          child: Material(
            color:
                theme.bottomSheetTheme.backgroundColor ??
                theme.colorScheme.surfaceContainerLow,
            clipBehavior: Clip.antiAlias,
            elevation: dim ? 0 : 8,
            shape: RoundedRectangleBorder(
              // In light mode it's the colour of the screen behind it, which
              // isn't dimmed to set it off.
              side: dim
                  ? PageWickDecor.of(context).barEdge
                  : BorderSide(color: theme.colorScheme.outlineVariant),
              borderRadius: BorderRadius.circular(40),
            ),
            child: builder(context),
          ),
        ),
      );
    },
  );
}

/// Round buttons on a card's colour, as at the top of the large screens; on
/// Windows, its own plain ones.
IconButtonThemeData roundButtons(BuildContext context) {
  if (onWindows) return IconButtonTheme.of(context);
  final scheme = Theme.of(context).colorScheme;
  return IconButtonThemeData(
    style: IconButton.styleFrom(
      backgroundColor: scheme.surfaceContainer,
      foregroundColor: scheme.onSurface,
      fixedSize: const Size.square(48),
    ),
  );
}
