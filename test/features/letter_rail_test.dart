import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pagewick/app/theme/app_theme.dart';
import 'package:pagewick/app/theme/tokens.dart';
import 'package:pagewick/features/library/letter_rail.dart';

void main() {
  // # and the alphabet: an odd number, so with every second letter shown the
  // last slot is only half used.
  final letters = ['#', ...'ABCDEFGHIJKLMNOPQRSTUVWXYZ'.split('')];

  Future<void> pumpRail(
    WidgetTester tester,
    double height, {
    ValueChanged<int>? onLetter,
  }) => tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(AppStyle.expressive, Brightness.light),
      home: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: LetterRail.slotWidth,
          height: height,
          child: LetterRail(letters: letters, onLetter: onLetter ?? (_) {}),
        ),
      ),
    ),
  );

  testWidgets('fits whatever height it has', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 900);
    addTearDown(tester.view.reset);
    for (var height = 0.0; height <= 700; height += 7) {
      await pumpRail(tester, height);
      expect(tester.takeException(), isNull, reason: '$height high');
    }
    // 27 letters of 24 each fit in 700.
    expect(find.byType(Text), findsNWidgets(27));
  });

  testWidgets('with every second letter shown, sliding reaches each', (
    tester,
  ) async {
    final reached = <int>{};
    await pumpRail(tester, 340, onLetter: reached.add);
    expect(find.byType(Text), findsNWidgets(14));
    final rail = tester.getRect(
      find.descendant(
        of: find.byType(LetterRail),
        matching: find.byType(Listener),
      ),
    );
    expect(rail.height, lessThanOrEqualTo(340));
    final finger = await tester.startGesture(rail.topCenter);
    for (var y = rail.top; y < rail.bottom; y += 4) {
      await finger.moveTo(Offset(rail.center.dx, y));
    }
    await finger.up();
    await tester.pump();
    expect(reached, hasLength(27));
  });
}
