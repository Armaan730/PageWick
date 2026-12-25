import 'dart:math' as math;

import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter/scheduler.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_theme.dart';
import '../../l10n/app_localizations.dart';
import '../opening/open_document.dart';
import '../settings/reading_defaults_provider.dart';
import 'page_mark.dart';
import 'pick_stamp_sheet.dart' show stampName;
import 'signing.dart';
import 'stamps.dart';

/// The frame round the selected stamp, over the viewer: drag inside it to
/// move the stamp, its corner to resize it, the cross to remove it. The
/// stamps themselves are painted on the pages (`paintStamps`).
///
/// Everywhere else touches go through to the viewer, so the pages scroll and
/// zoom as usual, and a tap on another stamp selects it.
class SigningLayer extends ConsumerStatefulWidget {
  const SigningLayer({
    super.key,
    required this.document,
    required this.view,
    required this.onScreen,
    required this.pageSize,
    required this.insets,
    required this.onRemove,
  });

  final OpenedDocument document;

  /// Says when the pages moved on screen.
  final Listenable view;

  /// Where a stamp is in this layer now; null while the viewer isn't ready.
  final Rect? Function(PlacedStamp stamp) onScreen;

  /// A page's size in points, as it's shown.
  final Size Function(int page) pageSize;

  /// What the reader's bars cover.
  final EdgeInsets insets;

  final ValueChanged<int> onRemove;

  @override
  ConsumerState<SigningLayer> createState() => _SigningLayerState();
}

class _SigningLayerState extends ConsumerState<SigningLayer> {
  /// Between the stamp and its frame.
  static const _gap = 8.0;

  @override
  void initState() {
    super.initState();
    widget.view.addListener(_moved);
  }

  @override
  void didUpdateWidget(SigningLayer old) {
    super.didUpdateWidget(old);
    if (old.view == widget.view) return;
    old.view.removeListener(_moved);
    widget.view.addListener(_moved);
  }

  @override
  void dispose() {
    widget.view.removeListener(_moved);
    super.dispose();
  }

  /// The viewer can move its pages in the middle of a frame (when the window
  /// changes size), when nothing can be rebuilt.
  void _moved() {
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() {});
      });
      return;
    }
    setState(() {});
  }

  SigningController get _signing =>
      ref.read(signingProvider(widget.document).notifier);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(signingProvider(widget.document));
    if (state.holding != null || state.saving) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, box) => Stack(
        children: [
          for (final (i, placed) in state.placed.indexed)
            if (widget.onScreen(placed) case final rect?)
              if (i == state.selected)
                ..._frame(
                  l10n,
                  i,
                  placed,
                  rect,
                  widget.insets.deflateRect(Offset.zero & box.biggest),
                )
              else
                // For TalkBack only: a tap reaches the stamp through the
                // viewer.
                Positioned.fromRect(
                  rect: _atLeast48(rect),
                  child: Semantics(
                    container: true,
                    button: true,
                    label: l10n.signItemLabel(
                      stampName(l10n, placed.stamp),
                      placed.page,
                    ),
                    onTap: () => _signing.select(i),
                  ),
                ),
        ],
      ),
    );
  }

  static Rect _atLeast48(Rect rect) => Rect.fromCenter(
    center: rect.center,
    width: math.max(48, rect.width),
    height: math.max(48, rect.height),
  );

  List<Widget> _frame(
    AppLocalizations l10n,
    int index,
    PlacedStamp placed,
    Rect rect,
    Rect clear,
  ) {
    final frame = rect.inflate(_gap);
    final decor = PageWickDecor.of(context);
    final floating = decor.floatingBars;
    final mark = pageMark(context, ref.watch(pageColourProvider));
    final knob = floating ? 34.0 : 28.0;
    final edge = knob / 2;
    final page = widget.pageSize(placed.page);
    // The corner buttons stay between the reader's bars, however large the
    // stamp is, and apart from each other, however small, so there's always
    // something to drag between them. They leave the screen with the stamp.
    Rect button(double dx, double dy) => Rect.fromCenter(
      center: Offset(
        dx.clamp(
          clear.left + edge,
          math.max(clear.left + edge, clear.right - edge),
        ),
        dy.clamp(
          clear.top + edge,
          math.max(clear.top + edge, clear.bottom - edge),
        ),
      ),
      width: 48,
      height: 48,
    );
    final close = button(math.min(frame.left, frame.center.dx - 44), frame.top);
    final corner = button(
      math.max(frame.right, frame.center.dx + 44),
      frame.bottom,
    );
    void change(Rect to) => _signing.moveTo(index, to);
    void nudge(double dx, double dy) {
      final step = page.shortestSide * 0.02;
      change(insidePage(placed.rect.shift(Offset(dx, dy) * step), page));
    }

    final inView = frame.overlaps(clear);
    return [
      Positioned.fromRect(
        key: ValueKey(('frame', index)),
        rect: frame,
        child: IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: floating ? mark.withValues(alpha: 0.12) : null,
              border: Border.all(color: mark, width: 2),
              borderRadius: BorderRadius.circular(floating ? 14 : 4),
            ),
          ),
        ),
      ),
      Positioned.fromRect(
        key: ValueKey(('move', index)),
        rect: _atLeast48(frame),
        child: Semantics(
          container: true,
          selected: true,
          label: l10n.signItemLabel(stampName(l10n, placed.stamp), placed.page),
          customSemanticsActions: {
            CustomSemanticsAction(label: l10n.signMoveUp): () => nudge(0, -1),
            CustomSemanticsAction(label: l10n.signMoveDown): () => nudge(0, 1),
            CustomSemanticsAction(label: l10n.signMoveLeft): () => nudge(-1, 0),
            CustomSemanticsAction(label: l10n.signMoveRight): () => nudge(1, 0),
            CustomSemanticsAction(label: l10n.signLarger): () =>
                change(scaledRect(placed.rect, 1.1, page)),
            CustomSemanticsAction(label: l10n.signSmaller): () =>
                change(scaledRect(placed.rect, 1 / 1.1, page)),
          },
          child: _Drag(
            start: () => placed.rect,
            // Points per pixel on screen.
            scale: placed.rect.width / rect.width,
            onDrag: (from, by) => change(insidePage(from.shift(by), page)),
          ),
        ),
      ),
      if (inView)
        Positioned.fromRect(
          key: ValueKey(('resize', index)),
          rect: corner,
          // TalkBack has Larger and Smaller instead.
          child: ExcludeSemantics(
            child: _Drag(
              start: () => placed.rect,
              scale: placed.rect.width / rect.width,
              onDrag: (from, by) => change(resizedRect(from, by, page)),
              child: Center(
                child: RotatedBox(
                  quarterTurns: 1,
                  child: _Knob(
                    Icons.open_in_full,
                    across: knob,
                    size: 16,
                    colour: floating ? decor.barMark : mark,
                    onColour: floating ? decor.onBarMark : Colors.white,
                  ),
                ),
              ),
            ),
          ),
        ),
      if (inView)
        Positioned.fromRect(
          key: ValueKey(('remove', index)),
          rect: close,
          child: Semantics(
            container: true,
            button: true,
            label: l10n.signRemove,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => widget.onRemove(index),
              child: Center(
                child: _Knob(
                  Icons.close,
                  across: knob,
                  size: 18,
                  colour: floating ? decor.barBackground : mark,
                  onColour: floating ? decor.onBar : Colors.white,
                ),
              ),
            ),
          ),
        ),
    ];
  }
}

/// A round button, smaller than the 48 dp it's touched by.
class _Knob extends StatelessWidget {
  const _Knob(
    this.icon, {
    required this.across,
    required this.size,
    required this.colour,
    required this.onColour,
  });

  final IconData icon;
  final double across;

  /// The icon's.
  final double size;
  final Color colour;
  final Color onColour;

  @override
  Widget build(BuildContext context) => Container(
    width: across,
    height: across,
    decoration: BoxDecoration(
      color: colour,
      shape: BoxShape.circle,
      border: Border.fromBorderSide(PageWickDecor.of(context).barEdge),
    ),
    child: Icon(icon, size: size, color: onColour),
  );
}

/// Reports a drag as how far the finger is from where it began, in points,
/// with the rectangle as it was then: so the stamp keeps under the finger
/// even after it has been held at the page's edge.
class _Drag extends StatefulWidget {
  const _Drag({
    required this.start,
    required this.scale,
    required this.onDrag,
    this.child,
  });

  final Rect Function() start;
  final double scale;
  final void Function(Rect from, Offset by) onDrag;
  final Widget? child;

  @override
  State<_Drag> createState() => _DragState();
}

class _DragState extends State<_Drag> {
  Rect? _from;
  Offset _by = Offset.zero;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    excludeFromSemantics: true,
    // The first few pixels count too.
    dragStartBehavior: DragStartBehavior.down,
    onPanStart: (_) {
      _from = widget.start();
      _by = Offset.zero;
    },
    onPanUpdate: (details) {
      final from = _from;
      if (from == null) return;
      _by += details.delta * widget.scale;
      widget.onDrag(from, _by);
    },
    // A tap on the stamp itself changes nothing; without this it would fall
    // through to the page and let go of it.
    onTap: () {},
    child: widget.child ?? const SizedBox.expand(),
  );
}
