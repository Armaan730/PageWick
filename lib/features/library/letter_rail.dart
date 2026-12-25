import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_theme.dart';

/// The letters down the edge of All PDFs sorted by name: touching one, or
/// sliding a finger along them, jumps the list to that letter.
///
/// Only the letters that have PDFs are given. When they don't all fit, every
/// second (third...) one is shown, but sliding still reaches each of them.
///
/// Left out of TalkBack (each letter is far below a 48 dp target): the list's
/// headings are marked as headings, which TalkBack can already jump between.
class LetterRail extends StatefulWidget {
  const LetterRail({super.key, required this.letters, required this.onLetter});

  final List<String> letters;

  /// Called with the index in [letters] of the letter touched.
  final ValueChanged<int> onLetter;

  /// One letter's place, as in the design.
  static const slotWidth = 20.0;
  static const slotHeight = 24.0;

  @override
  State<LetterRail> createState() => _LetterRailState();
}

class _LetterRailState extends State<LetterRail> {
  /// The letter under the finger, if one is.
  int? _touched;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final decor = PageWickDecor.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final letters = widget.letters;
        final count = letters.length;
        // How many letters fit, in whole slots.
        final room = constraints.maxHeight.isFinite
            ? constraints.maxHeight ~/ LetterRail.slotHeight
            : count;
        if (count == 0 || room == 0) return const SizedBox.shrink();
        final step = (count / room).ceil();
        final slots = (count / step).ceil();
        final height = slots * LetterRail.slotHeight;

        void touch(double dy) {
          final i = (dy / height * count).floor().clamp(0, count - 1);
          if (i == _touched) return;
          setState(() => _touched = i);
          HapticFeedback.selectionClick();
          widget.onLetter(i);
        }

        void release() => setState(() => _touched = null);

        final touched = _touched;
        return ExcludeSemantics(
          child: Align(
            alignment: AlignmentDirectional.topCenter,
            // Raw touches, so the first touch jumps at once and sliding
            // follows the finger; the list behind doesn't get them.
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: (e) => touch(e.localPosition.dy),
              onPointerMove: (e) => touch(e.localPosition.dy),
              onPointerUp: (_) => release(),
              onPointerCancel: (_) => release(),
              child: SizedBox(
                width: LetterRail.slotWidth,
                height: height,
                child: Column(
                  children: [
                    for (var slot = 0; slot < slots; slot++)
                      _slot(
                        // The touched letter shows in its slot, even when
                        // that slot normally shows another.
                        touched != null && touched ~/ step == slot
                            ? letters[touched]
                            : letters[slot * step],
                        on: touched != null && touched ~/ step == slot,
                        scheme: scheme,
                        decor: decor,
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _slot(
    String letter, {
    required bool on,
    required ColorScheme scheme,
    required PageWickDecor decor,
  }) => Container(
    width: LetterRail.slotWidth,
    height: LetterRail.slotHeight,
    alignment: Alignment.center,
    decoration: on
        ? BoxDecoration(
            // On a black bar's colour the letter's tab wouldn't show.
            color: decor.barLine == null
                ? decor.barBackground
                : scheme.secondaryContainer,
            borderRadius: BorderRadius.circular(4),
          )
        : null,
    child: Text(
      letter,
      // Fixed, so the rail fits; the headings grow with the text.
      textScaler: TextScaler.noScaling,
      maxLines: 1,
      overflow: TextOverflow.clip,
      style: TextStyle(
        fontSize: 11,
        height: 1,
        fontWeight: FontWeight.w600,
        color: on ? decor.onBar : scheme.onSurfaceVariant,
      ),
    ),
  );
}
