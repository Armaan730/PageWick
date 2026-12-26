import 'dart:io';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../app/theme/tokens.dart';

/// The page lying on the Continue reading card, which a PDF opens out of and
/// goes back into.
class CardOrigin {
  const CardOrigin({
    required this.page,
    required this.picture,
    required this.tilt,
    required this.radius,
  });

  /// The key of the page on the card.
  final GlobalKey page;

  /// Its picture; a white page without one.
  final String? picture;

  /// How it lies there: turned, in radians, and with round corners.
  final double tilt;
  final double radius;

  /// Its middle and size on the screen; null if it isn't there, as when the
  /// words need the whole card.
  ({Offset middle, Size size})? get place {
    final box = page.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.attached || !box.hasSize) return null;
    return (
      middle: box.localToGlobal(box.size.center(Offset.zero)),
      size: box.size,
    );
  }
}

/// Opens a screen out of the page on the card: the page grows to the size of
/// the screen while its cover swings open, and closing goes back the same way.
///
/// The loading screen and the reader are two such routes. The reader takes
/// over as soon as the PDF is open and carries on at [startAt], where the
/// loading screen had got to, so the two look like one movement and the
/// reader can draw its page meanwhile.
class CardRoute extends PageRoute<void> {
  CardRoute({required this.from, required this.builder, this.startAt = 0});

  final CardOrigin from;
  final WidgetBuilder builder;

  /// 0 to 1.
  final double startAt;

  @override
  Color? get barrierColor => null;

  @override
  String? get barrierLabel => null;

  @override
  bool get maintainState => true;

  @override
  Duration get transitionDuration => Tokens.cardOpen;

  @override
  AnimationController createAnimationController() =>
      super.createAnimationController()..value = startAt;

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) => Semantics(
    scopesRoute: true,
    explicitChildNodes: true,
    child: builder(context),
  );

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => _OpeningPage(from: from, animation: animation, child: child);
}

class _OpeningPage extends StatefulWidget {
  const _OpeningPage({
    required this.from,
    required this.animation,
    required this.child,
  });

  final CardOrigin from;
  final Animation<double> animation;
  final Widget child;

  @override
  State<_OpeningPage> createState() => _OpeningPageState();
}

class _OpeningPageState extends State<_OpeningPage> {
  late final _grown = CurvedAnimation(
    parent: widget.animation,
    curve: Tokens.enterCurve,
    reverseCurve: Tokens.enterCurve.flipped,
  );

  /// The cover: shut at 0, out of sight at 1.
  late final _cover = CurvedAnimation(
    parent: widget.animation,
    curve: const Interval(0.1, 0.7, curve: Curves.easeInOut),
  );

  @override
  void dispose() {
    _grown.dispose();
    _cover.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    return AnimatedBuilder(
      animation: widget.animation,
      child: widget.child,
      builder: (context, child) {
        final open = widget.animation.isCompleted;
        final place = open ? null : widget.from.place;
        if (!open && place == null) {
          return FadeTransition(opacity: widget.animation, child: child);
        }
        final t = place == null ? 1.0 : _grown.value;
        final size = Size.lerp(place?.size, screen, t) ?? screen;
        final middle = Offset.lerp(
          place?.middle,
          screen.center(Offset.zero),
          t,
        )!;
        // The screen keeps its full size and is only drawn smaller, cut off
        // where the page ends.
        final scale = size.width / screen.width;
        final shown = Size(screen.width, size.height / scale);
        final corners = BorderRadius.circular(
          widget.from.radius * (1 - t) / scale,
        );
        final where = Matrix4.identity()
          ..translateByDouble(middle.dx, middle.dy, 0, 1)
          ..rotateZ(widget.from.tilt * (1 - t))
          ..scaleByDouble(scale, scale, 1, 1)
          ..translateByDouble(-shown.width / 2, -shown.height / 2, 0, 1);
        final swing = _cover.value * math.pi / 2;
        return Stack(
          fit: StackFit.expand,
          children: [
            Transform(
              transform: open ? Matrix4.identity() : where,
              child: ClipRRect(
                clipBehavior: open ? Clip.none : Clip.antiAlias,
                clipper: open ? null : _Page(shown, corners),
                child: child,
              ),
            ),
            if (!open && swing < math.pi / 2)
              Transform(
                transform: where.multiplied(
                  Matrix4.identity()
                    ..setEntry(3, 2, 0.0008)
                    ..rotateY(swing),
                ),
                child: IgnorePointer(
                  child: Align(
                    alignment: Alignment.topLeft,
                    child: SizedBox.fromSize(
                      size: shown,
                      child: _Cover(widget.from.picture, corners),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// The part of the screen that's on the page.
class _Page extends CustomClipper<RRect> {
  const _Page(this.size, this.corners);

  final Size size;
  final BorderRadius corners;

  @override
  RRect getClip(Size _) => corners.toRRect(Offset.zero & size);

  @override
  bool shouldReclip(_Page old) => old.size != size || old.corners != corners;
}

class _Cover extends StatelessWidget {
  const _Cover(this.picture, this.corners);

  final String? picture;
  final BorderRadius corners;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: corners,
    child: ColoredBox(
      color: Colors.white,
      child: switch (picture) {
        // As it is on the card; the screen is taller, so white below it.
        final path? => Align(
          alignment: Alignment.topCenter,
          child: AspectRatio(
            aspectRatio: 1 / 1.414,
            child: Image.file(
              File(path),
              fit: BoxFit.cover,
              alignment: Alignment.topCenter,
              excludeFromSemantics: true,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
          ),
        ),
        null => null,
      },
    ),
  );
}
