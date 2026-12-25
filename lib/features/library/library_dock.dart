import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../app/parts/floating_dock.dart';
import '../../app/parts/pressed_shape.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';
import '../../l10n/app_localizations.dart';

/// One tab of [LibraryDock].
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

/// The library's tabs on a floating dock, with [button] (New PDF, or Close
/// while its menu is open) beside them. The selected tab is a pill with its
/// name; the others are icons.
class LibraryDock extends StatelessWidget {
  const LibraryDock({
    super.key,
    required this.tabs,
    required this.selected,
    required this.onSelected,
    required this.button,
  });

  final List<LibraryTab> tabs;
  final int selected;
  final ValueChanged<int> onSelected;
  final MainButton button;

  @override
  Widget build(BuildContext context) => FloatingDock(
    label: AppLocalizations.of(context).libraryTabsLabel,
    tools: [_DockTabs(tabs: tabs, selected: selected, onSelected: onSelected)],
    button: button,
  );
}

/// The tabs side by side. One animation opens the pill on the tab just chosen
/// while it closes on the last one, so together they never need more room
/// than one open tab, however quickly tabs are changed.
class _DockTabs extends StatefulWidget {
  const _DockTabs({
    required this.tabs,
    required this.selected,
    required this.onSelected,
  });

  final List<LibraryTab> tabs;
  final int selected;
  final ValueChanged<int> onSelected;

  @override
  State<_DockTabs> createState() => _DockTabsState();
}

class _DockTabsState extends State<_DockTabs>
    with SingleTickerProviderStateMixin {
  late final _change = AnimationController(
    vsync: this,
    duration: Tokens.tabEnter,
    value: 1,
  );

  /// How far each tab was open (0 to 1) when the last change began.
  late List<double> _from = _target;

  List<double> get _target => [
    for (var i = 0; i < widget.tabs.length; i++) i == widget.selected ? 1 : 0,
  ];

  /// How far each tab is open now.
  List<double> get _open {
    final t = Tokens.enterCurve.transform(_change.value);
    final target = _target;
    return [
      for (final (i, from) in _from.indexed) from + (target[i] - from) * t,
    ];
  }

  @override
  void didUpdateWidget(_DockTabs old) {
    super.didUpdateWidget(old);
    if (old.selected == widget.selected) return;
    final t = Tokens.enterCurve.transform(_change.value);
    _from = [
      for (final (i, from) in _from.indexed)
        from + ((i == old.selected ? 1 : 0) - from) * t,
    ];
    if (MediaQuery.disableAnimationsOf(context)) {
      _change.value = 1;
    } else {
      _change.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _change.dispose();
    super.dispose();
  }

  static const _gap = 4.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final count = widget.tabs.length;
      // What the closed tabs, the gaps and an open one's icon leave.
      final nameWidth = math.max(
        0.0,
        constraints.maxWidth -
            (count - 1) * (_DockTab.closedWidth + _gap) -
            _DockTab.openWidth,
      );
      return AnimatedBuilder(
        animation: _change,
        builder: (context, _) {
          final open = _open;
          return Row(
            mainAxisSize: MainAxisSize.min,
            spacing: _gap,
            children: [
              for (final (i, tab) in widget.tabs.indexed)
                _DockTab(
                  tab: tab,
                  on: i == widget.selected,
                  open: open[i],
                  nameWidth: nameWidth,
                  onTap: () => widget.onSelected(i),
                ),
            ],
          );
        },
      );
    },
  );
}

class _DockTab extends StatelessWidget {
  const _DockTab({
    required this.tab,
    required this.on,
    required this.open,
    required this.nameWidth,
    required this.onTap,
  });

  final LibraryTab tab;
  final bool on;

  /// How far the pill is open: 0 is the icon alone, 1 shows the whole name.
  final double open;

  /// The room for the name. A longer one is drawn smaller.
  final double nameWidth;
  final VoidCallback onTap;

  static const _icon = 24.0, _side = 16.0, _space = 8.0;
  static const closedWidth = 52.0;

  /// Without the name.
  static const openWidth = _side + _icon + _space + _side;

  @override
  Widget build(BuildContext context) {
    final decor = PageWickDecor.of(context);
    final colour = Color.lerp(decor.onBar, decor.onBarChosen, open)!;
    return MergeSemantics(
      child: Semantics(
        selected: on,
        inMutuallyExclusiveGroup: true,
        child: Tooltip(
          message: tab.label,
          // Its name, when that isn't shown.
          excludeFromSemantics: on,
          child: TextButton(
            style: TextButton.styleFrom(
              minimumSize: const Size(closedWidth, 48),
              padding: EdgeInsets.symmetric(horizontal: _side * open),
              // Comes and goes with the pill.
              backgroundColor: decor.barChosen.withValues(
                alpha: decor.barChosen.a * open,
              ),
              foregroundColor: on ? decor.onBarChosen : decor.onBar,
              animationDuration: pressDuration(context),
            ).copyWith(shape: pressedShape(BorderRadius.circular(24))),
            onPressed: onTap,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  on ? tab.selectedIcon : tab.icon,
                  size: _icon,
                  color: colour,
                ),
                if (on || open > 0)
                  // A closing tab's name is on its way out: TalkBack has the
                  // tooltip.
                  ExcludeSemantics(
                    excluding: !on,
                    child: ClipRect(
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        widthFactor: open,
                        child: Padding(
                          padding: const EdgeInsetsDirectional.only(
                            start: _space,
                          ),
                          child: ConstrainedBox(
                            constraints: BoxConstraints(maxWidth: nameWidth),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                tab.label,
                                maxLines: 1,
                                softWrap: false,
                                textScaler: MediaQuery.textScalerOf(context)
                                    .clamp(maxScaleFactor: maxDockNameScale),
                                style: TextStyle(
                                  color: colour,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
