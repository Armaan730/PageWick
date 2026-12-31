import 'dart:async';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pagewick/app/parts/floating_panel.dart';
import 'package:pagewick/core/pdf/pdf_service.dart';
import 'package:pagewick/core/platform/print_job.dart';
import 'package:pagewick/features/annotations/annotations_repository.dart';
import 'package:pagewick/features/earlier_versions/earlier_versions_screen.dart';
import 'package:pagewick/features/ocr/ocr_repository.dart';
import 'package:pagewick/features/opening/open_document.dart';
import 'package:pagewick/features/reader/printing_dialog.dart';
import 'package:pagewick/features/reader/reader_controller.dart';
import 'package:pagewick/features/reader/reader_screen.dart';
import 'package:pagewick/features/reader/selection_menu.dart';
import 'package:pagewick/features/reader/windows_scroll_bar.dart';
import 'package:pagewick/features/reader/windows_toolbar.dart';
import 'package:pagewick/features/settings/reading_defaults_provider.dart';
import 'package:pdfrx/pdfrx.dart';

import '../helpers.dart';

/// The whole Windows reader with a real PDF and PDFium: what the wheel, the
/// keys and the toolbar do to the pages. On this PC and in CI only: the
/// sample files aren't on a device.
void main() {
  final windows = TargetPlatformVariant.only(TargetPlatform.windows);
  final sample = File('test_assets/field-guide-120.pdf');
  final away = sample.existsSync() ? null : 'needs the sample files';

  /// Gives PDFium, which works outside the test's clock, time to answer.
  Future<void> settle(WidgetTester tester, [int rounds = 6]) async {
    for (var i = 0; i < rounds; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 15)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  late OpenedDocument document;
  late ProviderContainer container;

  ReaderState state() => container.read(readerProvider(document));

  Future<PdfViewerController> open(
    WidgetTester tester, {
    Size window = const Size(1280, 720),
    FakeDocumentSource? source,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = window;
    addTearDown(tester.view.reset);
    // Keeping the screen on is the system's work.
    tester.binding.defaultBinaryMessenger.setMockMessageHandler(
      'dev.flutter.pigeon.wakelock_plus_platform_interface.'
      'WakelockPlusApi.toggle',
      (_) async => const StandardMessageCodec().encodeMessage(<Object?>[null]),
    );
    final pdf = (await tester.runAsync(() async {
      await pdfrxInitialize();
      return PdfrxPdfService().open(sample.path, () async => null);
    }))!;
    document = OpenedDocument(
      hash: 'guide',
      path: sample.path,
      displayName: 'field-guide-120.pdf',
      pdf: pdf,
    );
    await pumpApp(
      tester,
      startOnFolders: false,
      source: source,
      prefsValues: {'onboardingDone': true},
      overrides: [
        // drift's live queries never close on the test clock.
        annotationsProvider.overrideWith((ref, hash) => Stream.value(const [])),
        recognisedPageCountProvider.overrideWith((_, _) => Stream.value(0)),
        recognisedTextCountProvider.overrideWith((_, _) => Stream.value(0)),
        hasEarlierVersionsProvider.overrideWith((_, _) async => false),
      ],
    );
    final context = tester.element(find.byType(Scaffold).first);
    container = ProviderScope.containerOf(context, listen: false);
    unawaited(
      // Not over the library's tab, where Escape would close it: in the app
      // a reader is the first screen of a tab of its own.
      Navigator.of(context, rootNavigator: true).push(
        MaterialPageRoute<void>(
          builder: (_) => ReaderScreen(document: document),
        ),
      ),
    );
    await tester.pump();
    await settle(tester, 12);
    final viewer = tester.widget<PdfViewer>(find.byType(PdfViewer));
    expect(viewer.controller!.isReady, isTrue);
    return viewer.controller!;
  }

  /// Closes the reader, which stops its timers.
  Future<void> close(WidgetTester tester) async {
    Navigator.of(tester.element(find.byType(ReaderScreen))).pop();
    await settle(tester, 10);
    expect(find.byType(ReaderScreen), findsNothing);
  }

  Future<void> press(
    WidgetTester tester,
    LogicalKeyboardKey key, {
    LogicalKeyboardKey? holding,
  }) async {
    if (holding != null) await tester.sendKeyDownEvent(holding);
    await tester.sendKeyEvent(key);
    if (holding != null) await tester.sendKeyUpEvent(holding);
    await settle(tester);
  }

  void wheel(WidgetTester tester, double by) {
    final pointer = TestPointer(9, PointerDeviceKind.mouse)
      ..hover(tester.getCenter(find.byType(PdfViewer)));
    tester.binding.handlePointerEvent(pointer.scroll(Offset(0, by)));
  }

  testWidgets(
    'the wheel and the keys scroll',
    (tester) async {
      final viewer = await open(tester);
      double top() => viewer.visibleRect.top * viewer.currentZoom;
      final start = top();
      wheel(tester, 100);
      await settle(tester, 12);
      expect(top() - start, closeTo(100, 1));

      // The pages have the focus from the start.
      var before = top();
      await press(tester, LogicalKeyboardKey.arrowDown);
      expect(top(), greaterThan(before));
      before = top();
      await press(tester, LogicalKeyboardKey.pageDown);
      expect(top() - before, closeTo(viewer.viewSize.height * 0.9, 1));
      await press(
        tester,
        LogicalKeyboardKey.space,
        holding: LogicalKeyboardKey.shiftLeft,
      );
      expect(top(), closeTo(before, 1));

      await press(tester, LogicalKeyboardKey.end);
      expect(state().pageNumber, 120);
      await press(tester, LogicalKeyboardKey.home);
      expect(state().pageNumber, 1);
      // Alt+Left goes back through both jumps.
      await press(
        tester,
        LogicalKeyboardKey.arrowLeft,
        holding: LogicalKeyboardKey.altLeft,
      );
      expect(state().pageNumber, 120);
      // As the mouse's own Back button does.
      await tester.tap(find.byType(PdfViewer), buttons: kBackMouseButton);
      await settle(tester);
      expect(state().pageNumber, 1);
      await close(tester);
    },
    variant: windows,
    skip: away != null,
  );

  testWidgets(
    'the wheel scrolls while drawing too',
    (tester) async {
      final viewer = await open(tester);
      await tester.tap(find.text('Draw'));
      await settle(tester);
      final before = viewer.visibleRect.top;
      wheel(tester, 100);
      await settle(tester, 12);
      expect(viewer.visibleRect.top, greaterThan(before));
      await press(tester, LogicalKeyboardKey.escape);
      expect(state().drawing, isFalse);
      await close(tester);
    },
    variant: windows,
    skip: away != null,
  );

  testWidgets(
    'zoom is in percent of the paper, and jumps keep it',
    (tester) async {
      final viewer = await open(tester);
      final bar = find.byType(WindowsToolbar);
      Finder shows(String text) =>
          find.descendant(of: bar, matching: find.text(text));
      // As large as on paper when there's room for that.
      expect(shows('100%'), findsOneWidget);
      expect(viewer.currentZoom, closeTo(96 / 72, 0.001));

      await tester.tap(find.byTooltip('Zoom out'));
      await settle(tester);
      expect(shows('90%'), findsOneWidget);
      await tester.tap(find.byTooltip('Fit width'));
      await settle(tester);
      expect(viewer.visibleRect.width, closeTo(595 + 16, 2));
      await tester.tap(find.byTooltip('Fit page'));
      await settle(tester);
      expect(viewer.visibleRect.height, greaterThan(841));
      expect(find.byTooltip('Fit width'), findsOneWidget);

      // Ctrl and + or 0.
      await press(
        tester,
        LogicalKeyboardKey.digit0,
        holding: LogicalKeyboardKey.controlLeft,
      );
      expect(shows('100%'), findsOneWidget);
      await press(
        tester,
        LogicalKeyboardKey.equal,
        holding: LogicalKeyboardKey.controlLeft,
      );
      expect(shows('110%'), findsOneWidget);

      await tester.tap(find.text('Part 2: Practice'));
      await settle(tester);
      expect(state().pageNumber, 42);
      expect(shows('110%'), findsOneWidget);
      final page = viewer.layout.pageLayouts[41];
      expect(viewer.visibleRect.top, closeTo(page.top, 20));
      expect(viewer.visibleRect.center.dx, closeTo(page.center.dx, 1));
      await close(tester);
    },
    variant: windows,
    skip: away != null,
  );

  testWidgets(
    'opening a list keeps the pages fitted, at the same place',
    (tester) async {
      final viewer = await open(tester);
      await tester.tap(find.byTooltip('Fit width'));
      await settle(tester);
      await press(tester, LogicalKeyboardKey.pageDown);
      final top = viewer.visibleRect.top;
      final width = viewer.viewSize.width;
      await tester.tap(find.byTooltip('Annotations'));
      await settle(tester, 10);
      expect(viewer.viewSize.width, lessThan(width));
      expect(find.byTooltip('Fit page'), findsOneWidget);
      expect(viewer.visibleRect.top, closeTo(top, 30));
      await close(tester);
    },
    variant: windows,
    skip: away != null,
  );

  testWidgets(
    'the scroll bar moves through the PDF',
    (tester) async {
      final viewer = await open(tester);
      final bar = tester.getRect(find.byType(WindowsScrollBar));
      final mouse = await tester.startGesture(
        bar.topCenter.translate(0, 10),
        kind: PointerDeviceKind.mouse,
      );
      await mouse.moveTo(bar.center.translate(0, -6));
      await settle(tester);
      expect(state().pageNumber, inInclusiveRange(55, 65));
      await mouse.up();
      final top = viewer.visibleRect.top;
      await tester.tapAt(bar.bottomCenter.translate(0, -4));
      await settle(tester);
      expect(
        viewer.visibleRect.top - top,
        closeTo(viewer.visibleRect.height * 0.9, 1),
      );
      await close(tester);
    },
    variant: windows,
    skip: away != null,
  );

  testWidgets(
    'Ctrl+F finds, Enter goes on, Escape closes',
    (tester) async {
      await open(tester);
      await press(
        tester,
        LogicalKeyboardKey.keyF,
        holding: LogicalKeyboardKey.controlLeft,
      );
      final box = find.descendant(
        of: find.byWidgetPredicate((w) => w.runtimeType == TextField),
        matching: find.byType(EditableText),
      );
      await tester.enterText(box.last, 'Chapter page 4');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      // Page 4, and 40 to 49.
      final all = find.text('1 of 11');
      for (var i = 0; i < 60 && all.evaluate().isEmpty; i++) {
        await settle(tester);
      }
      expect(all, findsOneWidget);
      expect(state().pageNumber, 4);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await settle(tester);
      expect(find.text('2 of 11'), findsOneWidget);
      expect(state().pageNumber, 40);
      await tester.tap(find.text('Page 44'));
      await settle(tester);
      expect(state().pageNumber, 44);
      await press(tester, LogicalKeyboardKey.escape);
      expect(state().searchOpen, isFalse);
      // It never leaves the reader.
      await press(tester, LogicalKeyboardKey.escape);
      expect(find.byType(ReaderScreen), findsOneWidget);
      await close(tester);
    },
    variant: windows,
    skip: away != null,
  );

  testWidgets(
    'two pages: the pair is in the middle, from the start and after a jump',
    (tester) async {
      final viewer = await open(tester);
      viewer.goToPage(pageNumber: 10);
      await settle(tester);
      container.read(twoPagesProvider.notifier).set(true);
      await settle(tester, 12);
      final pair = tester.widget<PdfViewer>(find.byType(PdfViewer)).controller!;
      void expectMiddle(int left) {
        final pages = pair.layout.pageLayouts;
        final both = pages[left - 1].expandToInclude(pages[left]);
        expect(pair.visibleRect.center.dx, closeTo(both.center.dx, 1));
        expect(pair.visibleRect.width, greaterThan(both.width));
      }

      expect(state().pageNumber, 10);
      expectMiddle(10);
      await tester.enterText(find.byType(TextField).first, '21');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await settle(tester, 12);
      // A pair counts as its left page.
      expect(state().pageNumber, 20);
      expectMiddle(20);
      await close(tester);
    },
    variant: windows,
    skip: away != null,
  );

  testWidgets(
    'text selected with the mouse gets its menu; with Highlight on, a mark',
    (tester) async {
      final viewer = await open(tester);
      // Along "Chapter page 1", at the top of the page.
      Future<void> drag() async {
        final line = (await tester.runAsync(() async {
          final page = document.pdf.document.pages[0];
          final text = await page.loadStructuredText();
          return text.fragments.first.bounds;
        }))!;
        final area = viewer.calcRectForRectInsidePage(
          pageNumber: 1,
          rect: line,
        );
        final corner = tester.getTopLeft(find.byType(PdfViewer));
        Offset at(Offset point) => corner + viewer.documentToLocal(point);
        final mouse = await tester.startGesture(
          at(area.centerLeft.translate(1, 0)),
          kind: PointerDeviceKind.mouse,
        );
        for (var i = 1; i <= 8; i++) {
          await mouse.moveTo(
            at(Offset.lerp(area.centerLeft, area.centerRight, i / 8)!),
          );
          await settle(tester, 1);
        }
        await mouse.up();
        await settle(tester);
      }

      await settle(tester);
      await drag();
      expect(viewer.textSelectionDelegate.hasSelectedText, isTrue);
      expect(find.byType(SelectionFlyout), findsOneWidget);
      final word = (await tester.runAsync(
        () async => (await document.pdf.document.pages[0].loadStructuredText())
            .fragments
            .first
            .bounds,
      ))!;
      // Under the line, not over it.
      final line = viewer.calcRectForRectInsidePage(pageNumber: 1, rect: word);
      expect(
        tester
            .getTopLeft(
              find.descendant(
                of: find.byType(SelectionFlyout),
                matching: find.byType(FloatingPanel),
              ),
            )
            .dy,
        greaterThan(
          tester.getTopLeft(find.byType(PdfViewer)).dy +
              viewer.documentToLocal(line.bottomLeft).dy,
        ),
      );
      await press(tester, LogicalKeyboardKey.escape);
      expect(viewer.textSelectionDelegate.hasSelectedText, isFalse);
      expect(find.byType(SelectionFlyout), findsNothing);

      // A double-click selects a word; the right button opens the menu there
      // instead, not a second one; Select all keeps it.
      Offset middle() =>
          tester.getTopLeft(find.byType(PdfViewer)) +
          viewer.documentToLocal(
            viewer.calcRectForRectInsidePage(pageNumber: 1, rect: word).center,
          );
      Future<void> doubleClick() async {
        for (var i = 0; i < 2; i++) {
          await tester.tapAt(middle(), kind: PointerDeviceKind.mouse);
          await tester.pump(const Duration(milliseconds: 60));
        }
        await settle(tester);
      }

      await doubleClick();
      expect(viewer.textSelectionDelegate.hasSelectedText, isTrue);
      expect(find.byType(SelectionFlyout), findsOneWidget);
      await tester.tapAt(
        middle(),
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await settle(tester);
      expect(find.byType(SelectionFlyout), findsOneWidget);
      await tester.tap(find.text('Select all'));
      await settle(tester);
      expect(viewer.textSelectionDelegate.isSelectingAllText, isTrue);
      expect(find.byType(SelectionFlyout), findsOneWidget);
      expect(find.text('Select all'), findsNothing);
      // A click beside the page closes both.
      await tester.tapAt(
        tester.getBottomLeft(find.byType(PdfViewer)) + const Offset(20, -40),
        kind: PointerDeviceKind.mouse,
      );
      await settle(tester);
      expect(viewer.textSelectionDelegate.hasSelectedText, isFalse);
      expect(find.byType(SelectionFlyout), findsNothing);
      // With nothing selected the right button offers Select all, until
      // Escape or a click anywhere else.
      for (final close in [
        () => press(tester, LogicalKeyboardKey.escape),
        () => tester.tap(find.byTooltip('Annotations')),
      ]) {
        await tester.tapAt(
          tester.getBottomLeft(find.byType(PdfViewer)) + const Offset(20, -40),
          kind: PointerDeviceKind.mouse,
          buttons: kSecondaryMouseButton,
        );
        await settle(tester);
        expect(find.text('Select all'), findsOneWidget);
        await close();
        await settle(tester);
        expect(find.byType(SelectionFlyout), findsNothing);
      }

      Future<int> marks() async => (await tester.runAsync(
        () => container
            .read(annotationsRepositoryProvider)
            .rows(Iterable.generate(9)),
      ))!.length;
      expect(await marks(), 0);
      await tester.tap(find.text('Highlight'));
      await settle(tester);
      await drag();
      expect(await marks(), 1);
      // A double click marks its word once.
      await doubleClick();
      expect(await marks(), 2);
      expect(viewer.textSelectionDelegate.hasSelectedText, isFalse);
      expect(find.byType(SelectionFlyout), findsNothing);
      // It stays on for the next one.
      expect(state().marking, isTrue);
      await press(tester, LogicalKeyboardKey.escape);
      expect(state().marking, isFalse);

      await tester.tap(find.text('Draw'));
      await settle(tester);
      await drag();
      expect(await marks(), 3);
      await tester.tap(find.text('Done'));
      await settle(tester);
      await close(tester);
    },
    variant: windows,
    skip: away != null,
  );

  testWidgets(
    'Ctrl+P prints, and shows how far it is until it is done',
    (tester) async {
      final source = FakeDocumentSource();
      final viewer = await open(tester, source: source);
      await press(tester, LogicalKeyboardKey.end);
      Future<void> print() => press(
        tester,
        LogicalKeyboardKey.keyP,
        holding: LogicalKeyboardKey.controlLeft,
      );
      final dialog = find.byType(PrintingDialog);

      // The user changed their mind in Windows' own dialog.
      await print();
      expect(source.printed, hasLength(1));
      expect(source.printedFrom, 120);
      expect(dialog, findsNothing);

      final job = source.printJob = PrintJob(12);
      final work = Completer<void>();
      unawaited(job.run(() => work.future));
      await print();
      expect(find.text('Page 1 of 12'), findsOneWidget);
      job.printed.value = 7;
      await settle(tester);
      expect(find.text('Page 8 of 12'), findsOneWidget);
      // Escape doesn't hide it, and one print at a time.
      await press(tester, LogicalKeyboardKey.escape);
      expect(dialog, findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await settle(tester);
      expect(job.cancelled, isTrue);
      expect(dialog, findsOneWidget);
      work.complete();
      await settle(tester);
      expect(dialog, findsNothing);

      final failing = source.printJob = PrintJob(2);
      final out = Completer<void>();
      unawaited(failing.run(() => out.future));
      await print();
      expect(dialog, findsOneWidget);
      out.completeError(Exception('no paper'));
      await settle(tester);
      expect(dialog, findsNothing);
      expect(
        find.text("Printing stopped: the printer didn't take it."),
        findsOneWidget,
      );
      expect(viewer.isReady, isTrue);
      await close(tester);
    },
    variant: windows,
    skip: away != null,
  );
}
