import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';
import 'floating_dock.dart';
import 'in_turn.dart';
import 'pressed_shape.dart';

/// A [FloatingDock] in a place where several take turns, as in the reader.
/// Given the same [GlobalKey], they are one dock that changes: it grows or
/// shrinks to the new tools, and the button takes its new shape.
class TurningDock extends StatefulWidget {
  const TurningDock({
    super.key,
    required String this.label,
    required this.tools,
    this.button,
  });

  /// No dock for now: the last one slides away.
  const TurningDock.away({super.key})
    : label = null,
      tools = const [],
      button = null;

  /// As in [FloatingDock]. Another name is another dock.
  final String? label;
  final List<Widget> tools;
  final MainButton? button;

  @override
  State<TurningDock> createState() => _TurningDockState();
}

class _TurningDockState extends State<TurningDock> {
  /// What's shown: the dock, or the last one until it's out of sight.
  Widget? _dock;

  @override
  Widget build(BuildContext context) {
    final duration = pressDuration(context);
    final still = duration == Duration.zero;
    final away = widget.label == null;
    if (!away) {
      _dock = _build(widget.label!, duration);
    } else if (still) {
      _dock = null;
    }
    return IgnorePointer(
      ignoring: away,
      child: ExcludeSemantics(
        excluding: away,
        child: AnimatedSlide(
          offset: away ? const Offset(0, 1) : Offset.zero,
          duration: duration,
          curve: Easing.standard,
          onEnd: away && !still ? () => setState(() => _dock = null) : null,
          child: _dock ?? const SizedBox.shrink(),
        ),
      ),
    );
  }

  Widget _build(String label, Duration duration) {
    final tools = InTurn(
      duration: duration,
      from: const Offset(0, 0.25),
      child: SizedBox(
        key: ValueKey(label),
        height: dockHeight,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [for (final tool in widget.tools) Flexible(child: tool)],
        ),
      ),
    );
    return FloatingDock(
      label: label,
      tools: [
        // Can't be told to take no time.
        if (duration == Duration.zero)
          tools
        else
          // Tools on their way out don't stick out of a shrinking dock.
          ClipRect(
            child: AnimatedSize(
              duration: duration,
              curve: Tokens.enterCurve,
              child: tools,
            ),
          ),
      ],
      button: widget.button,
    );
  }
}
