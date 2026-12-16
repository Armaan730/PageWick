import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_theme.dart';

/// One tab of [LibraryTabBar].
class LibraryTab {
  const LibraryTab({
    required this.icon,
    required this.selectedIcon,
    required this.label,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;
}

/// The library's tabs, in a bar along the bottom of the screen (the frame
/// of the desk blotter). Each tab is an icon over its name; the selected
/// one has a filled icon, a bolder name and a flat pill behind its icon,
/// and the pill glides from tab to tab.
class LibraryTabBar extends StatelessWidget {
  const LibraryTabBar({
    super.key,
    required this.tabs,
    required this.selected,
    required this.onSelected,
  });

  final List<LibraryTab> tabs;
  final int selected;
  final ValueChanged<int> onSelected;

  /// The bar's height at normal text size; it grows with larger text.
  static const height = 52.0;

  static const _pillWidth = 52.0;
  static const _pillHeight = 26.0;
  static const _pillTop = 7.0;
  static const _iconSize = 24.0;

  static const _glide = Duration(milliseconds: 250);
  static const _fade = Duration(milliseconds: 200);

  /// The style of the tabs' names.
  static TextStyle labelStyle(BuildContext context) => Theme.of(context)
      .textTheme
      .labelMedium!
      .copyWith(color: PageWickDecor.of(context).onBar.withValues(alpha: 0.72));

  /// The bar's height: an icon over a name, however large the text. The
  /// selection bar in All PDFs, which takes the tabs' place, matches it.
  static double barHeight(BuildContext context) {
    final style = labelStyle(context);
    final labelHeight = MediaQuery.textScalerOf(context)
        .scale(style.fontSize! * (style.height ?? 1.34));
    return (_pillTop + _pillHeight + labelHeight + 3).clamp(
      height,
      double.infinity,
    );
  }

  @override
  Widget build(BuildContext context) {
    final decor = PageWickDecor.of(context);
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final labelStyle = LibraryTabBar.labelStyle(context);
    final selectedStyle = labelStyle.copyWith(
      color: decor.onBar,
      fontWeight: FontWeight.w600,
    );
    final barHeight = LibraryTabBar.barHeight(context);

    return Material(
      color: decor.barBackground,
      shape: Border(top: decor.barEdge),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: barHeight,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final tabWidth = constraints.maxWidth / tabs.length;
              return Stack(
                children: [
                  AnimatedPositionedDirectional(
                    duration: still ? Duration.zero : _glide,
                    curve: Easing.emphasizedDecelerate,
                    top: _pillTop,
                    start: tabWidth * selected + (tabWidth - _pillWidth) / 2,
                    width: _pillWidth,
                    height: _pillHeight,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: decor.tabPill,
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      for (var i = 0; i < tabs.length; i++)
                        Expanded(
                          child: _TabButton(
                            tab: tabs[i],
                            selected: i == selected,
                            onTap: () => onSelected(i),
                            iconTop: _pillTop + (_pillHeight - _iconSize) / 2,
                            iconColor: i == selected
                                ? decor.onBar
                                : labelStyle.color!,
                            style: i == selected ? selectedStyle : labelStyle,
                            fade: still ? Duration.zero : _fade,
                            overlay: decor.onBar.withValues(alpha: 0.08),
                          ),
                        ),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _TabButton extends StatelessWidget {
  const _TabButton({
    required this.tab,
    required this.selected,
    required this.onTap,
    required this.iconTop,
    required this.iconColor,
    required this.style,
    required this.fade,
    required this.overlay,
  });

  final LibraryTab tab;
  final bool selected;
  final VoidCallback onTap;
  final double iconTop;
  final Color iconColor;
  final TextStyle style;
  final Duration fade;
  final Color overlay;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      excludeSemantics: true,
      label: tab.label,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        overlayColor: WidgetStatePropertyAll(overlay),
        child: Padding(
          padding: EdgeInsets.only(top: iconTop),
          child: Column(
            children: [
              Icon(
                selected ? tab.selectedIcon : tab.icon,
                size: LibraryTabBar._iconSize,
                color: iconColor,
              ),
              const SizedBox(height: 3),
              AnimatedDefaultTextStyle(
                duration: fade,
                style: style,
                child: Text(
                  tab.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
