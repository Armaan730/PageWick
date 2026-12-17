import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pagewick/app/theme/app_theme.dart';
import 'package:pagewick/app/theme/tokens.dart';
import 'package:pagewick/features/tools/tool_bar.dart';
import 'package:pagewick/l10n/app_localizations.dart';

void main() {
  for (final (name, width, oneRow) in [
    ('a tablet', 1200.0, true),
    ('a phone', 600.0, false),
  ]) {
    testWidgets('names aren\'t cut short at 200% text on $name', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 800);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(AppStyle.blotter, Brightness.light),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Scaffold(
            bottomNavigationBar: SelectionActionsBar(
              count: 2,
              onStop: () {},
              actions: [
                for (final label in ['Rotate', 'Duplicate'])
                  BarAction(icon: Icons.circle, label: label, onTap: () {}),
              ],
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      for (final label in ['2 selected', 'Rotate', 'Duplicate']) {
        final text = tester.renderObject<RenderParagraph>(
          find.descendant(
            of: find.text(label),
            matching: find.byType(RichText),
          ),
        );
        expect(text.didExceedMaxLines, isFalse, reason: label);
      }
      // Beside the count, or on a line of their own under it.
      final count = tester.getRect(find.byIcon(Icons.close));
      final action = tester.getRect(find.byIcon(Icons.circle).first);
      expect(action.top < count.bottom, oneRow);
    });
  }
}
