import 'package:material_ui/material_ui.dart';

/// Tells [onSize] how large [child] is: when it first shows, when its size
/// changes, when [subject] does, and whenever the keyboard moves, so what's
/// being typed can be kept in sight above both.
///
/// It listens to the window for the keyboard: inside a `Scaffold`'s body
/// `MediaQuery.viewInsets` is always 0, as the body has been made smaller
/// instead.
class PanelSize extends StatefulWidget {
  const PanelSize({
    super.key,
    required this.onSize,
    this.subject,
    required this.child,
  });

  final ValueChanged<Size> onSize;

  /// What's being typed in.
  final Object? subject;
  final Widget child;

  @override
  State<PanelSize> createState() => _PanelSizeState();
}

class _PanelSizeState extends State<PanelSize> with WidgetsBindingObserver {
  Size? _reported;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didUpdateWidget(PanelSize old) {
    super.didUpdateWidget(old);
    if (old.subject != widget.subject) _reported = null;
  }

  @override
  void didChangeMetrics() {
    _reported = null;
    _report();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _report() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final size = context.size;
      if (size == null || size == _reported) return;
      _reported = size;
      widget.onSize(size);
    });
  }

  @override
  Widget build(BuildContext context) {
    _report();
    return widget.child;
  }
}
