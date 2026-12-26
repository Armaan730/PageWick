import 'package:material_ui/material_ui.dart';

/// One row of a group: a card of its own, close to the next. Only the
/// group's outer corners are big, so the rows belong together. One widget a
/// row, so a long list can build its rows as they scroll into view.
class GroupedRow extends StatelessWidget {
  const GroupedRow({
    super.key,
    required this.index,
    required this.count,
    this.colour,
    required this.child,
  });

  /// Which row of the group this is, and how many it has.
  final int index;
  final int count;

  /// For one that stands out; the usual card's when null.
  final Color? colour;
  final Widget child;

  /// Between two rows, above every one but the first.
  static const gap = 3.0;

  @override
  Widget build(BuildContext context) {
    const outer = Radius.circular(28);
    const inner = Radius.circular(8);
    return Padding(
      padding: EdgeInsets.only(top: index == 0 ? 0 : gap),
      // A Material, so a tapped row's ripple shows on it.
      child: Material(
        color: colour ?? Theme.of(context).colorScheme.surfaceContainer,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: index == 0 ? outer : inner,
            bottom: index == count - 1 ? outer : inner,
          ),
        ),
        child: child,
      ),
    );
  }
}
