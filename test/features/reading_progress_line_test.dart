import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pagewick/features/reader/reading_progress_line.dart';

void main() {
  testWidgets('the fill covers the read part, at full height', (tester) async {
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 400,
            child: ReadingProgressLine(
              progress: 0.25,
              fill: Color(0xFFC9A24A),
              track: Color(0xFF29443A),
            ),
          ),
        ),
      ),
    );

    final fill = tester.getRect(find.byKey(const ValueKey('progress-fill')));
    expect(fill.width, closeTo(100, 0.5));
    expect(fill.height, ReadingProgressLine.height);
    expect(fill.left, 0);
  });
}
