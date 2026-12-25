import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pagewick/features/annotations/note_editor.dart';
import 'package:pagewick/features/opening/password_dialog.dart';
import 'package:pagewick/features/reader/go_to_page_dialog.dart';
import 'package:pagewick/l10n/app_localizations.dart';

/// The dialogs with something to type in, with the keyboard up. On a phone
/// on its side it leaves them about 100 dp.
void main() {
  final dialogs = <String, void Function(BuildContext context)>{
    'Go to page': (context) => showGoToPageDialog(context, pageCount: 120),
    'the password dialog': (context) => showPasswordDialog(
      context,
      fileName: 'Statement 2026-11.pdf',
      wrongPassword: true,
    ),
    'a new note': showNoteEditor,
  };
  const phones = {
    'upright': (Size(411, 914), 300.0),
    // Gboard's number keys on a real phone, where the status bar takes
    // another 40 dp.
    'on its side': (Size(851, 393), 249.0),
  };

  for (final MapEntry(key: name, value: open) in dialogs.entries) {
    for (final MapEntry(key: way, value: (screen, keyboard))
        in phones.entries) {
      for (final scale in [1.0, 2.0]) {
        testWidgets('$name, phone $way, text $scale: the field is in sight', (
          tester,
        ) async {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = screen;
          tester.view.padding = const FakeViewPadding(top: 40);
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.view.reset);
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          await tester.pumpWidget(
            const MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              home: Scaffold(),
            ),
          );
          open(tester.element(find.byType(Scaffold)));
          await tester.pumpAndSettle();
          tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);

          // Where the typing shows: inside what scrolls, so not behind the
          // title, the buttons or the keyboard.
          final room = tester.getRect(
            find
                .ancestor(
                  of: find.byType(TextField),
                  matching: find.byType(SingleChildScrollView),
                )
                .first,
          );
          final line = tester
              .state<EditableTextState>(find.byType(EditableText))
              .renderEditable;
          final caret = line
              .getLocalRectForCaret(const TextPosition(offset: 0))
              .shift(line.localToGlobal(Offset.zero));
          expect(room.bottom, lessThanOrEqualTo(screen.height - keyboard));
          // The whole line, unless one is as tall as all the room.
          final seen = caret.intersect(room);
          expect(
            seen.height,
            greaterThanOrEqualTo(caret.height * 0.9),
            reason: 'caret $caret, room $room',
          );
          expect(find.byType(FilledButton).hitTestable(), findsOneWidget);
        });
      }
    }
  }
}
