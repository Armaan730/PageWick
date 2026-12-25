// End-to-end check for PLAN.md Phase 7: open a PDF by path from the folder
// browser, go to a page and bookmark it, search, jump from the bookmarks and
// the contents, then "kill" the app and check it reopens the book where
// reading stopped.
//
// Runs only on a device or emulator (it uses the real file bridge and
// PDFium), with the sample pushed and All files access granted to the debug
// build. `flutter test` uninstalls the app afterwards (losing the access), so
// install it once yourself and keep it with --no-uninstall:
//   adb push test_assets/field-guide-120.pdf /sdcard/Download/Pagewick-samples/
//   flutter build apk --debug
//   adb install -r build/app/outputs/flutter-apk/app-debug.apk
//   adb shell appops set --uid com.armaan730.pagewick.debug MANAGE_EXTERNAL_STORAGE allow
//   flutter test integration_test/reading_flow_test.dart -d emulator-5554 --no-uninstall
//
// A real kill was also checked by hand: read to a page, press Home, then
// `adb shell am kill com.armaan730.pagewick.debug`, and start the app again.
//
// The library lives in a throwaway database file, so the app's own data on
// the device is left alone. A real kill can't happen inside a test, so the
// "kill" here drops the whole app and starts a new one on the same database,
// with the "was reading" flag a killed app would have left behind.
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pagewick/app/app.dart';
import 'package:pagewick/core/storage/app_storage.dart';
import 'package:pagewick/core/storage/database.dart';
import 'package:pagewick/core/storage/settings_store.dart';
import 'package:pagewick/core/util/logger.dart';
import 'package:pagewick/features/library/library_repository.dart';

const samplesFolder = 'Pagewick-samples';
const sample = 'field-guide-120.pdf';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  // Draw real frames, like the app does.
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  // Two apps open the same database file one after the other.
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late Directory dir;
  late SharedPreferences prefs;

  setUpAll(() async {
    await pdfrxFlutterInitialize();
    dir = Directory.systemTemp.createTempSync('pagewick_flow');
    SharedPreferences.setMockInitialValues({'onboardingDone': true});
    prefs = await SharedPreferences.getInstance();
  });

  tearDownAll(() => dir.deleteSync(recursive: true));

  Future<AppDatabase> startApp(WidgetTester tester) async {
    final database = AppDatabase(
      NativeDatabase(File('${dir.path}/library.sqlite')),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsStoreProvider.overrideWithValue(SettingsStore(prefs)),
          loggerProvider.overrideWithValue(AppLogger(dir)),
          appStorageDirProvider.overrideWithValue(dir),
          databaseProvider.overrideWithValue(database),
        ],
        child: const PageWickApp(),
      ),
    );
    return database;
  }

  testWidgets('open, go to page, bookmark, search, contents, kill, resume', (
    tester,
  ) async {
    var database = await startApp(tester);

    // Open by path: Folders → Download → the samples folder → the book.
    await tester.tap(await _find(tester, find.byTooltip('Folders')));
    await tester.tap(await _find(tester, find.text('Download')));
    await tester.tap(await _find(tester, find.text(samplesFolder)));
    await tester.tap(await _find(tester, find.text(sample)));
    await _find(tester, find.text('1 / 120'));

    // Go to page 42 with the page counter.
    await tester.tap(find.text('1 / 120'));
    await tester.enterText(await _find(tester, find.byType(TextField)), '42');
    await tester.tap(find.text('Go'));
    await _find(tester, find.text('42 / 120'));

    // Bookmark it; the button now offers to remove the bookmark.
    await tester.tap(find.byTooltip('Bookmark this page'));
    await _find(tester, find.byTooltip('Remove bookmark'));

    // Search for a line in the middle of page 99 (a match near the top of a
    // page is centred, which leaves the page above as the current one).
    await tester.tap(find.byTooltip('Search'));
    await tester.enterText(
      await _find(tester, find.widgetWithText(TextField, 'Search in document')),
      'Line 20 of sample text on page 99.',
    );
    await _find(tester, find.text('1 of 1'));
    // The search bar covers the page counter until it closes.
    await tester.tap(find.byTooltip('Close search'));
    await _find(tester, find.text('99 / 120'));

    // Back to page 42 from the Bookmarks tab.
    await tester.tap(await _find(tester, find.text('Contents')));
    await tester.tap(await _find(tester, find.text('Bookmarks')));
    await tester.tap(await _find(tester, find.text('Page 42')));
    await _find(tester, find.text('42 / 120'));

    // Jump to "Part 3: Reference" (page 77) from the contents.
    await tester.tap(await _find(tester, find.text('Contents')));
    await tester.tap(await _find(tester, find.text('Part 3: Reference')));
    await _find(tester, find.text('77 / 120'));

    // The page is saved a second after it stops changing.
    await _wait(tester, const Duration(seconds: 2));
    final library = LibraryRepository(database);
    final saved = (await library.appState()).lastOpenDocHash!;
    expect((await library.findByHash(saved))!.lastPage, 77);
    expect(await library.bookmarkedPages(saved), [42]);

    // "Kill": drop the app without leaving the reader. A real kill skips the
    // reader's clean-up, so put back the flag that clean-up clears.
    await tester.pumpWidget(const SizedBox());
    await _wait(tester, const Duration(milliseconds: 500));
    await library.setReading(saved);
    await database.close();

    // A fresh start reopens the book on page 77.
    database = await startApp(tester);
    await _find(tester, find.text('77 / 120'));
    await tester.pumpWidget(const SizedBox());
    await database.close();
  });
}

/// Pumps real frames until [finder] finds something (PDFium works on its own
/// thread, so pumpAndSettle can't tell when a page is ready).
Future<Finder> _find(
  WidgetTester tester,
  Finder finder, {
  Duration timeout = const Duration(seconds: 20),
}) async {
  final end = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(end)) {
    await Future<void>.delayed(const Duration(milliseconds: 100));
    await tester.pump();
    if (finder.evaluate().isNotEmpty) {
      // Let any open or close animation finish before the next tap.
      await _wait(tester, const Duration(milliseconds: 400));
      return finder.first;
    }
  }
  final texts = find
      .byType(Text)
      .evaluate()
      .map((e) => (e.widget as Text).data)
      .whereType<String>()
      .toSet();
  throw TestFailure('Timed out waiting for $finder. On screen: $texts');
}

/// Lets real time pass while frames keep drawing.
Future<void> _wait(WidgetTester tester, Duration duration) async {
  final end = DateTime.now().add(duration);
  while (DateTime.now().isBefore(end)) {
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await tester.pump();
  }
}
