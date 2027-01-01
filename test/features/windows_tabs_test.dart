import 'dart:async';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pagewick/app/windows_icons.dart';
import 'package:pagewick/core/pdf/pdf_service.dart';
import 'package:pagewick/core/platform/document_source.dart';
import 'package:pagewick/core/storage/settings_store.dart';
import 'package:pagewick/features/annotations/annotations_repository.dart';
import 'package:pagewick/features/combine/combine_screen.dart';
import 'package:pagewick/features/earlier_versions/earlier_versions_screen.dart';
import 'package:pagewick/features/library/library_window.dart';
import 'package:pagewick/features/ocr/ocr_repository.dart';
import 'package:pagewick/features/organise/organise_pages_screen.dart';
import 'package:pagewick/features/reader/reader_controller.dart';
import 'package:pagewick/features/reader/reader_screen.dart';
import 'package:pagewick/features/sign/signing.dart';
import 'package:pagewick/features/sign/stamps.dart';
import 'package:pagewick/features/tabs/pdf_tabs.dart';
import 'package:pagewick/features/tabs/tabs_window.dart';
import 'package:pagewick/features/tabs/title_bar.dart';
import 'package:path/path.dart' as p;
import 'package:pdfrx/pdfrx.dart';

import '../helpers.dart';

/// The Windows app's tabs, with real PDFs and PDFium. On this PC and in CI
/// only: the sample files aren't on a device.
void main() {
  final windows = TargetPlatformVariant.only(TargetPlatform.windows);
  final guide = File('test_assets/field-guide-120.pdf').absolute.path;
  final form = File('test_assets/form.pdf').absolute.path;
  final damaged = File('test_assets/damaged.pdf').absolute.path;
  final away = File(guide).existsSync() ? null : 'needs the sample files';

  late ProviderContainer container;
  late FakeDocumentSource source;

  /// Whether the screen is kept on: only ever changed to the other.
  var awake = false;

  PdfTabs tabs() => container.read(pdfTabsProvider.notifier);
  OpenTabs state() => container.read(pdfTabsProvider);

  /// Gives PDFium and the files, which work outside the test's clock, time
  /// to answer.
  Future<void> settle(WidgetTester tester, [int rounds = 8]) async {
    for (var i = 0; i < rounds; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 15)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> start(
    WidgetTester tester, {
    Size window = const Size(1280, 720),
    double textScale = 1,
    Map<String, Object> prefs = const {},
    bool settles = true,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = window;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    // Keeping the screen on is the system's work.
    awake = false;
    tester.binding.defaultBinaryMessenger.setMockMessageHandler(
      'dev.flutter.pigeon.wakelock_plus_platform_interface.'
      'WakelockPlusApi.toggle',
      (_) async {
        awake = !awake;
        return const StandardMessageCodec().encodeMessage(<Object?>[null]);
      },
    );
    await tester.runAsync(pdfrxInitialize);
    source = FakeDocumentSource()
      ..roots = const [StorageRoot('/pc/Books', StorageKind.folder)];
    await pumpApp(
      tester,
      source: source,
      pdf: PdfrxPdfService(),
      startOnFolders: false,
      settle: settles,
      prefsValues: {'onboardingDone': true, ...prefs},
      overrides: [
        // drift's live queries never close on the test clock.
        annotationsProvider.overrideWith((ref, hash) => Stream.value(const [])),
        recognisedPageCountProvider.overrideWith((_, _) => Stream.value(0)),
        recognisedTextCountProvider.overrideWith((_, _) => Stream.value(0)),
        hasEarlierVersionsProvider.overrideWith((_, _) async => false),
      ],
    );
    container = ProviderScope.containerOf(
      tester.element(find.byType(LibraryWindow, skipOffstage: false)),
    );
  }

  Future<void> open(WidgetTester tester, String path) async {
    tabs().open(path);
    await tester.pump();
    for (var i = 0; i < 20 && state().pdfs.last.reader == null; i++) {
      await settle(tester, 2);
    }
    await settle(tester);
  }

  /// Closes every tab, which stops the readers' timers.
  Future<void> end(WidgetTester tester) async {
    for (final tab in state().pdfs) {
      tabs().remove(tab);
    }
    await settle(tester);
  }

  Finder inStrip(Finder what) =>
      find.descendant(of: find.byType(TabStrip), matching: what);
  Finder tab(String name) => inStrip(find.text(name));

  Future<void> press(
    WidgetTester tester,
    LogicalKeyboardKey key, {
    bool shift = false,
  }) async {
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    if (shift) await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(key);
    if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await settle(tester);
  }

  /// The window tells the app something, or asks.
  Future<Object?> fromWindow(
    WidgetTester tester,
    String method, [
    Object? arguments,
  ]) async {
    const codec = StandardMethodCodec();
    final answer = await tester.binding.defaultBinaryMessenger
        .handlePlatformMessage(
          'pagewick/window',
          codec.encodeMethodCall(MethodCall(method, arguments)),
          (_) {},
        );
    return codec.decodeEnvelope(answer!);
  }

  /// What the window's ✕ does, and whether the window may close.
  Future<bool> askToClose(WidgetTester tester) async =>
      await fromWindow(tester, 'mayClose') as bool;

  Finder windowButton(String name) => find.byWidgetPredicate(
    (widget) => widget is Semantics && widget.properties.label == name,
  );

  /// What the app tells the window.
  List<MethodCall> toWindow(WidgetTester tester) {
    final calls = <MethodCall>[];
    const channel = MethodChannel('pagewick/window');
    final messenger = tester.binding.defaultBinaryMessenger
      ..setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return null;
      });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    return calls;
  }

  testWidgets(
    'each PDF stays as it was behind another',
    (tester) async {
      await start(tester);
      await open(tester, guide);
      expect(find.byType(ReaderScreen), findsOneWidget);
      expect(find.byType(LibraryWindow), findsNothing);
      expect(awake, isTrue);
      final document = state().pdfs.single.reader!.document;
      container.read(readerProvider(document).notifier).setSearchOpen(true);
      await settle(tester);
      await tester.enterText(find.byType(TextField).last, 'owl');
      await open(tester, form);
      expect(find.text('owl'), findsNothing);
      expect(find.byType(ReaderScreen), findsOneWidget);
      expect(find.byType(ReaderScreen, skipOffstage: false), findsNWidgets(2));
      await tester.tap(tab('field-guide-120'));
      await settle(tester);
      expect(find.text('owl'), findsOneWidget);
      await tester.tap(tab('Library'));
      await settle(tester);
      expect(find.byType(LibraryWindow), findsOneWidget);
      expect(awake, isFalse);
      await end(tester);
    },
    variant: windows,
    skip: away != null,
  );

  testWidgets(
    'keys switch and close them, wherever the keyboard was',
    (tester) async {
      await start(tester);
      await open(tester, guide);
      await open(tester, form);
      final (first, second) = (state().pdfs.first, state().pdfs.last);
      await press(tester, LogicalKeyboardKey.tab);
      expect(state().front, state().library);
      await press(tester, LogicalKeyboardKey.tab);
      expect(state().front, first);
      // The keys are the reader's again.
      await press(tester, LogicalKeyboardKey.keyF);
      final document = first.reader!.document;
      expect(container.read(readerProvider(document)).searchOpen, isTrue);
      await press(tester, LogicalKeyboardKey.tab, shift: true);
      await press(tester, LogicalKeyboardKey.tab, shift: true);
      expect(state().front, second);
      await press(tester, LogicalKeyboardKey.keyW);
      expect(state().pdfs, [first]);
      expect(state().front, state().library);
      // The library has no way to be closed.
      await press(tester, LogicalKeyboardKey.keyW);
      expect(state().pdfs, [first]);
      source.chosenPdf = form;
      await press(tester, LogicalKeyboardKey.keyO);
      expect(state().pdfs, hasLength(2));
      await settle(tester);
      await end(tester);
    },
    variant: windows,
    skip: away != null,
  );

  testWidgets(
    'the cross, the middle button and + work',
    (tester) async {
      await start(tester);
      source.chosenPdf = guide;
      await tester.tap(find.byTooltip('Open a PDF (Ctrl+O)'));
      await settle(tester, 20);
      await open(tester, form);
      expect(state().pdfs, hasLength(2));
      await tester.tap(
        tab('field-guide-120'),
        buttons: kMiddleMouseButton,
        kind: PointerDeviceKind.mouse,
      );
      await settle(tester);
      expect(tab('field-guide-120'), findsNothing);
      await tester.tap(find.byTooltip('Close (Ctrl+W)'));
      await settle(tester);
      expect(state().pdfs, isEmpty);
      expect(find.byType(LibraryWindow), findsOneWidget);
    },
    variant: windows,
    skip: away != null,
  );

  testWidgets(
    'a tool covers its own tab alone',
    (tester) async {
      await start(tester);
      await open(tester, guide);
      tabs().open(guide, startWith: ReaderStart.organise);
      await settle(tester, 12);
      expect(find.byType(OrganisePagesScreen), findsOneWidget);
      expect(tab('field-guide-120'), findsOneWidget);
      await tester.tap(tab('Library'));
      await settle(tester);
      expect(find.byType(OrganisePagesScreen), findsNothing);
      // Not a second one over it.
      tabs().open(guide, startWith: ReaderStart.organise);
      await settle(tester);
      expect(find.byType(OrganisePagesScreen), findsOneWidget);
      // Nothing was changed in it, so it closes with its tab.
      await tester.tap(find.byTooltip('Close (Ctrl+W)'));
      await settle(tester, 12);
      expect(state().pdfs, isEmpty);
      expect(find.byType(OrganisePagesScreen), findsNothing);
    },
    variant: windows,
    skip: away != null,
  );

  testWidgets(
    "a password that isn't given closes the tab again",
    (tester) async {
      await start(tester);
      await open(tester, guide);
      tabs().open(File('test_assets/locked-xpdf123.pdf').absolute.path);
      await settle(tester, 20);
      expect(state().pdfs, hasLength(2));
      await tester.tap(find.text('Cancel'));
      await settle(tester);
      expect(state().front, state().pdfs.single);
      expect(find.byType(ReaderScreen), findsOneWidget);
      await end(tester);
    },
    variant: windows,
    skip: away != null,
  );

  testWidgets(
    'signatures that were placed are asked about',
    (tester) async {
      await start(tester);
      await open(tester, form);
      await open(tester, guide);
      final document = state().pdfs.first.reader!.document;
      final signing = container.read(signingProvider(document).notifier);
      signing.startTyping();
      signing.put(
        1,
        const Size(595, 842),
        const Offset(200, 200),
        const TickStamp(),
      );
      await settle(tester);

      Future<bool> quit() async {
        bool? answer;
        askToClose(tester).then((value) => answer = value);
        await settle(tester);
        if (answer != null) return answer!;
        await tester.tap(find.text('Keep filling in'));
        await settle(tester);
        return answer!;
      }

      // Its tab comes in front to ask, and the window stays.
      expect(await quit(), false);
      expect(state().front, state().pdfs.first);
      expect(container.read(signingProvider(document)).placed, hasLength(1));

      await tester.tap(find.byTooltip('Close (Ctrl+W)').first);
      await settle(tester);
      expect(find.byType(AlertDialog), findsOneWidget);
      await tester.tap(find.text('Discard'));
      await settle(tester);
      expect(state().pdfs, hasLength(1));
      expect(await quit(), true);
      await end(tester);
    },
    variant: windows,
    skip: away != null,
  );

  testWidgets(
    'a screen over the library is asked about before quitting',
    (tester) async {
      await start(tester);
      state().library.navigator.currentState!.push(
        MaterialPageRoute<void>(
          builder: (_) => CombineScreen(paths: [guide, form]),
        ),
      );
      await settle(tester, 20);
      // One taken out: that would be lost.
      await tester.tap(find.byTooltip('Remove field-guide-120'));
      await settle(tester);
      await open(tester, guide);
      final answers = <bool>[];
      askToClose(tester).then(answers.add);
      await settle(tester);
      expect(find.byType(CombineScreen), findsOneWidget);
      await tester.tap(find.text('Discard'));
      await settle(tester, 12);
      expect(answers, [true]);
      expect(state().front, isA<PdfTab>());
      await end(tester);
    },
    variant: windows,
    skip: away != null,
  );

  testWidgets(
    'the tabs come back, and only the one in front is read',
    (tester) async {
      await start(
        tester,
        settles: false,
        prefs: {
          'openTabs': [guide, damaged],
          'frontTab': 1,
        },
      );
      await settle(tester, 20);
      expect(tab('field-guide-120'), findsOneWidget);
      expect(find.text("Can't open this file"), findsOneWidget);
      expect(state().pdfs.first.navigator.currentState, isNull);
      await tester.tap(tab('field-guide-120'));
      await settle(tester, 20);
      expect(find.byType(ReaderScreen), findsOneWidget);
      await end(tester);
    },
    variant: windows,
    skip: away != null,
  );

  testWidgets(
    'a PDF opened from Explorer gets a tab, after those that come back',
    skip: away != null,
    (tester) async {
      await start(
        tester,
        prefs: {
          'openTabs': [guide],
          'frontTab': -1,
        },
      );
      Future<void> fromExplorer(String path) async {
        source
          ..resolvedPath = path
          ..incoming.add(IncomingFile(uri: Uri.file(path).toString()));
        await settle(tester);
      }

      await fromExplorer(form);
      expect([for (final tab in state().pdfs) tab.path], [guide, form]);
      expect(state().front, state().pdfs.last);
      // One that's open already is shown.
      await fromExplorer(guide);
      expect(state().pdfs, hasLength(2));
      expect(state().front, state().pdfs.first);
      await end(tester);
    },
    variant: windows,
  );

  testWidgets("a tab's menu closes it, or the others", skip: away != null, (
    tester,
  ) async {
    await start(tester);
    Future<void> choose(String of, String what) async {
      await tester.tap(tab(of), buttons: kSecondaryButton);
      await settle(tester, 2);
      await tester.tap(find.widgetWithText(MenuItemButton, what));
      await settle(tester);
    }

    await open(tester, guide);
    await tester.tap(tab('field-guide-120'), buttons: kSecondaryButton);
    await settle(tester, 2);
    expect(find.text('Close other tabs'), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester, 2);
    await open(tester, form);
    await open(tester, damaged);
    await choose('field-guide-120', 'Close other tabs');
    expect(p.equals(state().pdfs.single.path, guide), isTrue);
    expect(state().front, state().pdfs.single);
    await open(tester, form);
    // Not the one in front.
    await choose('field-guide-120', 'Close');
    expect(p.equals(state().pdfs.single.path, form), isTrue);
    await end(tester);
  }, variant: windows);

  testWidgets(
    'Escape, Alt+Left and the Back button close a screen over a tab',
    skip: away != null,
    (tester) async {
      await start(tester);
      Future<void> combine() async {
        await tester.tap(find.text('Combine PDFs'));
        await settle(tester);
        expect(find.byType(CombineScreen), findsOneWidget);
      }

      Future<void> escape() async {
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await settle(tester);
      }

      // Its first screen stays.
      await escape();
      await combine();
      await escape();
      expect(find.byType(CombineScreen), findsNothing);
      await combine();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
      await settle(tester);
      expect(find.byType(CombineScreen), findsNothing);
      await combine();
      await tester.tapAt(const Offset(600, 400), buttons: kBackMouseButton);
      await settle(tester);
      expect(find.byType(CombineScreen), findsNothing);
      expect(find.byType(LibraryWindow), findsOneWidget);

      // One with something to lose asks first, and Escape is No there.
      await open(tester, guide);
      final reader = tester.element(find.byType(ReaderScreen));
      unawaited(
        Navigator.of(reader)
            .push(MaterialPageRoute<void>(builder: (_) => const _Unsaved())),
      );
      await settle(tester);
      await escape();
      expect(find.text('Discard?'), findsOneWidget);
      await escape();
      expect(find.text('Discard?'), findsNothing);
      expect(find.byType(_Unsaved), findsOneWidget);
      await end(tester);
    },
    variant: windows,
  );

  testWidgets('no tabs during the welcome', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 720);
    addTearDown(tester.view.reset);
    await pumpApp(
      tester,
      source: FakeDocumentSource(access: false),
      startOnFolders: false,
      prefsValues: const {},
    );
    expect(find.text('Choose a folder'), findsOneWidget);
    expect(find.byType(TabStrip), findsNothing);
    // The window can still be closed.
    expect(
      find.descendant(
        of: find.byType(TitleBar),
        matching: find.text('PageWick'),
      ),
      findsOneWidget,
    );
    expect(windowButton('Close the window'), findsOneWidget);
  }, variant: windows);

  testWidgets('the window is told where the tabs end', (tester) async {
    final calls = toWindow(tester);
    await start(tester, settles: false);
    await settle(tester);
    List<int> last() => calls.last.arguments as List<int>;
    final plus = find.byTooltip('Open a PDF (Ctrl+O)');
    expect(calls.single.method, 'layout');
    expect(last(), [40, tester.getRect(plus).right.ceil(), 46]);
    final before = last()[1];
    for (var i = 1; i <= 12; i++) {
      tabs().open('/pc/none $i.pdf');
    }
    await settle(tester);
    expect(last()[1], greaterThan(before));
    expect(last()[1], tester.getRect(plus).right.ceil());
    // Each tab reaches what's under it.
    final bar = tester.getRect(find.byType(TitleBar));
    for (final name in ['Library', 'none 12']) {
      final whole = find.ancestor(
        of: tab(name),
        matching: find.byType(InkWell),
      );
      expect(tester.getRect(whole).bottom, bar.bottom);
    }
    // There's always some left to move the window by.
    expect(last()[1], lessThanOrEqualTo(1280 - 3 * 46 - 48));
    // The screen's pixels, and larger text.
    tester.view.devicePixelRatio = 2;
    tester.platformDispatcher.textScaleFactorTestValue = 1.25;
    await settle(tester);
    expect(last(), [100, (tester.getRect(plus).right * 2).ceil(), 92]);
    await end(tester);
  }, variant: windows);

  testWidgets("the window's buttons", (tester) async {
    final calls = toWindow(tester);
    await start(tester, settles: false);
    await settle(tester);
    Color back(String name) => tester
        .widget<ColoredBox>(
          find
              .descendant(
                of: windowButton(name),
                matching: find.byType(ColoredBox),
              )
              .first,
        )
        .color;
    expect(windowButton('Restore'), findsNothing);
    expect(back('Maximise').a, 0);
    // Maximised, with the mouse on the middle one.
    await fromWindow(tester, 'state', [true, 1, -1]);
    await tester.pump();
    expect(windowButton('Maximise'), findsNothing);
    expect(back('Restore').a, greaterThan(0));
    await fromWindow(tester, 'state', [true, 2, -1]);
    await tester.pump();
    expect(back('Restore').a, 0);
    expect(back('Close the window'), const Color(0xFFC42B1C));
    // As a screen reader does it.
    calls.clear();
    for (final name in ['Minimise', 'Restore', 'Close the window']) {
      await tester.tap(windowButton(name));
    }
    expect([for (final call in calls) call.method], everyElement('press'));
    expect([for (final call in calls) call.arguments], [0, 1, 2]);
  }, variant: windows);

  testWidgets('many tabs scroll, with the one in front in sight', (
    tester,
  ) async {
    await start(
      tester,
      window: const Size(700, 600),
      textScale: 1.5,
      settles: false,
      prefs: {
        'openTabs': [for (var i = 1; i <= 12; i++) '/pc/none $i.pdf'],
        'frontTab': 11,
      },
    );
    await settle(tester);
    Rect strip() => tester.getRect(find.byType(TabStrip));
    bool inSight(String name) {
      final place = tester.getRect(tab(name));
      return place.left >= strip().left && place.right <= strip().right - 40;
    }

    expect(inSight('none 12'), isTrue);
    expect(inSight('none 1'), isFalse);
    final pointer = TestPointer(9, PointerDeviceKind.mouse)
      ..hover(tester.getCenter(tab('none 12')));
    await tester.sendEventToBinding(pointer.scroll(const Offset(0, -3000)));
    await tester.pump();
    expect(inSight('none 1'), isTrue);
    // Back in sight in another window size.
    tester.view.physicalSize = const Size(660, 600);
    await settle(tester);
    expect(inSight('none 12'), isTrue);
    // The library's shows its icon alone, always there.
    expect(inStrip(find.byIcon(WindowsIcons.home)), findsOneWidget);
    expect(container.read(settingsStoreProvider).frontTab, 11);
  }, variant: windows);
}

/// A screen that asks before it closes, as the page tools do.
class _Unsaved extends StatelessWidget {
  const _Unsaved();

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) => showDialog<void>(
      context: context,
      builder: (_) => const AlertDialog(title: Text('Discard?')),
    ),
    child: const Scaffold(body: Text('Unsaved')),
  );
}
