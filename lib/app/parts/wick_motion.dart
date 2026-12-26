import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

/// One moment of a moving wick.
@immutable
class WickFrame {
  const WickFrame({
    required this.from,
    double? to,
    this.burnt = 0,
    this.lean = 0,
    this.grow = 1,
    this.glow = 0,
    this.sweep,
    this.pass,
  }) : to = to ?? from;

  /// How far the wick was burnt before and how far it will be, 0 to 1, and
  /// how much of the way between the two is done.
  final double from;
  final double to;
  final double burnt;

  /// The flame: how far it leans (in degrees), how tall it is, and how
  /// brightly it glows.
  final double lean;
  final double grow;
  final double glow;

  /// The light that catches the flame: on its way there from 0 to 1, then
  /// leaving from 1 to 2.
  final double? sweep;

  /// The light that runs along a wick at rest, 0 to 1.
  final double? pass;
}

/// The page number, the turn (0 to 1) of the shape behind the arrow, and the
/// wick itself. Apart, so that a light on the wick draws only the wick.
typedef WickMotion = ({
  ValueListenable<int> page,
  ValueListenable<double> turn,
  ValueListenable<WickFrame> frame,
});

/// Moves a card's wick. When [page] has changed since the card was last seen,
/// the wick burns to it while a light runs along it; as the light catches the
/// flame, the flame flares and the shape behind the arrow turns once. At rest
/// a light runs along the wick again and again, with pauses in which nothing
/// is drawn. After [passes] without a touch it rests too, since it costs power,
/// until the screen is touched or the card is seen anew.
///
/// Only while it can be seen, and not with *Remove animations*.
class BurningWick extends StatefulWidget {
  const BurningWick({
    super.key,
    required this.page,
    required this.pages,
    required this.builder,
  });

  final int page;

  /// At least 1.
  final int pages;
  final Widget Function(BuildContext context, WickMotion motion) builder;

  /// From the card coming back into view to the wick burning: the reader has
  /// left the screen by then.
  static const settle = Duration(milliseconds: 380);
  static const flare = Duration(milliseconds: 2400);
  static const pass = Duration(milliseconds: 1100);
  static const pause = Duration(milliseconds: 1700);

  /// About half a minute.
  static const passes = 11;

  /// Longer for more pages, up to a limit.
  static Duration burn(int pages) =>
      Duration(milliseconds: math.min(1400, 620 + 60 * pages));

  @override
  State<BurningWick> createState() => _BurningWickState();
}

class _BurningWickState extends State<BurningWick>
    with SingleTickerProviderStateMixin {
  late final _clock = AnimationController(vsync: this);
  Timer? _wait;

  /// What runs now, for each frame of [_clock]; null at rest.
  void Function(double)? _each;

  /// The page the card shows, or is burning to.
  late int _shown = widget.page;
  late final _page = ValueNotifier(widget.page);
  final _turn = ValueNotifier(0.0);
  late final _frame = ValueNotifier(_rest);
  bool _moves = false;

  /// How often the light has run since the last touch.
  int _passes = 0;
  late final AppLifecycleListener _life;

  double _part(int page) => (page / widget.pages).clamp(0, 1).toDouble();
  WickFrame get _rest => WickFrame(from: _part(_shown));

  @override
  void initState() {
    super.initState();
    _clock.addListener(() => _each?.call(_clock.value));
    _life = AppLifecycleListener(onResume: _wake);
    GestureBinding.instance.pointerRouter.addGlobalRoute(_onPointer);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.disableAnimationsOf(context);
    final moves =
        !still &&
        TickerMode.valuesOf(context).enabled &&
        Visibility.of(context);
    if (still) _shown = widget.page;
    if (moves == _moves && !still) return;
    _moves = moves;
    _passes = 0;
    _stop();
    _next();
  }

  @override
  void didUpdateWidget(BurningWick old) {
    super.didUpdateWidget(old);
    if (widget.pages != old.pages ||
        (widget.page != old.page && MediaQuery.disableAnimationsOf(context))) {
      _shown = widget.page;
      _stop();
      _next();
    } else if (widget.page != old.page && _moves && _page.value == _shown) {
      // Nothing but a light is running, if that.
      _stop();
      _next();
    }
  }

  @override
  void dispose() {
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_onPointer);
    _life.dispose();
    _wait?.cancel();
    _clock.dispose();
    _page.dispose();
    _turn.dispose();
    _frame.dispose();
    super.dispose();
  }

  void _onPointer(PointerEvent event) {
    if (event is PointerDownEvent) _wake();
  }

  void _wake() {
    _passes = 0;
    if (_each == null && !(_wait?.isActive ?? false)) _next();
  }

  void _stop() {
    _wait?.cancel();
    _each = null;
    _clock.stop();
    _page.value = _shown;
    _turn.value = 0;
    _frame.value = _rest;
  }

  void _run(Duration length, void Function(double) each, VoidCallback done) {
    _each = each;
    _clock
      ..duration = length
      ..value = 0
      ..forward().whenComplete(done);
  }

  /// Waits, then burns to a new page or lets the light run along.
  void _next() {
    if (!_moves) return;
    final burn = widget.page != _shown;
    if (burn) {
      _passes = 0;
    } else if (_passes++ >= BurningWick.passes) {
      return;
    }
    _wait = Timer(
      burn ? BurningWick.settle : BurningWick.pause,
      burn ? _burn : _pass,
    );
  }

  void _burn() {
    final from = _shown, to = widget.page;
    _shown = to;
    _run(BurningWick.burn((to - from).abs()), (q) {
      final burnt = q * q * (3 - 2 * q);
      final high = math.sin(math.pi * q);
      _page.value = (from + (to - from) * burnt).round();
      _frame.value = WickFrame(
        from: _part(from),
        to: _part(to),
        burnt: burnt,
        lean: (to > from ? 16 : -16) * high,
        grow: 1 + 0.1 * high,
        glow: 0.15 * high,
        sweep: math.pow(q, 1.6).toDouble(),
      );
    }, _flare);
  }

  void _flare() => _run(BurningWick.flare, (q) {
    final t = q * BurningWick.flare.inMilliseconds / 1000;
    final fading = math.pow(1 - q, 1.4).toDouble();
    final leaving = math.min(1.0, t / 0.42);
    final flare = math.sin(math.pi * leaving);
    _turn.value = 1 - math.pow(1 - math.min(1.0, t / 0.8), 3).toDouble();
    _frame.value = WickFrame(
      from: _part(_shown),
      lean: fading * (9 * math.sin(t * 11) + 5 * math.sin(t * 17.3)),
      grow: 1 + 0.6 * flare + 0.16 * fading * math.sin(t * 13),
      glow: 0.75 * math.max(0.35 * fading, flare),
      sweep: leaving < 1 ? 1 + leaving : null,
    );
  }, _finish);

  void _pass() {
    // Scrolled off the top of the list, but still kept by it.
    final list = context.findAncestorStateOfType<ScrollableState>();
    final card = context.findRenderObject()! as RenderBox;
    final bottom = card.localToGlobal(
      card.size.bottomLeft(Offset.zero),
      ancestor: list?.context.findRenderObject(),
    );
    if (bottom.dy <= 0) return _next();
    _run(
      BurningWick.pass,
      (q) => _frame.value = WickFrame(from: _part(_shown), pass: q),
      _finish,
    );
  }

  void _finish() {
    _stop();
    _next();
  }

  @override
  Widget build(BuildContext context) =>
      widget.builder(context, (page: _page, turn: _turn, frame: _frame));
}
