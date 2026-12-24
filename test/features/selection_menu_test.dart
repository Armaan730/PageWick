import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pagewick/app/theme/app_theme.dart';
import 'package:pagewick/app/theme/tokens.dart';
import 'package:pagewick/core/pdf/pdf_service.dart';
import 'package:pagewick/core/storage/settings_store.dart';
import 'package:pagewick/core/storage/tables.dart';
import 'package:pagewick/features/opening/open_document.dart';
import 'package:pagewick/features/reader/reader_bars.dart';
import 'package:pagewick/features/reader/reader_controller.dart';
import 'package:pagewick/features/reader/selection_menu.dart';
import 'package:pagewick/l10n/app_localizations.dart';
import 'package:pagewick/l10n/app_localizations_en.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers.dart';

const _screen = Size(411, 914);

/// The status bar.
const _statusBar = 24.0;
const _barsTop = _statusBar + kToolbarHeight;
final _barsBottom = _screen.height - ReaderBottomBar.height;

final _document = OpenedDocument(
  hash: 'guide',
  path: '/storage/emulated/0/Download/field-guide.pdf',
  displayName: 'field-guide.pdf',
  pdf: OpenedPdf(
    FakePdfDocument(pageCount: 12),
    pageCount: 12,
    isEncrypted: false,
    hasTextLayer: true,
  ),
);

List<ContextMenuButtonItem> _items({
  bool hasSelection = true,
  bool allowsCopying = true,
  bool everythingSelected = false,
  List<String>? ran,
}) => selectionMenuItems(
  AppLocalizationsEn(),
  hasSelection: hasSelection,
  allowsCopying: allowsCopying,
  onSelectAll: everythingSelected ? null : () => ran?.add('select all'),
  onCopy: () => ran?.add('copy'),
  onShare: () => ran?.add('share'),
  onMark: (kind, {comment = false}) =>
      ran?.add(comment ? '${kind.name} with comment' : kind.name),
);

void main() {
  group('what the menu offers', () {
    test('every item, each running its own command', () {
      final ran = <String>[];
      for (final item in _items(ran: ran)) {
        item.onPressed!();
      }
      expect(ran, [
        AnnotationKind.highlight.name,
        'copy',
        'select all',
        '${AnnotationKind.highlight.name} with comment',
        'share',
        AnnotationKind.underline.name,
        AnnotationKind.strikeout.name,
      ]);
    });

    test('no Copy or Share when the PDF forbids copying', () {
      final ran = <String>[];
      for (final item in _items(allowsCopying: false, ran: ran)) {
        item.onPressed!();
      }
      expect(ran, hasLength(5));
      expect(ran, isNot(contains('copy')));
      expect(ran, isNot(contains('share')));
    });

    test('no Select all once everything is selected', () {
      expect(
        _items(everythingSelected: true).map((item) => item.type),
        isNot(contains(ContextMenuButtonType.selectAll)),
      );
    });

    test('only Select all when nothing is selected', () {
      expect(_items(hasSelection: false).map((item) => item.type), [
        ContextMenuButtonType.selectAll,
      ]);
      expect(_items(hasSelection: false, everythingSelected: true), isEmpty);
    });
  });

  group('where the menu goes', () {
    /// Shows the menu for a selection and returns its Highlight button's
    /// place, or null when there's no menu.
    Future<Rect?> place(
      WidgetTester tester,
      Offset start,
      Offset end, {
      bool barsVisible = true,
    }) async {
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = _screen
        ..padding = const FakeViewPadding(top: _statusBar)
        ..viewPadding = const FakeViewPadding(top: _statusBar);
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      final store = SettingsStore(await SharedPreferences.getInstance());
      final container = ProviderContainer.test(
        overrides: [settingsStoreProvider.overrideWithValue(store)],
      );
      final provider = readerProvider(_document);
      container.listen(provider, (_, _) {});
      if (!barsVisible) container.read(provider.notifier).toggleBars();
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: buildTheme(AppStyle.blotter, Brightness.light),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: Align(
              alignment: Alignment.topLeft,
              child: ReaderSelectionMenu(
                document: _document,
                start: start,
                end: end,
                items: _items(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final button = find.widgetWithText(
        TextSelectionToolbarTextButton,
        'Highlight',
      );
      return button.evaluate().isEmpty ? null : tester.getRect(button);
    }

    testWidgets('above the selection when there is room', (tester) async {
      final menu = (await place(
        tester,
        const Offset(60, 400),
        const Offset(200, 430),
      ))!;
      expect(menu.bottom, lessThanOrEqualTo(400));
      expect(menu.bottom, greaterThan(370), reason: 'next to the text');
    });

    testWidgets('below a selection just under the top bar', (tester) async {
      final menu = (await place(
        tester,
        const Offset(60, 100),
        const Offset(200, 130),
      ))!;
      expect(menu.top, greaterThanOrEqualTo(130));
    });

    testWidgets('above it once the bars are hidden and there is room', (
      tester,
    ) async {
      final menu = (await place(
        tester,
        const Offset(60, 100),
        const Offset(200, 130),
        barsVisible: false,
      ))!;
      expect(menu.bottom, lessThanOrEqualTo(100));
      expect(menu.top, greaterThanOrEqualTo(_statusBar));
    });

    testWidgets('just under the top bar after Select all', (tester) async {
      // From the first page, from the middle of a long PDF, and from its
      // last page.
      for (final (start, end) in const [
        (Offset(40, 90), Offset(300, 90000)),
        (Offset(40, -40000), Offset(300, 50000)),
        (Offset(40, -90000), Offset(300, 840)),
      ]) {
        final menu = (await place(tester, start, end))!;
        expect(menu.top, greaterThanOrEqualTo(_barsTop));
        expect(menu.top, lessThan(_barsTop + 20));
      }
    });

    testWidgets('clear of both bars wherever the selection is', (tester) async {
      for (var start = -200.0; start <= 900; start += 50) {
        for (final height in [20.0, 300.0, 900.0]) {
          final menu = await place(
            tester,
            Offset(60, start),
            Offset(200, start + height),
          );
          if (menu == null) continue;
          final where = 'from $start to ${start + height}';
          expect(menu.top, greaterThanOrEqualTo(_barsTop), reason: where);
          expect(menu.bottom, lessThanOrEqualTo(_barsBottom), reason: where);
        }
      }
    });

    testWidgets('the same for text stored sideways, which ends higher up', (
      tester,
    ) async {
      const low = Offset(60, 800);
      const high = Offset(200, 100);
      expect(await place(tester, low, high), await place(tester, high, low));
      expect(await place(tester, low, high), isNotNull);
    });

    testWidgets('nowhere once the selection is scrolled out of sight', (
      tester,
    ) async {
      expect(
        await place(tester, const Offset(60, -300), const Offset(200, -200)),
        isNull,
      );
      expect(
        await place(tester, const Offset(60, 1000), const Offset(200, 1100)),
        isNull,
      );
    });
  });
}
