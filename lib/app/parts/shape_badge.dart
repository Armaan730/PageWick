import 'dart:math' as math;

import 'package:flutter/foundation.dart';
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
    this.turn,
  });

  final IconData icon;
  final BadgeShape shape;
  final double size;

  /// Turns the shape, but not the icon: 1 is once round, clockwise.
  final ValueListenable<double>? turn;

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
    final behind = DecoratedBox(
      decoration: ShapeDecoration(
        color: colour,
        shape: MaterialShapeBorder(shape: polygon),
      ),
    );
    return SizedBox.square(
      dimension: size,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (turn case final turn?)
            ValueListenableBuilder(
              valueListenable: turn,
              builder: (context, turn, child) =>
                  Transform.rotate(angle: turn * 2 * math.pi, child: child),
              child: behind,
            )
          else
            behind,
          Icon(icon, size: size / 2, color: onColour),
        ],
      ),
    );
  }
}
