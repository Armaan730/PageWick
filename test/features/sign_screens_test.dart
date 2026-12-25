import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pagewick/app/theme/app_theme.dart';
import 'package:pagewick/features/sign/draw_signature_screen.dart';
import 'package:pagewick/features/sign/pick_stamp_sheet.dart';
import 'package:pagewick/features/sign/signature.dart';
import 'package:pagewick/features/sign/signature_pad.dart';
import 'package:pagewick/features/sign/signed_sheet.dart';
import 'package:pagewick/features/sign/signing.dart';
import 'package:pagewick/features/sign/signing_bars.dart';
import 'package:pagewick/features/sign/signing_layer.dart';
import 'package:pagewick/features/sign/stamps.dart';

import '../helpers.dart';
import 'sign_test.dart' show formDocument, testSignature;

BuildContext _home(WidgetTester tester) =>
    tester.element(find.byType(Scaffold).first);

ProviderContainer _container(WidgetTester tester) =>
    ProviderScope.containerOf(_home(tester));

void _screen(WidgetTester tester, [Size size = const Size(411, 914)]) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
}

void main() {
  group('the drawing screen', () {
    /// Opens it; the returned function gives what it closed with.
    Future<DrawnSignature? Function()> open(
      WidgetTester tester, {
      Size size = const Size(411, 914),
    }) async {
      _screen(tester, size);
      await pumpApp(tester);
      DrawnSignature? result;
      Navigator.of(_home(tester))
          .push(
            MaterialPageRoute<DrawnSignature>(
              builder: (_) => const DrawSignatureScreen(),
            ),
          )
          .then((drawn) => result = drawn);
      await tester.pumpAndSettle();
      return () => result;
    }

    Future<void> draw(
      WidgetTester tester, [
      Offset from = const Offset(-60, 0),
    ]) async {
      final start = tester.getCenter(find.byType(SignaturePad)) + from;
      final finger = await tester.startGesture(start);
      for (var i = 0; i < 10; i++) {
        await finger.moveBy(const Offset(10, 4));
      }
      await finger.up();
      await tester.pumpAndSettle();
    }

    SignaturePad pad(WidgetTester tester) =>
        tester.widget(find.byType(SignaturePad));

    testWidgets('draw and use it', (tester) async {
      final result = await open(tester);
      expect(find.text('Sign here with your finger'), findsOneWidget);
      // Nothing to use yet.
      await tester.tap(find.text('Use it'));
      await tester.pumpAndSettle();
      expect(find.byType(SignaturePad), findsOneWidget);

      await draw(tester);
      expect(find.text('Sign here with your finger'), findsNothing);
      expect(find.text('Signature ready'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Blue ink'));
      await tester.tap(find.bySemanticsLabel('Bold pen'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Use it'));
      await tester.pumpAndSettle();

      final drawn = result()!;
      expect(drawn.keep, isTrue);
      expect(drawn.signature.kind, SignatureKind.signature);
      expect(drawn.signature.color, signatureInks[1]);
      expect(drawn.signature.width, signaturePens[2]);
      final stroke = drawn.signature.strokes.single;
      expect(stroke.length, 11);
      // Measured from the middle of the pad's line, which is below the
      // pad's own middle.
      expect(stroke.first.dx, closeTo(-60, 0.01));
      expect(stroke.first.dy, lessThan(0));
    });

    testWidgets('undo takes the last stroke, Clear all of them', (
      tester,
    ) async {
      await open(tester);
      await draw(tester);
      await draw(tester, const Offset(-40, -40));
      await draw(tester, const Offset(-20, 10));
      expect(pad(tester).strokes, hasLength(3));
      await tester.tap(find.byTooltip('Undo'));
      await tester.pumpAndSettle();
      expect(pad(tester).strokes, hasLength(2));
      await tester.tap(find.byTooltip('Clear'));
      await tester.pumpAndSettle();
      expect(pad(tester).strokes, isEmpty);
      expect(find.text('Nothing drawn yet'), findsOneWidget);
    });

    testWidgets("drawing doesn't scroll the screen", (tester) async {
      await open(tester, size: const Size(411, 560));
      final before = tester.getTopLeft(find.byType(SignaturePad));
      final finger = await tester.startGesture(before + const Offset(150, 20));
      for (var i = 0; i < 10; i++) {
        await finger.moveBy(const Offset(0, 8));
        await tester.pump();
      }
      await finger.up();
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.byType(SignaturePad)), before);
      expect(find.text('Signature ready'), findsOneWidget);
    });

    testWidgets('initials, not kept', (tester) async {
      final result = await open(tester);
      await tester.tap(find.text('Initials'));
      await tester.pumpAndSettle();
      expect(find.text('Draw your initials'), findsOneWidget);
      await draw(tester);
      await tester.tap(find.text('Keep it for next time'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Use it'));
      await tester.pumpAndSettle();
      expect(result()!.keep, isFalse);
      expect(result()!.signature.kind, SignatureKind.initials);
    });

    testWidgets('Back asks only once something is drawn', (tester) async {
      await open(tester);
      await draw(tester);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Discard this drawing?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.byType(SignaturePad), findsOneWidget);
      await tester.tap(find.byTooltip('Clear'));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(SignaturePad), findsNothing);
    });

    testWidgets('sideways the pad fills the screen, and the drawing stays', (
      tester,
    ) async {
      final result = await open(tester);
      await draw(tester);
      final upright = tester.getSize(find.byType(SignaturePad));
      tester.view.physicalSize = const Size(914, 411);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        tester.getSize(find.byType(SignaturePad)).width,
        greaterThan(upright.width * 2),
      );
      // The tools moved to the bar, and the switch is said in words.
      expect(find.byTooltip('Undo'), findsOneWidget);
      expect(find.text('Kept for next time'), findsOneWidget);
      await draw(tester, const Offset(20, 0));
      await tester.tap(find.text('Use it'));
      await tester.pumpAndSettle();
      expect(result()!.signature.strokes, hasLength(2));
    });

    testWidgets("a second finger doesn't draw", (tester) async {
      await open(tester);
      final middle = tester.getCenter(find.byType(SignaturePad));
      final one = await tester.startGesture(middle, pointer: 21);
      final two = await tester.startGesture(
        middle + const Offset(50, 0),
        pointer: 22,
      );
      await two.moveBy(const Offset(20, 20));
      await one.moveBy(const Offset(-20, 10));
      await two.up();
      await one.up();
      await tester.pumpAndSettle();
      expect(pad(tester).strokes, hasLength(1));
      expect(pad(tester).strokes.single, hasLength(2));
    });
  });

  group('the list of signatures', () {
    final document = formDocument();

    Future<StampChoice? Function()> open(
      WidgetTester tester,
      FakeSignatureStore store, {
      List<Signature> unsaved = const [],
    }) async {
      _screen(tester);
      await pumpApp(tester, signatures: store);
      final container = _container(tester);
      final kept = container.listen(signingProvider(document), (_, _) {});
      addTearDown(kept.close);
      unsaved.forEach(
        container.read(signingProvider(document).notifier).remember,
      );
      StampChoice? result;
      showPickStampSheet(
        _home(tester),
        document: document,
      ).then((choice) => result = choice);
      await tester.pumpAndSettle();
      return () => result;
    }

    testWidgets('a saved signature, the date, or a new one', (tester) async {
      final result = await open(
        tester,
        FakeSignatureStore([
          testSignature('b', SignatureKind.initials),
          testSignature(),
        ]),
      );
      expect(find.text('Draw another'), findsOneWidget);
      // Signatures come before initials.
      expect(
        tester.getTopLeft(find.text('Signature')).dx,
        lessThan(tester.getTopLeft(find.text('Initials')).dx),
      );
      await tester.tap(find.text('Signature'));
      await tester.pumpAndSettle();
      expect((result()!.stamp! as SignatureStamp).signature.id, 'a');
    });

    testWidgets("today's date", (tester) async {
      final result = await open(tester, FakeSignatureStore());
      // There's none, so "another" would be wrong.
      expect(find.text('Draw a signature'), findsOneWidget);
      await tester.tap(find.text("Today's date"));
      await tester.pumpAndSettle();
      final text = (result()!.stamp! as DateStamp).text;
      expect(text, signingDate(DateTime.now(), 'en'));
    });

    testWidgets('a new drawing', (tester) async {
      final result = await open(tester, FakeSignatureStore());
      await tester.tap(find.text('Draw a signature'));
      await tester.pumpAndSettle();
      expect(result(), isNotNull);
      expect(result()!.stamp, isNull);
    });

    testWidgets('hold to delete, after asking', (tester) async {
      final store = FakeSignatureStore([testSignature()]);
      await open(tester, store);
      await tester.longPress(find.text('Signature'));
      await tester.pumpAndSettle();
      expect(find.text('Delete this signature?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(store.saved, hasLength(1));

      await tester.longPress(find.text('Signature'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(store.saved, isEmpty);
      expect(find.text('Signature'), findsNothing);
    });

    testWidgets("one that wasn't kept is there until the PDF is closed", (
      tester,
    ) async {
      final store = FakeSignatureStore();
      await open(tester, store, unsaved: [testSignature()]);
      expect(find.text('Signature'), findsOneWidget);
      expect(store.saved, isEmpty);
      await tester.longPress(find.text('Signature'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(find.text('Signature'), findsNothing);
    });
  });

  group('on the page', () {
    final document = formDocument();
    // The page is shown at half its size, 20 from the left and 100 down.
    const origin = Offset(20, 100);
    const scale = 0.5;
    const page = Size(612, 792);
    late ProviderContainer container;
    late _View view;
    late List<int> removed;

    SigningState state() => container.read(signingProvider(document));
    SigningController signing() =>
        container.read(signingProvider(document).notifier);

    Future<void> pump(WidgetTester tester) async {
      _screen(tester);
      view = _View(origin);
      removed = [];
      await pumpApp(tester);
      container = _container(tester);
      Navigator.of(_home(tester)).push(
        MaterialPageRoute<void>(
          builder: (_) => Scaffold(
            body: SigningLayer(
              document: document,
              view: view,
              onScreen: (placed) =>
                  (view.at + placed.rect.topLeft * scale) &
                  (placed.rect.size * scale),
              pageSize: (_) => page,
              insets: const EdgeInsets.only(top: 80, bottom: 60),
              onRemove: (i) {
                removed.add(i);
                signing().remove(i);
              },
            ),
            bottomNavigationBar: SigningBottomBar(
              document: document,
              onPick: () {},
              onAdd: (_) {},
              onDate: () {},
              onSave: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      signing()
        ..hold(SignatureStamp(testSignature()))
        ..place(1, page, const Offset(300, 400));
      await tester.pumpAndSettle();
    }

    testWidgets('drag to move, following the finger', (tester) async {
      await pump(tester);
      final from = state().placed.single.rect;
      await tester.dragFrom(origin + from.center * scale, const Offset(30, 50));
      await tester.pumpAndSettle();
      final to = state().placed.single.rect;
      expect(to.size, from.size);
      expect(to.left - from.left, closeTo(60, 0.5));
      expect(to.top - from.top, closeTo(100, 0.5));

      // Pushed past the edge it stays on the page, and comes back with the
      // finger rather than at once.
      final finger = await tester.startGesture(origin + to.center * scale);
      await finger.moveBy(const Offset(-400, 0));
      expect(state().placed.single.rect.left, greaterThan(0));
      await finger.moveBy(const Offset(400, 0));
      await finger.up();
      await tester.pumpAndSettle();
      expect(state().placed.single.rect.left, closeTo(to.left, 0.5));
    });

    testWidgets('pull the corner to resize', (tester) async {
      await pump(tester);
      final from = state().placed.single.rect;
      await tester.drag(find.byIcon(Icons.open_in_full), const Offset(40, 12));
      await tester.pumpAndSettle();
      final to = state().placed.single.rect;
      expect(to.topLeft, from.topLeft);
      expect(to.width - from.width, closeTo(80, 3));
      expect(to.size.aspectRatio, closeTo(from.size.aspectRatio, 0.001));
    });

    testWidgets('the cross removes it', (tester) async {
      await pump(tester);
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();
      expect(removed, [0]);
      expect(state().placed, isEmpty);
    });

    testWidgets('the frame follows the pages', (tester) async {
      await pump(tester);
      final before = tester.getCenter(find.byIcon(Icons.close));
      view.at = origin + const Offset(0, -60);
      await tester.pump();
      expect(
        tester.getCenter(find.byIcon(Icons.close)) - before,
        const Offset(0, -60),
      );
    });

    testWidgets('its buttons stay on screen, and apart when it is small', (
      tester,
    ) async {
      await pump(tester);
      signing().moveTo(0, const Rect.fromLTWH(10, 10, 24, 7.2));
      view.at = const Offset(0, 80); // just under the top bar
      await tester.pumpAndSettle();
      final close = tester.getCenter(find.byIcon(Icons.close));
      final corner = tester.getCenter(find.byIcon(Icons.open_in_full));
      expect(close.dx, greaterThanOrEqualTo(14));
      expect(close.dy, greaterThanOrEqualTo(80 + 14));
      // They're 28 across.
      expect((corner - close).dx, greaterThan(36));
    });

    testWidgets('its buttons stay between the bars when it is large, and go '
        'when it is scrolled away', (tester) async {
      await pump(tester);
      signing().moveTo(0, const Rect.fromLTWH(10, 10, 590, 177));
      view.at = const Offset(-50, -20); // its top is under the top bar
      await tester.pumpAndSettle();
      expect(tester.getCenter(find.byIcon(Icons.close)), const Offset(14, 94));
      expect(
        tester.getCenter(find.byIcon(Icons.open_in_full)).dx,
        lessThanOrEqualTo(411 - 14),
      );
      view.at = const Offset(0, -300);
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.close), findsNothing);
      expect(find.byIcon(Icons.open_in_full), findsNothing);
      expect(state().selected, 0); // still there when scrolled back
    });

    testWidgets('TalkBack moves and resizes with actions', (tester) async {
      final semantics = tester.ensureSemantics();
      await pump(tester);
      final from = state().placed.single.rect;
      Future<void> act(String label) async {
        tester.semantics.customAction(
          find.semantics.byLabel('Signature on page 1'),
          CustomSemanticsAction(label: label),
        );
        await tester.pumpAndSettle();
      }

      await act('Move down');
      expect(state().placed.single.rect.top, greaterThan(from.top));
      await act('Larger');
      expect(state().placed.single.rect.width, greaterThan(from.width));
      semantics.dispose();
    });

    testWidgets('the bar says what to do next', (tester) async {
      await pump(tester);
      expect(find.text('Drag to move it'), findsOneWidget);
      signing().select(null);
      await tester.pumpAndSettle();
      expect(find.text('1 added'), findsOneWidget);
      expect(find.text('Tap one to change it'), findsOneWidget);
      signing().hold(DateStamp('20 December 2026'));
      await tester.pumpAndSettle();
      expect(find.text('Tap where it goes'), findsOneWidget);
      expect(find.text('Save'), findsNothing);
      signing()
        ..letGo()
        ..setSaving(true);
      // The progress bar never settles.
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Saving the signed copy…'), findsOneWidget);
      signing().setSaving(false);
      await tester.pumpAndSettle();
      expect(find.text('Save'), findsOneWidget);
    });
  });

  // The contrast check in accessibility_test can't see these: TalkBack reads
  // them as one label.
  for (final style in ['blotter', 'material']) {
    testWidgets('the bars\' text is in the bars\' own colour ($style)', (
      tester,
    ) async {
      _screen(tester);
      await pumpApp(
        tester,
        prefsValues: {'onboardingDone': true, 'appStyle': style},
      );
      Navigator.of(_home(tester)).push(
        MaterialPageRoute<void>(
          builder: (_) => Scaffold(
            appBar: PreferredSize(
              preferredSize: const Size.fromHeight(kToolbarHeight),
              child: SigningTopBar(displayName: 'Form.pdf', onClose: () {}),
            ),
            bottomNavigationBar: SigningBottomBar(
              document: formDocument(),
              onPick: () {},
              onAdd: (_) {},
              onDate: () {},
              onSave: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final text in [
        'Sign',
        'Form.pdf',
        '0 added',
        'Tap one to change it',
      ]) {
        final found = find.text(text);
        final onBar = PageWickDecor.of(tester.element(found)).onBar;
        final shown = tester.renderObject<RenderParagraph>(
          find.descendant(of: found, matching: find.byType(RichText)),
        );
        expect(shown.text.style!.color, onBar, reason: text);
      }
    });
  }

  testWidgets('the saved sheet shares, then opens', (tester) async {
    _screen(tester);
    await pumpApp(tester);
    var shared = 0;
    bool? open;
    showSignedSheet(
      _home(tester),
      document: formDocument(),
      name: 'Form (signed).pdf',
      placed: [
        PlacedStamp(
          page: 2,
          stamp: SignatureStamp(testSignature()),
          rect: const Rect.fromLTWH(100, 100, 100, 30),
        ),
      ],
      onShare: () => shared++,
    ).then((result) => open = result);
    await tester.pumpAndSettle();
    expect(find.text('Signed copy saved'), findsOneWidget);
    expect(find.text('Form (signed).pdf'), findsOneWidget);
    await tester.tap(find.text('Share'));
    await tester.pumpAndSettle();
    expect((shared, open), (1, null));
    await tester.tap(find.byType(OutlinedButton));
    await tester.pumpAndSettle();
    expect(open, isTrue);
  });
}

/// Where the page is on screen.
class _View extends ChangeNotifier {
  _View(this._at);

  Offset _at;
  Offset get at => _at;
  set at(Offset at) {
    _at = at;
    notifyListeners();
  }
}
