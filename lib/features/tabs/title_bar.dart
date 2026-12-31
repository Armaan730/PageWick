import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_theme.dart';
import '../../l10n/app_localizations.dart';

/// The window's buttons, as `title_bar.h` counts them.
enum WindowButton { minimise, maximise, close }

/// The Windows app's window around Flutter's part of it (`windows/runner`).
///
/// The app draws the title bar, but Windows has the mouse there: it moves the
/// window, and tells how the buttons should look.
class AppWindow extends ChangeNotifier {
  /// [mayClose] is asked before the window closes.
  AppWindow({required Future<bool> Function() mayClose}) {
    _channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'mayClose':
          return mayClose();
        case 'state':
          final [maximised, hovered, pressed] = call.arguments as List;
          _maximised = maximised as bool;
          _hovered = _buttonAt(hovered as int);
          _pressed = _buttonAt(pressed as int);
          notifyListeners();
      }
    });
  }

  // Tests have no window to answer.
  static const _channel = OptionalMethodChannel('pagewick/window');

  bool get maximised => _maximised;
  bool _maximised = false;

  /// The button under the mouse.
  WindowButton? get hovered => _hovered;
  WindowButton? _hovered;

  /// The button held down.
  WindowButton? get pressed => _pressed;
  WindowButton? _pressed;

  List<int> _layout = const [];

  static WindowButton? _buttonAt(int index) =>
      index < 0 ? null : WindowButton.values[index];

  /// In the screen's own pixels: the title bar's [height], how far the app's
  /// [controls] in it reach, and how wide each [button] at its end is. The
  /// window is moved by the rest.
  void setLayout({
    required double height,
    required double controls,
    required double button,
  }) {
    final layout = [height.round(), controls.ceil(), button.round()];
    if (listEquals(layout, _layout)) return;
    _layout = layout;
    unawaited(
      _channel.invokeMethod<void>('layout', Int32List.fromList(layout)),
    );
  }

  /// Does what [button] is for.
  void press(WindowButton button) =>
      unawaited(_channel.invokeMethod<void>('press', button.index));

  @override
  void dispose() {
    _channel.setMethodCallHandler(null);
    super.dispose();
  }
}

/// How much larger than usual the title bar is, for larger text.
double titleBarScale(BuildContext context) =>
    (MediaQuery.textScalerOf(context).scale(13) / 13).clamp(1.0, 1.4);

/// The window's title bar: [child] with the app's own controls, room to move
/// the window by, and the window's buttons.
class TitleBar extends StatefulWidget {
  const TitleBar({super.key, required this.window, required this.child});

  final AppWindow window;
  final Widget child;

  static const height = 40.0;

  /// Each of the window's buttons.
  static const button = 46.0;

  /// Always there, however many tabs are open.
  static const room = 48.0;

  @override
  State<TitleBar> createState() => _TitleBarState();
}

class _TitleBarState extends State<TitleBar> {
  final _controls = GlobalKey();

  void _tellWindow(double height, double pixels) {
    if (!mounted) return;
    final box = _controls.currentContext!.findRenderObject()! as RenderBox;
    final end = box.localToGlobal(box.size.topRight(Offset.zero)).dx;
    widget.window.setLayout(
      height: height * pixels,
      controls: end * pixels,
      button: TitleBar.button * pixels,
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, _) {
      final height = TitleBar.height * titleBarScale(context);
      final pixels = MediaQuery.devicePixelRatioOf(context);
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _tellWindow(height, pixels),
      );
      return Material(
        color: PageWickDecor.of(context).readerBackdrop,
        child: SizedBox(
          height: height,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 4, TitleBar.room, 0),
                  child: Align(
                    alignment: Alignment.bottomLeft,
                    child: KeyedSubtree(key: _controls, child: widget.child),
                  ),
                ),
              ),
              ListenableBuilder(
                listenable: widget.window,
                builder: (context, _) => Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final button in WindowButton.values)
                      _WindowButton(window: widget.window, button: button),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _WindowButton extends StatelessWidget {
  const _WindowButton({required this.window, required this.button});

  final AppWindow window;
  final WindowButton button;

  /// Windows' own red.
  static const _red = Color(0xFFC42B1C);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ink = Theme.of(context).colorScheme.onSurface;
    final hovered = window.hovered == button;
    final pressed = hovered && window.pressed == button;
    final closing = hovered && button == WindowButton.close;
    return Semantics(
      container: true,
      button: true,
      label: switch (button) {
        WindowButton.minimise => l10n.windowMinimise,
        WindowButton.maximise =>
          window.maximised ? l10n.windowRestore : l10n.windowMaximise,
        WindowButton.close => l10n.windowClose,
      },
      child: GestureDetector(
        // For screen readers: Windows has the mouse here.
        onTap: () => window.press(button),
        child: ColoredBox(
          color: closing
              ? _red.withValues(alpha: pressed ? 0.9 : 1)
              : ink.withValues(
                  alpha: pressed
                      ? 0.05
                      : hovered
                      ? 0.09
                      : 0,
                ),
          child: SizedBox(
            width: TitleBar.button,
            child: CustomPaint(
              painter: _Sign(
                button: button,
                maximised: window.maximised,
                colour: (closing ? Colors.white : ink).withValues(
                  alpha: pressed ? 0.7 : 1,
                ),
                pixels: MediaQuery.devicePixelRatioOf(context),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A button's sign, in lines on whole [pixels] of the screen like Windows'.
class _Sign extends CustomPainter {
  const _Sign({
    required this.button,
    required this.maximised,
    required this.colour,
    required this.pixels,
  });

  final WindowButton button;
  final bool maximised;
  final Color colour;
  final double pixels;

  @override
  void paint(Canvas canvas, Size size) {
    // From here on in the screen's pixels.
    canvas.scale(1 / pixels);
    final line = math.max(1, pixels.floor()).toDouble();
    final side = (10 * pixels).roundToDouble();
    // Lines have their middle on half of their width.
    final box = Rect.fromLTWH(
      ((size.width * pixels - side) / 2).roundToDouble(),
      ((size.height * pixels - side) / 2).roundToDouble(),
      side,
      side,
    ).deflate(line / 2);
    final paint = Paint()
      ..color = colour
      ..style = PaintingStyle.stroke
      ..strokeWidth = line;
    switch (button) {
      case WindowButton.minimise:
        final y = box.top + (box.height / 2).roundToDouble();
        canvas.drawLine(
          Offset(box.left - line / 2, y),
          Offset(box.right + line / 2, y),
          paint,
        );
      case WindowButton.maximise when maximised:
        final step = (2 * pixels).roundToDouble();
        canvas
          ..drawRect(
            Rect.fromLTRB(
              box.left,
              box.top + step,
              box.right - step,
              box.bottom,
            ),
            paint,
          )
          ..drawPath(
            Path()
              ..moveTo(box.left + step, box.top + step)
              ..lineTo(box.left + step, box.top)
              ..lineTo(box.right, box.top)
              ..lineTo(box.right, box.bottom - step)
              ..lineTo(box.right - step, box.bottom - step),
            paint,
          );
      case WindowButton.maximise:
        canvas.drawRect(box, paint);
      case WindowButton.close:
        canvas
          ..drawLine(box.topLeft, box.bottomRight, paint)
          ..drawLine(box.topRight, box.bottomLeft, paint);
    }
  }

  @override
  bool shouldRepaint(_Sign old) =>
      old.button != button ||
      old.maximised != maximised ||
      old.colour != colour ||
      old.pixels != pixels;
}
