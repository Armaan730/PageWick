import 'package:material_ui/material_ui.dart';

/// A thin line along the reader's bottom bar: [fill] up to [progress]
/// (0 to 1), [track] after it. Decoration only; the page counter says the
/// same thing to TalkBack.
class ReadingProgressLine extends StatelessWidget {
  const ReadingProgressLine({
    super.key,
    required this.progress,
    required this.fill,
    required this.track,
  });

  static const height = 2.0;

  final double progress;
  final Color fill;
  final Color track;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Container(
      height: height,
      color: track,
      alignment: AlignmentDirectional.centerStart,
      child: AnimatedFractionallySizedBox(
        duration: const Duration(milliseconds: 150),
        widthFactor: progress.clamp(0.0, 1.0),
        // Full height: a ColoredBox with no child would shrink to nothing.
        heightFactor: 1,
        child: ColoredBox(key: const ValueKey('progress-fill'), color: fill),
      ),
    ),
  );
}
