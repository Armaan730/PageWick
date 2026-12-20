import 'package:flutter_test/flutter_test.dart';
import 'package:pagewick/app/settled_frame.dart';

void main() {
  const wait = SettledFrame.wait;
  const count = SettledFrame.count;

  // testWidgets for its clock: pump moves the timers on.
  testWidgets('a few more frames once the screen settles, then none', (
    tester,
  ) async {
    var asked = 0;
    final settled = SettledFrame(() {
      asked++;
      return true;
    });

    settled.onFrame();
    expect(asked, 0);
    for (var i = 1; i <= count; i++) {
      await tester.pump(wait);
      expect(asked, i);
      settled.onFrame(); // the frame it asked for is drawn
    }
    await tester.pump(const Duration(seconds: 5));
    expect(asked, count, reason: 'it must not keep the phone drawing');

    settled.onFrame();
    await tester.pump(wait);
    expect(asked, count + 1, reason: 'the next change gets its own');
  });

  testWidgets('none while the screen keeps changing', (tester) async {
    var asked = 0;
    final settled = SettledFrame(() {
      asked++;
      return true;
    });
    for (var i = 0; i < 60; i++) {
      settled.onFrame();
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(asked, 0);
    await tester.pump(wait);
    expect(asked, 1);
  });

  testWidgets('the frame after a refusal is a real one, with all its extras', (
    tester,
  ) async {
    var asked = 0;
    var inBackground = true;
    final settled = SettledFrame(() {
      asked++;
      return !inBackground;
    });
    settled.onFrame();
    await tester.pump(const Duration(seconds: 5));
    expect(asked, 1, reason: 'it waits for the app to come back');

    inBackground = false;
    asked = 0;
    settled.onFrame(); // reopened
    for (var i = 0; i < count; i++) {
      await tester.pump(wait);
      settled.onFrame();
    }
    await tester.pump(const Duration(seconds: 5));
    expect(asked, count);
  });
}
