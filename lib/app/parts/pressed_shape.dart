import 'package:material_ui/material_ui.dart';

/// Corners that pull in while a button is pressed, as Material Expressive
/// does. The button's own Material animates between the two.
WidgetStateProperty<OutlinedBorder> pressedShape(BorderRadiusGeometry rest) =>
    WidgetStateProperty.resolveWith(
      (states) => RoundedRectangleBorder(
        borderRadius: states.contains(WidgetState.pressed)
            ? BorderRadius.circular(14)
            : rest,
      ),
    );

/// How long that takes; no time when the phone asks for less motion.
Duration pressDuration(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context)
    ? Duration.zero
    : const Duration(milliseconds: 200);
