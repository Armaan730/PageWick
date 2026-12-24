import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// The shapes behind icons. Shape and colour go together, so things of one
/// kind can be told apart without seeing the colour.
enum BadgeShape {
  /// Lilac.
  cookie,

  /// Green.
  clover,

  /// Pale honey.
  circle,

  /// A cookie in full honey: a star, a tick, the way onward.
  bright,
}

/// The nine-sided cookie, for what's chosen or marked.
ShapeBorder cookieShape({BorderSide side = BorderSide.none}) =>
    MaterialShapeBorder(shape: MaterialShapes.cookie9Sided, side: side);

/// An icon on a shape. Decoration: TalkBack reads the words beside it.
class ShapeBadge extends StatelessWidget {
  const ShapeBadge({
    super.key,
    required this.icon,
    required this.shape,
    this.size = 44,
  });

  final IconData icon;
  final BadgeShape shape;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final decor = PageWickDecor.of(context);
    final (polygon, colour, onColour) = switch (shape) {
      BadgeShape.cookie => (
        MaterialShapes.cookie9Sided,
        scheme.tertiaryContainer,
        scheme.onTertiaryContainer,
      ),
      BadgeShape.clover => (
        MaterialShapes.clover4Leaf,
        scheme.primaryContainer,
        scheme.onPrimaryContainer,
      ),
      BadgeShape.circle => (MaterialShapes.circle, decor.badge, decor.onBadge),
      BadgeShape.bright => (
        MaterialShapes.cookie9Sided,
        decor.barMark,
        decor.onBarMark,
      ),
    };
    return SizedBox.square(
      dimension: size,
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: colour,
          shape: MaterialShapeBorder(shape: polygon),
        ),
        child: Icon(icon, size: size / 2, color: onColour),
      ),
    );
  }
}
