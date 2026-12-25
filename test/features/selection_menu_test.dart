import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pagewick/app/parts/floating_dock.dart';
import 'package:pagewick/app/theme/app_theme.dart';
import 'package:pagewick/app/theme/tokens.dart';
import 'package:pagewick/core/pdf/pdf_service.dart';
import 'package:pagewick/core/storage/settings_store.dart';
import 'package:pagewick/features/opening/open_document.dart';
import 'package:pagewick/features/reader/floating_bars.dart';
import 'package:pagewick/features/reader/reader_controller.dart';
import 'package:pagewick/features/reader/selection_menu.dart';
import 'package:pagewick/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers.dart';

const _screen = Size(411, 914);

/// The status bar.
const _statusBar = 24.0;
const _barsTop = _statusBar + FloatingTopBar.height;
final _barsBottom = _screen.height - 2 * Tokens.space3 - dockHeight;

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

void main() {
  group('where the menu goes', () {
    /// Shows the menu for a selection and returns its place,
    /// or null when there's no menu.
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
            theme: buildTheme(AppStyle.expressive, Brightness.light),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: Align(
              alignment: Alignment.topLeft,
              child: ReaderSelectionMenu(
                document: _document,
                start: start,
                end: end,
                dock: SelectionDock(
                  hasSelection: true,
                  allowsCopying: true,
                  onSelectAll: () {},
                  onCopy: () {},
                  onShare: () {},
                  onMark: (_, {comment = false}) {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final menu = find.byType(SelectionDock);
      // A dock keeps 12 clear around itself.
      return menu.evaluate().isEmpty ? null : tester.getRect(menu).deflate(12);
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
        const Offset(60, 130),
        const Offset(200, 160),
      ))!;
      expect(menu.top, greaterThanOrEqualTo(160));
    });

    testWidgets('above it once the bars are hidden and there is room', (
      tester,
    ) async {
      final menu = (await place(
        tester,
        const Offset(60, 130),
        const Offset(200, 160),
        barsVisible: false,
      ))!;
      expect(menu.bottom, lessThanOrEqualTo(130));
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
