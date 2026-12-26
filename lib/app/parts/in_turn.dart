import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';

/// Changes from one [child] to the next: the old one fades out as the new
/// one comes in. A new [child] needs a key of its own. The room it takes is
/// the new one's at once, and the old one can't be tapped or read out.
class InTurn extends StatelessWidget {
  const InTurn({
    super.key,
    required this.duration,
    this.from = Offset.zero,
    this.alignment = Alignment.center,
    required this.child,
  });

  final Duration duration;

  /// Where the new one comes from, in parts of its size. The old one leaves
  /// on the other side.
  final Offset from;
  final AlignmentGeometry alignment;
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      LayoutBuilder(builder: (context, room) => _build(context, room.maxWidth));

  Widget _build(BuildContext context, double width) {
    // The same widgets round both, so one that leaves keeps its state.
    Widget place(Widget child, {required bool leaving}) => Positioned(
      key: child.key,
      top: leaving ? 0 : null,
      child: ConstrainedBox(
        // Without it, one that leaves would be as wide as it likes.
        constraints: BoxConstraints(maxWidth: width),
        child: ExcludeSemantics(
          excluding: leaving,
          child: IgnorePointer(ignoring: leaving, child: child),
        ),
      ),
    );
    return AnimatedSwitcher(
      duration: duration,
      switchInCurve: Tokens.enterCurve,
      // Gone half way, so the two are hardly seen through each other.
      switchOutCurve: const Interval(0.5, 1),
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: SlideTransition(
          position: animation.drive(
            Tween(
              begin: child.key == this.child.key ? from : -from,
              end: Offset.zero,
            ),
          ),
          textDirection: Directionality.of(context),
          child: RepaintBoundary(child: child),
        ),
      ),
      layoutBuilder: (current, leaving) => Stack(
        alignment: alignment,
        clipBehavior: Clip.none,
        children: [
          for (final child in leaving) place(child, leaving: true),
          if (current != null) place(current, leaving: false),
        ],
      ),
      child: child,
    );
  }
}
