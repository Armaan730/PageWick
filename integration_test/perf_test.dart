// Performance check for PLAN.md Phase 3 ("a 1000-page book scrolls smoothly
// on the phone, the first page appears in about 1 s") and Phase 7 (60 fps,
// memory flat over a 1000-page scroll).
//
// 1. Make the book and put it on the phone:
//      python tool/make_test_pdfs.py test_assets --large
//      adb push test_assets/large/book-1000.pdf /sdcard/Download/Pagewick-samples/
// 2. Build this test as a profile-mode app (release-like speed), install it,
//    run it, and read the one result line from the phone's log:
//      flutter build apk --profile -t integration_test/perf_test.dart
//      adb install -r build/app/outputs/flutter-apk/app-profile.apk
//      adb logcat -c
//      adb shell am start -n com.armaan730.pagewick.debug/com.armaan730.pagewick.MainActivity
//      adb logcat -d -s flutter:I | grep PERF_RESULT
//    `flutter test` has no profile mode, and `flutter drive` couldn't connect
//    to the phone (docs/gotchas.md). It replaces "PageWick debug", not the
//    release app; reinstall the debug build afterwards.
//
// Uses an in-memory database and throwaway settings, so the app's real data
// on the phone is left alone.
import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:drift/native.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pagewick/app/theme/app_theme.dart';
import 'package:pagewick/app/theme/tokens.dart';
import 'package:pagewick/core/storage/app_storage.dart';
import 'package:pagewick/core/storage/database.dart';
import 'package:pagewick/core/storage/settings_store.dart';
import 'package:pagewick/core/util/logger.dart';
import 'package:pagewick/features/opening/open_document.dart';
import 'package:pagewick/features/opening/open_document_screen.dart';
import 'package:pagewick/l10n/app_localizations.dart';

const bookPath = '/sdcard/Download/Pagewick-samples/book-1000.pdf';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  // Draw real frames continuously, like the app does, so timings are honest.
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('1000-page book: first page and scrolling', (tester) async {
    await pdfrxFlutterInitialize();
    SharedPreferences.setMockInitialValues({'onboardingDone': true});
    final prefs = await SharedPreferences.getInstance();

    final firstPage = Stopwatch()..start();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsStoreProvider.overrideWithValue(SettingsStore(prefs)),
          loggerProvider.overrideWithValue(
            AppLogger(Directory.systemTemp.createTempSync('perf_log')),
          ),
          databaseProvider.overrideWithValue(
            AppDatabase(NativeDatabase.memory()),
          ),
          // Thumbnails go to a throwaway folder too.
          appStorageDirProvider.overrideWithValue(
            Directory.systemTemp.createTempSync('perf_storage'),
          ),
        ],
        child: MaterialApp(
          // The app's default look: the reader needs the theme's extension.
          theme: buildTheme(AppStyle.expressive, Brightness.light),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: const OpenDocumentScreen(request: OpenPath(bookPath)),
        ),
      ),
    );

    // The first page counts as shown when pdfrx reports every visible page
    // fully painted.
    PdfViewerController? controller;
    while (firstPage.elapsed < const Duration(seconds: 30)) {
      await Future<void>.delayed(const Duration(milliseconds: 8));
      await tester.pump();
      final viewers = find.byType(PdfViewer).evaluate();
      if (viewers.isEmpty) continue;
      controller ??= (viewers.first.widget as PdfViewer).controller;
      if (controller?.visibleRenderState.value == PdfVisibleRenderState.ready) {
        break;
      }
    }
    firstPage.stop();
    expect(
      controller?.visibleRenderState.value,
      PdfVisibleRenderState.ready,
      reason: 'the first page should finish drawing',
    );

    // Fling through the book (20 strong flings down, 5 back up), recording
    // how long every frame took to build (UI thread) and draw (raster).
    final frames = <FrameTiming>[];
    void collect(List<FrameTiming> timings) => frames.addAll(timings);
    SchedulerBinding.instance.addTimingsCallback(collect);
    // Memory the whole app holds (Dart, PDFium and page images), in MB,
    // after each group of five flings. Flat means pages scrolled past are
    // let go.
    int rssMb() => ProcessInfo.currentRss ~/ (1024 * 1024);
    final rss = [rssMb()];
    for (var i = 0; i < 25; i++) {
      await tester.fling(
        find.byType(PdfViewer),
        Offset(0, i < 20 ? -1500 : 1500),
        6000,
      );
      // Let the fling run out and the pages render, in real time.
      await Future<void>.delayed(const Duration(milliseconds: 900));
      if (i % 5 == 4) rss.add(rssMb());
    }
    // The engine reports frame timings in batches, about once a second.
    await Future<void>.delayed(const Duration(seconds: 2));
    SchedulerBinding.instance.removeTimingsCallback(collect);

    final summary = FrameTimingSummarizer(frames).summary;
    // One line, easy to find in `adb logcat`.
    debugPrint(
      'PERF_RESULT ${jsonEncode({
        'first_page_ms': firstPage.elapsedMilliseconds,
        'last_page_reached': controller?.pageNumber,
        'rss_mb_every_5_flings': rss,
        'rss_mb_peak': ProcessInfo.maxRss ~/ (1024 * 1024),
        'frames': frames.length,
        'frames_over_budget_build': summary['missed_frame_build_budget_count'],
        'frames_over_budget_raster': summary['missed_frame_rasterizer_budget_count'],
        'build_ms_avg_p90_p99_worst': [summary['average_frame_build_time_millis'], summary['90th_percentile_frame_build_time_millis'], summary['99th_percentile_frame_build_time_millis'], summary['worst_frame_build_time_millis']],
        'raster_ms_avg_p90_p99_worst': [summary['average_frame_rasterizer_time_millis'], summary['90th_percentile_frame_rasterizer_time_millis'], summary['99th_percentile_frame_rasterizer_time_millis'], summary['worst_frame_rasterizer_time_millis']],
      })}',
    );
  });
}
