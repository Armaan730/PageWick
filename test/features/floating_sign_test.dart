import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pagewick/app/parts/floating_dock.dart';
import 'package:pagewick/core/pdf/pdf_service.dart';
import 'package:pagewick/features/forms/form_bars.dart';
import 'package:pagewick/features/forms/form_filling.dart';
import 'package:pagewick/features/forms/form_sheets.dart';
import 'package:pagewick/features/forms/type_on_page_bar.dart';
import 'package:pagewick/features/sign/draw_signature_screen.dart';
import 'package:pagewick/features/sign/pick_stamp_sheet.dart';
import 'package:pagewick/features/sign/signature.dart';
import 'package:pagewick/features/sign/signature_pad.dart';
import 'package:pagewick/features/sign/signing.dart';
import 'package:pagewick/features/sign/signing_bars.dart';
import 'package:pagewick/features/sign/stamps.dart';

import '../helpers.dart';
import 'form_filling_test.dart' show formOf, widget;
import 'sign_test.dart' show formDocument, testSignature;

/// Sign and Fill in form where bars float: the Expressive style's layout.
/// The viewer needs a real PDF, so the bars are shown over an empty page.

const _phone = Size(411, 914);
const _page = Size(612, 792);

final _document = formDocument();

final _form = formOf([
  widget('name', PdfFieldKind.text, label: 'Full name'),
  widget(
    'library',
    PdfFieldKind.comboBox,
    index: 1,
    top: 650,
    label: 'Collect your card from',
    options: [' ', 'Main Street library', 'Riverside library', 'By post'],
  ),
  widget('phone', PdfFieldKind.text, index: 2, top: 600),
  widget('news', PdfFieldKind.checkBox, index: 3, top: 550),
]);

BuildContext _home(WidgetTester tester) =>
    tester.element(find.byType(Scaffold).first);

Future<ProviderContainer> _pump(
  WidgetTester tester, {
  Size screen = _phone,
  double textScale = 1,
  String theme = 'light',
  FakeSignatureStore? signatures,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = screen;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await pumpApp(
    tester,
    signatures: signatures,
    prefsValues: {
      'onboardingDone': true,
      'appStyle': 'expressive',
      'themeMode': theme,
    },
  );
  final container = ProviderScope.containerOf(_home(tester));
  final signing = container.listen(signingProvider(_document), (_, _) {});
  final form = container.listen(formFillingProvider(_document), (_, _) {});
  addTearDown(signing.close);
  addTearDown(form.close);
  return container;
}

/// The bars at the edges, as the reader has them.
Future<void> _show(WidgetTester tester, Widget top, Widget bottom) async {
  Navigator.of(_home(tester)).push(
    MaterialPageRoute<void>(
      builder: (_) => Scaffold(
        body: Stack(
          children: [
            Positioned(left: 0, right: 0, bottom: 0, child: bottom),
            Positioned(left: 0, right: 0, top: 0, child: top),
          ],
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Signing's bars; [log] gets what was tapped.
Future<SigningController> _sign(
  WidgetTester tester,
  List<String> log, {
  Size screen = _phone,
  double textScale = 1,
  String theme = 'light',
}) async {
  final container = await _pump(
    tester,
    screen: screen,
    textScale: textScale,
    theme: theme,
  );
  await _show(
    tester,
    SigningTopBar(
      document: _document,
      title: 'Sign',
      closeTooltip: 'Stop signing',
      onClose: () => log.add('close'),
    ),
    SigningBottomBar(
      document: _document,
      onPick: () => log.add('pick'),
      onAdd: (kind) => log.add(kind.name),
      onDate: () => log.add('date'),
      onSave: () => log.add('save'),
    ),
  );
  return container.read(signingProvider(_document).notifier);
}

/// Filling in's bars.
Future<ProviderContainer> _fill(
  WidgetTester tester,
  List<String> log, {
  Size screen = _phone,
  double textScale = 1,
  String theme = 'light',
  List<Size>? sizes,
  PdfForm? form,
}) async {
  final container = await _pump(
    tester,
    screen: screen,
    textScale: textScale,
    theme: theme,
  );
  container.read(formFillingProvider(_document).notifier)
    ..setForm(form ?? _form)
    ..start();
  await _show(
    tester,
    FormTopBar(document: _document, onClose: () => log.add('close')),
    FormBottomBar(
      document: _document,
      onSave: () => log.add('save'),
      onPanelSize: (size) => sizes?.add(size),
    ),
  );
  return container;
}

/// The bars for typing on a form without fields.
Future<SigningController> _type(
  WidgetTester tester,
  List<String> log, {
  Size screen = _phone,
  double textScale = 1,
  String theme = 'light',
}) async {
  final container = await _pump(
    tester,
    screen: screen,
    textScale: textScale,
    theme: theme,
  );
  final signing = container.read(signingProvider(_document).notifier)
    ..startTyping();
  await _show(
    tester,
    SigningTopBar(
      document: _document,
      title: 'Fill in form',
      closeTooltip: 'Stop filling in',
      onClose: () => log.add('close'),
    ),
    TypeOnPageBar(
      document: _document,
      onSave: () => log.add('save'),
      onPanelSize: (_) {},
    ),
  );
  return signing;
}

/// What's in the typing panel.
String _typed(WidgetTester tester) =>
    tester.widget<TextField>(find.byType(TextField)).controller!.text;

/// Whether the dock's [name] is chosen.
bool _chosen(WidgetTester tester, String name) =>
    tester.widget<DockTool>(find.widgetWithText(DockTool, name)).chosen;

/// Whether the dock's [name] can be used.
bool _on(WidgetTester tester, String name) =>
    tester
        .widget<ButtonStyleButton>(
          find.ancestor(
            of: find.text(name),
            matching: find.bySubtype<ButtonStyleButton>(),
          ),
        )
        .onPressed !=
    null;

void main() {
  testWidgets('typing: leaving an empty text for another shows that one', (
    tester,
  ) async {
    final signing = await _type(tester, []);
    signing
      ..put(1, _page, const Offset(100, 300), TextStamp('Ada'))
      ..put(1, _page, const Offset(100, 500), TextStamp('Pune'))
      ..select(0);
    await tester.pumpAndSettle();
    expect(_typed(tester), 'Ada');
    signing.setText('');
    await tester.pumpAndSettle();
    signing.select(1);
    await tester.pumpAndSettle();
    expect(_typed(tester), 'Pune');
  });

  group('signing', () {
    testWidgets('the dock adds each kind; Save once something is placed', (
      tester,
    ) async {
      final log = <String>[];
      final signing = await _sign(tester, log);
      expect(_on(tester, 'Save'), isFalse);
      for (final name in ['Signature', 'Initials', 'Date']) {
        await tester.tap(find.text(name));
      }
      expect(log, ['signature', 'initials', 'date']);

      signing
        ..hold(SignatureStamp(testSignature()))
        ..place(1, _page, const Offset(300, 400));
      await tester.pumpAndSettle();
      expect(find.text('1 added'), findsOneWidget);
      await tester.tap(find.text('Save'));
      await tester.tap(find.byTooltip('Stop signing'));
      expect(log.skip(3), ['save', 'close']);
    });

    testWidgets('says where to tap, with what is held lit; ✕ lets go of it', (
      tester,
    ) async {
      final signing = await _sign(tester, []);
      signing.hold(DateStamp('24 December 2026'));
      await tester.pumpAndSettle();
      expect(find.text('Tap where it goes'), findsOneWidget);
      expect(_chosen(tester, 'Date'), isTrue);
      expect(_chosen(tester, 'Signature'), isFalse);
      // Nothing is on the page yet: the ✕ at the top is the way out.
      expect(find.byTooltip('Cancel'), findsNothing);

      signing
        ..place(1, _page, const Offset(300, 400))
        ..hold(SignatureStamp(testSignature('b', SignatureKind.initials)));
      await tester.pumpAndSettle();
      expect(_chosen(tester, 'Initials'), isTrue);
      await tester.tap(find.byTooltip('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Tap where it goes'), findsNothing);
      expect(_chosen(tester, 'Initials'), isFalse);
      expect(find.text('1 added'), findsOneWidget);
    });

    testWidgets('while saving', (tester) async {
      final signing = await _sign(tester, []);
      signing
        ..hold(SignatureStamp(testSignature()))
        ..place(1, _page, const Offset(300, 400))
        ..setSaving(true);
      // The progress bar never settles.
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Saving the signed copy…'), findsOneWidget);
      expect(find.byType(FloatingDock), findsNothing);
      signing.setSaving(false);
      await tester.pumpAndSettle();
      expect(find.byType(FloatingDock), findsOneWidget);
    });

    testWidgets('one kind only in the list the dock opens', (tester) async {
      await _pump(
        tester,
        signatures: FakeSignatureStore([
          testSignature(),
          testSignature('b', SignatureKind.initials),
        ]),
      );
      StampChoice? result;
      showPickStampSheet(
        _home(tester),
        document: _document,
        kind: SignatureKind.initials,
      ).then((choice) => result = choice);
      await tester.pumpAndSettle();
      expect(find.text('Signature'), findsNothing);
      expect(find.text("Today's date"), findsNothing);
      expect(find.text('Draw another'), findsOneWidget);
      // The sheet's name, then the picture's.
      await tester.tap(find.text('Initials').last);
      await tester.pumpAndSettle();
      expect((result!.stamp! as SignatureStamp).signature.id, 'b');
    });
  });

  group('filling in a form', () {
    testWidgets('counts, undoes and saves', (tester) async {
      final log = <String>[];
      final container = await _fill(tester, log);
      final forms = container.read(formFillingProvider(_document).notifier);
      expect(find.text('Fill in form'), findsOneWidget);
      expect(find.text('0 of 3 filled'), findsOneWidget);
      expect(find.text('Tap a field to fill it in'), findsOneWidget);
      expect(_on(tester, 'Save'), isFalse);

      forms.choose('library', 1);
      await tester.pumpAndSettle();
      expect(find.text('1 of 3 filled'), findsOneWidget);
      expect(find.text('Tap a field to fill it in'), findsNothing);
      await tester.tap(find.text('Save'));
      expect(log, ['save']);
      await tester.tap(find.byTooltip('Undo'));
      await tester.pumpAndSettle();
      expect(find.text('0 of 3 filled'), findsOneWidget);
    });

    testWidgets('Next and Previous go through text fields and lists', (
      tester,
    ) async {
      final sizes = <Size>[];
      final container = await _fill(tester, [], sizes: sizes);
      FormFillingState state() =>
          container.read(formFillingProvider(_document));
      expect(_on(tester, 'Previous'), isFalse);
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      expect(state().typing, 'name');
      expect(find.text('1 of 3'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Sam Carter');

      // A list next: its choices over the dock, which can still be used.
      await tester.tap(find.byTooltip('Next field'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
      expect(find.text('Collect your card from'), findsOneWidget);
      // The blank choice isn't offered.
      expect(find.text('Main Street library'), findsOneWidget);
      expect(find.byIcon(Icons.radio_button_unchecked), findsNWidgets(3));
      final panel = tester.getRect(find.byType(FieldChoicesPanel));
      expect(sizes.last.height, 914 - panel.top);

      // Choosing closes it, and Next goes on from there.
      await tester.tap(find.text('Riverside library'));
      await tester.pumpAndSettle();
      expect(state().values.choices['library'], 2);
      expect(state().typing, isNull);
      expect(find.text('2 of 3 filled'), findsOneWidget);
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      expect(state().typing, 'phone');
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(_on(tester, 'Next'), isFalse);
      await tester.tap(find.text('Previous'));
      await tester.pumpAndSettle();
      expect(state().typing, 'library');
      expect(find.byIcon(Icons.check_circle), findsOneWidget);
    });

    testWidgets('a form with only tick boxes counts those, without stepping', (
      tester,
    ) async {
      await _fill(
        tester,
        [],
        form: formOf([widget('news', PdfFieldKind.checkBox, checked: true)]),
      );
      expect(find.text('1 ticked'), findsOneWidget);
      expect(find.text('Next'), findsNothing);
    });
  });

  testWidgets('typing on the page: Text or Tick, then the text', (
    tester,
  ) async {
    final log = <String>[];
    final signing = await _type(tester, log);
    expect(find.text('Tap where the text goes'), findsOneWidget);
    expect(_chosen(tester, 'Text'), isTrue);
    await tester.tap(find.text('Tick'));
    await tester.pumpAndSettle();
    expect(find.text('Tap a box to tick it'), findsOneWidget);
    signing.put(1, _page, const Offset(300, 400), const TickStamp());
    await tester.pumpAndSettle();
    expect(find.text('Tap a box to tick it'), findsNothing);
    expect(find.text('1 added'), findsOneWidget);
    await tester.tap(find.text('Save'));
    expect(log, ['save']);

    signing.put(1, _page, const Offset(300, 500), TextStamp(''));
    await tester.pumpAndSettle();
    expect(find.byType(FloatingDock), findsNothing);
    await tester.enterText(find.byType(TextField), 'Ada');
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('2 added'), findsOneWidget);
  });

  group('drawing a signature', () {
    Future<DrawnSignature? Function()> open(
      WidgetTester tester, {
      Size screen = _phone,
    }) async {
      await _pump(tester, screen: screen);
      DrawnSignature? result;
      Navigator.of(_home(tester))
          .push(
            MaterialPageRoute<DrawnSignature>(
              builder: (_) =>
                  const DrawSignatureScreen(kind: SignatureKind.initials),
            ),
          )
          .then((drawn) => result = drawn);
      await tester.pumpAndSettle();
      return () => result;
    }

    Future<void> draw(WidgetTester tester) async {
      await tester.drag(find.byType(SignaturePad), const Offset(60, 20));
      await tester.pumpAndSettle();
    }

    testWidgets('starts with the kind asked for; the dock takes it back or '
        'uses it', (tester) async {
      final result = await open(tester);
      expect(find.text('Draw your initials'), findsOneWidget);
      for (final name in ['Undo', 'Clear', 'Use it']) {
        expect(_on(tester, name), isFalse, reason: name);
      }
      await draw(tester);
      await draw(tester);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<SignaturePad>(find.byType(SignaturePad)).strokes,
        hasLength(1),
      );
      await tester.tap(find.bySemanticsLabel('Bold pen'));
      await tester.tap(find.text('Use it'));
      await tester.pumpAndSettle();
      expect(result()!.signature.kind, SignatureKind.initials);
      expect(result()!.signature.width, signaturePens[2]);
      expect(result()!.keep, isTrue);
    });

    testWidgets('sideways everything is on the dock, Keep too', (tester) async {
      final result = await open(tester, screen: const Size(640, 360));
      expect(find.text('Keep it for next time'), findsNothing);
      expect(_chosen(tester, 'Keep'), isTrue);
      await tester.tap(find.text('Keep'));
      await tester.tap(find.bySemanticsLabel('Blue ink'));
      await draw(tester);
      await tester.tap(find.text('Use it'));
      await tester.pumpAndSettle();
      expect(result()!.keep, isFalse);
      expect(result()!.signature.color, signatureInks[1]);
    });
  });

  // The accessibility test shows these bars at the usual width; here they're
  // in every state, narrow and sideways too.
  void place(SigningController signing) => signing
    ..hold(SignatureStamp(testSignature()))
    ..place(1, _page, const Offset(300, 400));
  final states =
      <
        String,
        Future<void> Function(
          WidgetTester, {
          Size screen,
          double textScale,
          String theme,
        })
      >{
        'signing, one to place':
            (tester, {screen = _phone, textScale = 1, theme = 'light'}) async {
              final signing = await _sign(
                tester,
                [],
                screen: screen,
                textScale: textScale,
                theme: theme,
              );
              place(signing);
              signing.hold(SignatureStamp(testSignature()));
            },
        'signing, one placed':
            (tester, {screen = _phone, textScale = 1, theme = 'light'}) async {
              place(
                await _sign(
                  tester,
                  [],
                  screen: screen,
                  textScale: textScale,
                  theme: theme,
                ),
              );
            },
        'filling in':
            (tester, {screen = _phone, textScale = 1, theme = 'light'}) async {
              await _fill(
                tester,
                [],
                screen: screen,
                textScale: textScale,
                theme: theme,
              );
            },
        'filling in, choosing':
            (tester, {screen = _phone, textScale = 1, theme = 'light'}) async {
              final container = await _fill(
                tester,
                [],
                screen: screen,
                textScale: textScale,
                theme: theme,
              );
              container.read(formFillingProvider(_document).notifier)
                ..choose('library', 1)
                ..type('library');
            },
        'filling in, typing':
            (tester, {screen = _phone, textScale = 1, theme = 'light'}) async {
              final container = await _fill(
                tester,
                [],
                screen: screen,
                textScale: textScale,
                theme: theme,
              );
              container
                  .read(formFillingProvider(_document).notifier)
                  .type('name');
            },
        'typing on the page':
            (tester, {screen = _phone, textScale = 1, theme = 'light'}) async {
              await _type(
                tester,
                [],
                screen: screen,
                textScale: textScale,
                theme: theme,
              );
            },
        'typing on the page, text selected':
            (tester, {screen = _phone, textScale = 1, theme = 'light'}) async {
              final signing = await _type(
                tester,
                [],
                screen: screen,
                textScale: textScale,
                theme: theme,
              );
              signing.put(1, _page, const Offset(300, 400), TextStamp('Ada'));
            },
        'drawing a signature':
            (tester, {screen = _phone, textScale = 1, theme = 'light'}) async {
              await _pump(
                tester,
                screen: screen,
                textScale: textScale,
                theme: theme,
              );
              Navigator.of(_home(tester)).push(
                MaterialPageRoute<void>(
                  builder: (_) => const DrawSignatureScreen(),
                ),
              );
            },
      };
  for (final MapEntry(key: name, value: show) in states.entries) {
    group('$name, usable:', () {
      for (final theme in ['light', 'dark']) {
        testWidgets('labels, 48 dp targets, contrast: $theme', (tester) async {
          final semantics = tester.ensureSemantics();
          await show(tester, theme: theme);
          await tester.pumpAndSettle();
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          await expectLater(tester, meetsGuideline(textContrastGuideline));
          semantics.dispose();
        });
      }
      for (final screen in const [Size(320, 640), _phone, Size(914, 411)]) {
        testWidgets('fits at 200% text on ${screen.width.round()} wide', (
          tester,
        ) async {
          await show(tester, screen: screen, textScale: 2);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        });
      }
    });
  }

  testWidgets('saving fits at 200% text', (tester) async {
    final signing = await _sign(
      tester,
      [],
      screen: const Size(320, 640),
      textScale: 2,
    );
    place(signing);
    signing.setSaving(true);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(DockProgress), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
