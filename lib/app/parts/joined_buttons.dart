import 'package:material_ui/material_ui.dart';

import 'pressed_shape.dart';

/// A few choices side by side, one of them chosen. The chosen one is a full
/// pill; the others turn a flatter edge to their neighbours, so the row
/// reads as one thing.
class JoinedButtons<T> extends StatelessWidget {
  const JoinedButtons({
    super.key,
    required this.choices,
    required this.chosen,
    required this.onChosen,
    this.fill = false,
  });

  /// Each choice and its name.
  final List<(T, String)> choices;
  final T chosen;

  /// Null when there's nothing to choose for now.
  final ValueChanged<T>? onChosen;

  /// Share the whole width equally, instead of each being as wide as its
  /// name.
  final bool fill;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final onChosen = this.onChosen;
    const full = Radius.circular(24);
    const joined = Radius.circular(10);
    // A shrunk name is lower; its button stays as high as the others.
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, (value, name)) in choices.indexed) ...[
            if (i > 0) const SizedBox(width: 3),
            Flexible(
              fit: fill ? FlexFit.tight : FlexFit.loose,
              child: MergeSemantics(
                child: Semantics(
                  selected: value == chosen,
                  inMutuallyExclusiveGroup: true,
                  child: TextButton(
                    style:
                        TextButton.styleFrom(
                          minimumSize: const Size(48, 48),
                          padding: EdgeInsets.symmetric(
                            horizontal: fill ? 8 : 20,
                            vertical: 6,
                          ),
                          backgroundColor: value == chosen
                              ? scheme.primary
                              : scheme.surfaceContainer,
                          foregroundColor: value == chosen
                              ? scheme.onPrimary
                              : scheme.onSurface,
                          disabledBackgroundColor: scheme.surfaceContainer,
                          disabledForegroundColor: scheme.onSurface.withValues(
                            alpha: value == chosen ? 0.6 : 0.38,
                          ),
                          animationDuration: pressDuration(context),
                        ).copyWith(
                          shape: pressedShape(
                            value == chosen
                                ? const BorderRadius.all(full)
                                : BorderRadiusDirectional.horizontal(
                                    start: i == 0 ? full : joined,
                                    end: i == choices.length - 1
                                        ? full
                                        : joined,
                                  ),
                          ),
                        ),
                    onPressed: onChosen == null ? null : () => onChosen(value),
                    // Large text is drawn smaller rather than broken inside
                    // a word.
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        name,
                        softWrap: false,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: value == chosen
                              ? FontWeight.w700
                              : FontWeight.w400,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
