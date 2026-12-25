import 'package:material_ui/material_ui.dart';

import '../readable_width.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import 'floating_panel.dart';

/// Too little height for large titles: a phone on its side.
bool isShortScreen(BuildContext context) =>
    MediaQuery.sizeOf(context).height < 480;

/// Room to leave under a list for the dock floating over its end; none when
/// the bars don't float. The screen's [Scaffold] needs `extendBody`.
double dockInset(BuildContext context) => PageWickDecor.of(context).floatingBars
    ? MediaQuery.paddingOf(context).bottom
    : 0;

/// The top of a screen where bars float: a large title, and round buttons
/// at the end.
AppBar largeAppBar(
  BuildContext context, {
  Widget? title,
  Widget? leading,
  required List<Widget> actions,
  PreferredSizeWidget? bottom,
}) {
  final short = isShortScreen(context);
  // In line with the lists under it, on tablets and in landscape too.
  final edge = Tokens.space4 + readableInsets(context).left;
  final round = roundButtons(context);
  return AppBar(
    toolbarHeight: short ? 56 : 72,
    automaticallyImplyLeading: false,
    leadingWidth: leading == null ? null : 48 + edge,
    leading: leading == null
        ? null
        : IconButtonTheme(
            data: round,
            child: Padding(
              padding: EdgeInsetsDirectional.only(start: edge),
              child: Center(child: leading),
            ),
          ),
    titleSpacing: leading == null ? edge : Tokens.space3,
    titleTextStyle: largeTitleStyle(context, small: short),
    title: title,
    bottom: bottom,
    actions: [
      IconButtonTheme(
        data: round,
        child: Padding(
          padding: EdgeInsetsDirectional.only(end: edge),
          child: Row(spacing: Tokens.space2, children: actions),
        ),
      ),
    ],
  );
}

/// The top of an ordinary screen: Back, [title] and [actions], large where
/// bars float.
AppBar titleAppBar(
  BuildContext context,
  String title, {
  List<Widget> actions = const [],
  PreferredSizeWidget? bottom,
}) => PageWickDecor.of(context).floatingBars
    ? largeAppBar(
        context,
        leading: const BackButton(),
        title: FittedBox(fit: BoxFit.scaleDown, child: Text(title)),
        actions: actions,
        bottom: bottom,
      )
    : AppBar(title: Text(title), actions: actions, bottom: bottom);

TextStyle largeTitleStyle(BuildContext context, {bool small = false}) {
  final theme = Theme.of(context);
  final size = small ? 24.0 : 34.0;
  return theme.textTheme.headlineLarge!.copyWith(
    fontSize: size,
    height: 1.1,
    letterSpacing: -0.025 * size,
    color: theme.colorScheme.onSurface,
  );
}
