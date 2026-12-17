import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pagewick/app/action_message.dart';

void main() {
  Future<void> show(WidgetTester tester, {required bool talkBack}) async {
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(accessibleNavigation: talkBack),
          child: ScaffoldMessenger(child: child!),
        ),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showActionMessage(
                ScaffoldMessenger.of(context),
                text: 'Underline deleted',
                label: 'Undo',
                onPressed: () {},
              ),
              child: const Text('Delete'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Undo'), findsOneWidget);
  }

  testWidgets('a message with a button closes by itself', (tester) async {
    await show(tester, talkBack: false);

    await tester.pump(actionMessageDuration - const Duration(seconds: 1));
    expect(find.text('Undo'), findsOneWidget);

    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('Undo'), findsNothing);
  });

  testWidgets('with TalkBack on, it stays until it is dismissed', (
    tester,
  ) async {
    await show(tester, talkBack: true);

    await tester.pump(const Duration(minutes: 1));
    await tester.pumpAndSettle();
    expect(find.text('Undo'), findsOneWidget);
  });
}
