import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pagewick/app/own_screen.dart';
import 'package:pagewick/app/theme/app_theme.dart';
import 'package:pagewick/app/theme/tokens.dart';
import 'package:pagewick/core/pdf/pdf_service.dart';
import 'package:pagewick/core/util/logger.dart';
import 'package:pagewick/features/opening/open_document.dart';
import 'package:pagewick/features/opening/open_document_screen.dart';
import 'package:pagewick/l10n/app_localizations.dart';
import 'package:pdfrx/pdfrx.dart' show PdfDocument, PdfPasswordProvider;

import '../helpers.dart';

/// Remembers the last screen that took another's place.
class _Replacements extends NavigatorObserver {
  Route<dynamic>? last;

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) =>
      last = newRoute;
}

/// Finishes opening when the test says so.
class _SlowOpening implements OpenDocumentUseCase {
  final opened = Completer<OpenedDocument>();

  @override
  Future<OpenedDocument> call(
    OpenRequest request, {
    required PdfPasswordProvider askPassword,
  }) => opened.future;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Says whether it was closed.
class _ClosableDocument extends FakePdfDocument {
  bool closed = false;

  @override
  Future<void> dispose() async => closed = true;
}

MaterialPageRoute<Object?> _screen(String name) =>
    MaterialPageRoute(builder: (_) => Scaffold(body: Text(name)));

void main() {
  group('a screen that replaces or closes itself', () {
    late NavigatorState navigator;
    late Route<Object?> form;
    Object? result;

    /// Home, with Form over it.
    Future<void> start(WidgetTester tester) async {
      final key = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: key,
          home: const Scaffold(body: Text('Home')),
        ),
      );
      navigator = key.currentState!;
      form = _screen('Form');
      result = null;
      unawaited(navigator.push(form).then((value) => result = value));
      await tester.pumpAndSettle();
    }

    testWidgets('on top', (tester) async {
      await start(tester);
      form.replaceWith(_screen('Saved'));
      await tester.pumpAndSettle();
      expect(find.text('Saved'), findsOneWidget);

      navigator.pop();
      await tester.pumpAndSettle();
      expect(find.text('Home'), findsOneWidget);
    });

    testWidgets('after Back, while it slides away: Home stays', (tester) async {
      await start(tester);
      navigator.pop();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('Form'), findsOneWidget); // still there, going
      form.replaceWith(_screen('Saved'));
      form.close();
      await tester.pumpAndSettle();

      expect(find.text('Home'), findsOneWidget);
      expect(find.text('Saved'), findsNothing);
    });

    testWidgets('under another: that one stays on top', (tester) async {
      await start(tester);
      unawaited(navigator.push(_screen('Incoming')));
      await tester.pumpAndSettle();
      form.replaceWith(_screen('Saved'));
      await tester.pumpAndSettle();
      expect(find.text('Incoming'), findsOneWidget);

      navigator.pop();
      await tester.pumpAndSettle();
      expect(find.text('Saved'), findsOneWidget);
    });

    testWidgets('closing under another hands over its result', (tester) async {
      await start(tester);
      unawaited(navigator.push(_screen('Incoming')));
      await tester.pumpAndSettle();
      form.close('done');
      await tester.pumpAndSettle();
      expect(find.text('Incoming'), findsOneWidget);
      expect(result, 'done');

      navigator.pop();
      await tester.pumpAndSettle();
      expect(find.text('Home'), findsOneWidget);
    });

    testWidgets('closing on top hands over its result', (tester) async {
      await start(tester);
      form.close('done');
      await tester.pumpAndSettle();
      expect(find.text('Home'), findsOneWidget);
      expect(result, 'done');
    });
  });

  testWidgets('the reader comes in quickly and leaves like other screens', (
    tester,
  ) async {
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(AppStyle.expressive, Brightness.light),
        navigatorKey: navigator,
        home: const Scaffold(body: Text('Home')),
      ),
    );
    final other = MaterialPageRoute<void>(builder: (_) => const Text('Other'));
    unawaited(navigator.currentState!.push(other));
    await tester.pumpAndSettle();
    // Read now: a screen that was replaced can't tell any more.
    final usual = other.transitionDuration;
    final usualBack = other.reverseTransitionDuration;
    final reader = ReaderRoute(builder: (_) => const Text('Reader'));
    unawaited(navigator.currentState!.pushReplacement(reader));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 199));
    expect(reader.animation!.isCompleted, isFalse);
    await tester.pump(const Duration(milliseconds: 2));
    expect(reader.animation!.isCompleted, isTrue);

    expect(reader.transitionDuration, lessThan(usual));
    expect(reader.reverseTransitionDuration, usualBack);
  });

  /// Opens Invoice.pdf over Home, which goes on until [opening] is told.
  Future<void> openInvoice(
    WidgetTester tester,
    _SlowOpening opening,
    GlobalKey<NavigatorState> navigator, {
    List<NavigatorObserver> observers = const [],
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          openDocumentProvider.overrideWithValue(opening),
          loggerProvider.overrideWithValue(
            AppLogger(Directory.systemTemp.createTempSync('own_screen_log')),
          ),
        ],
        child: MaterialApp(
          navigatorKey: navigator,
          navigatorObservers: observers,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          home: const Scaffold(body: Text('Home')),
        ),
      ),
    );
    unawaited(
      navigator.currentState!.push(
        MaterialPageRoute<void>(
          builder: (_) =>
              const OpenDocumentScreen(request: OpenPath('/a/Invoice.pdf')),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  OpenedDocument invoice(PdfDocument document) => OpenedDocument(
    hash: 'invoice',
    path: '/a/Invoice.pdf',
    displayName: 'Invoice.pdf',
    pdf: OpenedPdf(
      document,
      pageCount: 3,
      isEncrypted: false,
      hasTextLayer: true,
    ),
  );

  testWidgets('a PDF that is open comes in on the quick route', (tester) async {
    final opening = _SlowOpening();
    final screens = _Replacements();
    await openInvoice(tester, opening, GlobalKey(), observers: [screens]);

    opening.opened.complete(invoice(_ClosableDocument()));
    await tester.idle();

    expect(screens.last, isA<ReaderRoute>());
    // The reader itself needs PDFium: gone before it's built.
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Back just as a PDF finishes opening goes Home', (tester) async {
    final opening = _SlowOpening();
    final navigator = GlobalKey<NavigatorState>();
    await openInvoice(tester, opening, navigator);

    navigator.currentState!.pop();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byType(OpenDocumentScreen), findsOneWidget); // going
    final document = _ClosableDocument();
    opening.opened.complete(invoice(document));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Home'), findsOneWidget);
    expect(navigator.currentState!.canPop(), isFalse);
    expect(document.closed, isTrue);
  });
}
