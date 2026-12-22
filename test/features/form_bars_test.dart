import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pagewick/core/pdf/pdf_service.dart';
import 'package:pagewick/features/forms/form_bars.dart';
import 'package:pagewick/features/forms/form_filling.dart';
import 'package:pagewick/features/forms/form_sheets.dart';

import '../helpers.dart';
import 'form_filling_test.dart' show formOf, widget;
import 'sign_test.dart' show formDocument;

BuildContext _home(WidgetTester tester) =>
    tester.element(find.byType(Scaffold).first);

void main() {
  final document = formDocument();
  late ProviderContainer container;
  late int saves;
  late int fills;

  FormFillingState state() => container.read(formFillingProvider(document));
  FormFillingController forms() =>
      container.read(formFillingProvider(document).notifier);

  /// A screen with the card in the middle and the bars at the edges, the
  /// way the reader has them.
  Future<void> pump(WidgetTester tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(411, 914);
    addTearDown(tester.view.reset);
    saves = 0;
    fills = 0;
    await pumpApp(tester);
    container = ProviderScope.containerOf(_home(tester));
    Navigator.of(_home(tester)).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: PreferredSize(
            preferredSize: const Size.fromHeight(64),
            child: FormTopBar(document: document, onClose: () {}),
          ),
          body: Align(
            alignment: Alignment.bottomCenter,
            child: FormCard(document: document, onFill: () => fills++),
          ),
          bottomNavigationBar: FormBottomBar(
            document: document,
            onSave: () => saves++,
            onPanelSize: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    forms().setForm(
      formOf([
        widget('applicant.name', PdfFieldKind.text, label: 'Full name'),
        widget('applicant.phone', PdfFieldKind.text, index: 1, top: 650),
        widget(
          'moving',
          PdfFieldKind.comboBox,
          index: 2,
          top: 600,
          options: [' ', 'January', 'February'],
        ),
        widget('pets', PdfFieldKind.checkBox, index: 3, top: 550),
      ]),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('the card offers to fill in, once', (tester) async {
    await pump(tester);
    expect(find.text('This PDF is a form'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Fill in'));
    expect(fills, 1);
    await tester.tap(find.byTooltip('Not now'));
    await tester.pumpAndSettle();
    expect(find.text('This PDF is a form'), findsNothing);
    expect(state().cardDismissed, isTrue);
  });

  testWidgets('the bar counts what is filled; Save once something changed', (
    tester,
  ) async {
    await pump(tester);
    forms().start();
    await tester.pumpAndSettle();
    expect(find.text('This PDF is a form'), findsNothing);
    expect(find.text('0 of 3 filled'), findsOneWidget);
    expect(find.text('Tap a field to fill it in'), findsOneWidget);
    await tester.tap(find.text('Save'));
    expect(saves, 0);

    forms().choose('moving', 2);
    await tester.pumpAndSettle();
    expect(find.text('1 of 3 filled'), findsOneWidget);
    await tester.tap(find.text('Save'));
    expect(saves, 1);

    await tester.tap(find.byTooltip('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('0 of 3 filled'), findsOneWidget);
  });

  testWidgets('typing: the panel names the field and goes through them', (
    tester,
  ) async {
    await pump(tester);
    forms()
      ..start()
      ..type('applicant.name');
    await tester.pumpAndSettle();
    expect(find.text('Full name'), findsOneWidget);
    expect(find.text('1 of 2'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Ada Lovelace');
    await tester.pumpAndSettle();
    expect(state().values.texts['applicant.name'], 'Ada Lovelace');

    await tester.tap(find.byTooltip('Next field'));
    await tester.pumpAndSettle();
    expect(state().typing, 'applicant.phone');
    expect(find.text('Phone'), findsOneWidget);
    expect(find.text('2 of 2'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '0123');
    await tester.pumpAndSettle();

    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(state().typing, isNull);
    expect(find.text('2 of 3 filled'), findsOneWidget);
    // Each field's typing is one change.
    expect(state().history, hasLength(2));
  });

  testWidgets('the choices sheet leaves out the blank one', (tester) async {
    await pump(tester);
    int? picked = -1;
    showFieldChoices(
      _home(tester),
      field: state().field('moving')!,
      chosen: null,
    ).then((option) => picked = option);
    await tester.pumpAndSettle();
    expect(find.text('January'), findsOneWidget);
    expect(find.text('February'), findsOneWidget);
    await tester.tap(find.text('February'));
    await tester.pumpAndSettle();
    expect(picked, 2);
  });
}
