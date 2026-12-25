import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pagewick/core/pdf/pdf_service.dart';
import 'package:pagewick/features/forms/form_bars.dart';
import 'package:pagewick/features/forms/form_filling.dart';
import 'package:pagewick/features/forms/form_overlays.dart';
import 'package:pagewick/features/forms/form_sheets.dart';
import 'package:pagewick/features/reader/reader_controller.dart';
import 'package:pagewick/features/sign/signing.dart';
import 'package:pagewick/features/sign/stamps.dart';

import '../helpers.dart';
import 'form_filling_test.dart' show formOf, widget;
import 'sign_test.dart' show formDocument;

BuildContext _home(WidgetTester tester) =>
    tester.element(find.byType(Scaffold).first);

void main() {
  final document = formDocument();
  late ProviderContainer container;
  late int saves;
  late List<Size> sizes;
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
    sizes = [];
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
            onPanelSize: sizes.add,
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
    // Lists are in the count: Next goes to them too.
    expect(find.text('1 of 3'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Ada Lovelace');
    await tester.pumpAndSettle();
    expect(state().values.texts['applicant.name'], 'Ada Lovelace');

    await tester.tap(find.byTooltip('Next field'));
    await tester.pumpAndSettle();
    expect(state().typing, 'applicant.phone');
    expect(find.text('Phone'), findsOneWidget);
    expect(find.text('2 of 3'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '0123');
    await tester.pumpAndSettle();

    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(state().typing, isNull);
    expect(find.text('2 of 3 filled'), findsOneWidget);
    // Each field's typing is one change.
    expect(state().history, hasLength(2));
  });

  testWidgets('typing: the keyboard comes up although the page has the focus, '
      'and stays for the next field', (tester) async {
    await pump(tester);
    final page = FocusNode();
    addTearDown(page.dispose);
    FocusScope.of(tester.element(find.byType(FormTopBar))).requestFocus(page);
    forms()
      ..start()
      ..type('applicant.name');
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isTrue);

    tester.testTextInput.enterText('Ada');
    await tester.testTextInput.receiveAction(TextInputAction.next);
    // Not even for a moment.
    expect(tester.testTextInput.isVisible, isTrue);
    await tester.pump();
    expect(tester.testTextInput.isVisible, isTrue);
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isTrue);
    expect(state().typing, 'applicant.phone');
    tester.testTextInput.enterText('0123');
    await tester.pumpAndSettle();
    expect(state().values.texts, {
      'applicant.name': 'Ada',
      'applicant.phone': '0123',
    });
  });

  testWidgets('typing: says so when the keyboard moves or another field is '
      'typed in, to bring the field into sight', (tester) async {
    await pump(tester);
    forms()
      ..start()
      ..type('applicant.name');
    await tester.pumpAndSettle();
    expect(sizes, hasLength(1));
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();
    expect(sizes, hasLength(2));
    forms().type('applicant.phone');
    await tester.pumpAndSettle();
    expect(sizes, hasLength(3));
    await tester.enterText(find.byType(TextField), '0123');
    await tester.pumpAndSettle();
    expect(sizes, hasLength(3));
  });

  testWidgets('typing on a phone on its side stays clear of the top bar', (
    tester,
  ) async {
    await pump(tester);
    tester.view.physicalSize = const Size(914, 411);
    tester.view.viewInsets = const FakeViewPadding(bottom: 230);
    forms()
      ..start()
      ..type('applicant.name');
    await tester.pumpAndSettle();
    final close = tester.getRect(find.byTooltip('Stop filling in'));
    final field = tester.getRect(find.byType(TextField));
    expect(field.top, greaterThan(close.bottom));
    // Its buttons are beside it.
    final next = tester.getRect(find.byTooltip('Next field'));
    expect(next.left, greaterThan(field.right));
    expect(next.center.dy, inInclusiveRange(field.top, field.bottom));
  });

  testWidgets('typing stops at the most a field takes, and says how many', (
    tester,
  ) async {
    await pump(tester);
    forms()
      ..setForm(formOf([widget('code', PdfFieldKind.text, maxLength: 5)]))
      ..start()
      ..type('code');
    await tester.pumpAndSettle();
    expect(find.text('0 of 5 characters'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'abcdefg');
    await tester.pumpAndSettle();
    expect(state().values.texts['code'], 'abcde');
    expect(find.text('5 of 5 characters'), findsOneWidget);
    // Full: nothing more goes in, not even in the middle.
    await tester.enterText(find.byType(TextField), 'abXcde');
    expect(state().values.texts['code'], 'abcde');
    // An emoji is two, and is never cut in half.
    await tester.enterText(find.byType(TextField), '');
    await tester.enterText(find.byType(TextField), 'abcd\u{1F600}');
    expect(state().values.texts['code'], 'abcd');
  });

  testWidgets('a form with only tick boxes counts those', (tester) async {
    await pump(tester);
    forms()
      ..setForm(formOf([widget('pets', PdfFieldKind.checkBox)]))
      ..start();
    await tester.pumpAndSettle();
    expect(find.text('0 ticked'), findsOneWidget);
    forms().toggle(state().fields.single.first);
    await tester.pumpAndSettle();
    expect(find.text('1 ticked'), findsOneWidget);
  });

  testWidgets('the card makes way for the reader\'s other tools', (
    tester,
  ) async {
    await pump(tester);
    final card = find.text('This PDF is a form');
    final reader = container.read(readerProvider(document).notifier);
    final signing = container.read(signingProvider(document).notifier);
    for (final (start, stop) in [
      (() => reader.setSearchOpen(true), () => reader.setSearchOpen(false)),
      (() => reader.setPlacingNote(true), () => reader.setPlacingNote(false)),
      (() => signing.hold(const TickStamp()), signing.letGo),
    ]) {
      start();
      await tester.pumpAndSettle();
      expect(card, findsNothing);
      stop();
      await tester.pumpAndSettle();
      expect(card, findsOneWidget);
    }
  });

  testWidgets('ticks and dots are drawn, and TalkBack hears them right', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await pump(tester);
    forms()
      ..setForm(
        formOf([
          widget(
            'agree',
            PdfFieldKind.checkBox,
            required: true,
            width: 14,
            height: 14,
          ),
        ]),
      )
      ..start();
    final tapped = <String>[];
    Navigator.of(_home(tester)).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          body: Stack(
            children: formFieldOverlays(
              FakePdfPage(1),
              const Rect.fromLTWH(0, 0, 411, 531.88),
              document: document,
              fields: state().fields,
              onTap: (field, _) => tapped.add(field.name),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final box = find.byKey(const ValueKey(('field', 1, 0)));
    expect(find.bySemanticsLabel('Agree, tick box, required'), findsOneWidget);
    expect(
      find.descendant(of: box, matching: find.byType(CustomPaint)),
      findsNothing,
    );
    forms().toggle(state().fields.single.first);
    await tester.pumpAndSettle();
    final mark = find.descendant(of: box, matching: find.byType(CustomPaint));
    expect(tester.getSize(mark), tester.getSize(box));
    expect(
      mark,
      paints
        ..rect()
        ..path(),
    );
    final node = tester.getSemantics(find.bySemanticsLabel('Agree, tick box'));
    expect(node, isSemantics(isChecked: true, hasTapAction: true));
    semantics.dispose();
  });

  testWidgets('the choices of a list leave out the blank one', (tester) async {
    await pump(tester);
    int? picked;
    Navigator.of(_home(tester)).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          body: FieldChoicesPanel(
            field: state().field('moving')!,
            chosen: null,
            onChosen: (option) => picked = option,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('January'), findsOneWidget);
    await tester.tap(find.text('February'));
    expect(picked, 2);
  });
}
