import 'package:material_ui/material_ui.dart';

import '../../core/platform/on_windows.dart';
import '../readable_width.dart';
import '../theme/tokens.dart';
import 'floating_panel.dart';

/// Too little height for large titles: a phone on its side.
bool isShortScreen(BuildContext context) =>
    MediaQuery.sizeOf(context).height < 480;

/// Room to leave under a list for the dock floating over its end. The screen's [Scaffold] needs `extendBody`.
double dockInset(BuildContext context) => MediaQuery.paddingOf(context).bottom;

/// The top of a screen: a large title, and round buttons at the end.
AppBar largeAppBar(
  BuildContext context, {
  Widget? title,
  Widget? leading,
  required List<Widget> actions,
  PreferredSizeWidget? bottom,
}) {
  final short = isShortScreen(context);
  // In line with the lists under it, on tablets and in landscape too. The
  // AppBar itself keeps clear of the system's own things at the sides.
  final sides =
      readableInsets(context, const EdgeInsets.symmetric(horizontal: 16)) -
      MediaQuery.paddingOf(context);
  final (start, end) = Directionality.of(context) == TextDirection.ltr
      ? (sides.left, sides.right)
      : (sides.right, sides.left);
  final round = roundButtons(context);
  return AppBar(
    toolbarHeight: short ? 56 : 72,
    automaticallyImplyLeading: false,
    leadingWidth: leading == null ? null : 48 + start,
    leading: leading == null
        ? null
        : IconButtonTheme(
            data: round,
            child: Padding(
              padding: EdgeInsetsDirectional.only(start: start),
              child: Center(child: leading),
            ),
          ),
    titleSpacing: leading == null ? start : Tokens.space3,
    titleTextStyle: largeTitleStyle(context, small: short),
    title: title,
    bottom: bottom,
    actions: [
      IconButtonTheme(
        data: round,
        child: Padding(
          padding: EdgeInsetsDirectional.only(end: end),
          child: Row(spacing: Tokens.space2, children: actions),
        ),
      ),
    ],
  );
}

/// The top of an ordinary screen: Back, [title] and [actions].
AppBar titleAppBar(
  BuildContext context,
  String title, {
  List<Widget> actions = const [],
  PreferredSizeWidget? bottom,
}) => largeAppBar(
  context,
  leading: const BackButton(),
  title: FittedBox(fit: BoxFit.scaleDown, child: Text(title)),
  actions: actions,
  bottom: bottom,
);

TextStyle largeTitleStyle(BuildContext context, {bool small = false}) {
  final theme = Theme.of(context);
  final size = switch (small) {
    true => 24.0,
    false when onWindows => 28.0,
    false => 34.0,
  };
  return theme.textTheme.headlineLarge!.copyWith(
    fontSize: size,
    height: 1.1,
    letterSpacing: -0.025 * size,
    color: theme.colorScheme.onSurface,
  );
}
