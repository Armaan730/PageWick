import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';
import 'pressed_shape.dart';

/// Grows [child] into place when [on] turns on: a star, a bookmark, a tick.
/// Not when it's on from the start, so nothing pops as a list scrolls. Where
/// one place can come to show another thing, a key says which it is.
class Pop extends StatefulWidget {
  const Pop({super.key, required this.on, required this.child});

  final bool on;
  final Widget child;

  @override
  State<Pop> createState() => _PopState();
}

class _PopState extends State<Pop> {
  bool _changed = false;

  @override
  void didUpdateWidget(Pop old) {
    super.didUpdateWidget(old);
    if (widget.on != old.on) _changed = true;
  }

  @override
  Widget build(BuildContext context) => !_changed || !widget.on
      ? widget.child
      : TweenAnimationBuilder(
          tween: Tween(begin: 0.4, end: 1.0),
          duration: pressDuration(context),
          curve: Tokens.enterCurve,
          builder: (context, scale, child) =>
              Transform.scale(scale: scale, child: child),
          child: widget.child,
        );
}
