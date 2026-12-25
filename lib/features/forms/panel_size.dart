import 'package:material_ui/material_ui.dart';

import '../../app/parts/floating_panel.dart';
import '../../app/parts/large_app_bar.dart' show isShortScreen;
import '../../app/theme/tokens.dart';

/// The box for typing that sits above the keyboard, for a form's field or
/// for text on the page: a [field], and a row of [buttons] under it. It says
/// how large it is ([PanelSize]).
class TypingPanel extends StatelessWidget {
  const TypingPanel({
    super.key,
    required this.onSize,
    this.subject,
    required this.field,
    required this.buttons,
  });

  final ValueChanged<Size> onSize;

  /// What's being typed in.
  final Object? subject;
  final Widget field;
  final List<Widget> buttons;

  /// The outline of [field].
  static InputBorder border(BuildContext context) =>
      OutlineInputBorder(borderRadius: BorderRadius.circular(18));

  @override
  Widget build(BuildContext context) {
    // On a phone on its side the keyboard leaves too little height for both.
    final beside =
        isShortScreen(context) && MediaQuery.sizeOf(context).width >= 480;
    final content = beside
        ? Row(
            spacing: Tokens.space2,
            children: [
              Expanded(child: field),
              IntrinsicWidth(child: Row(children: buttons)),
            ],
          )
        : Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              field,
              Row(children: buttons),
            ],
          );
    return PanelSize(
      onSize: onSize,
      subject: subject,
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.all(Tokens.space3),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: beside ? 640 : 560),
            child: FloatingPanel(
              radius: 32,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  Tokens.space4,
                  Tokens.space4,
                  Tokens.space4,
                  Tokens.space2,
                ),
                child: content,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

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
