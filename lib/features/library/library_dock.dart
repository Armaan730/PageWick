import 'package:material_ui/material_ui.dart';

import '../../app/parts/floating_dock.dart';
import '../../app/parts/pressed_shape.dart';
import '../../app/theme/app_theme.dart';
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
    tools: [
      // One tool to the dock, so the selected tab can be wider than a third.
      Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 4,
        children: [
          for (final (i, tab) in tabs.indexed)
            if (i == selected)
              Flexible(
                child: _DockTab(tab: tab, on: true, onTap: () => onSelected(i)),
              )
            else
              _DockTab(tab: tab, on: false, onTap: () => onSelected(i)),
        ],
      ),
    ],
    button: button,
  );
}

class _DockTab extends StatelessWidget {
  const _DockTab({required this.tab, required this.on, required this.onTap});

  final LibraryTab tab;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final decor = PageWickDecor.of(context);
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
              minimumSize: const Size(52, 48),
              padding: EdgeInsets.symmetric(horizontal: on ? 16 : 0),
              backgroundColor: on ? decor.barChosen : null,
              foregroundColor: on ? decor.onBarChosen : decor.onBar,
              animationDuration: pressDuration(context),
            ).copyWith(shape: pressedShape(BorderRadius.circular(24))),
            onPressed: onTap,
            child: AnimatedSize(
              duration: pressDuration(context),
              curve: Easing.emphasizedDecelerate,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 8,
                children: [
                  Icon(on ? tab.selectedIcon : tab.icon, size: 24),
                  if (on)
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          tab.label,
                          maxLines: 1,
                          textScaler: MediaQuery.textScalerOf(context)
                              .clamp(maxScaleFactor: maxDockNameScale),
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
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
