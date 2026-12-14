// How smoothly All PDFs scrolls, on the phone, with the PDFs on it.
//
// Build it as a profile-mode app (release-like speed), install it, run it,
// and read the one result line from the phone's log:
//   flutter build apk --profile -t integration_test/all_pdfs_perf_test.dart
//   adb install -r build/app/outputs/flutter-apk/app-profile.apk
//   adb logcat -c
//   adb shell am start -n com.armaan730.pagewick.debug/com.armaan730.pagewick.MainActivity
//   adb logcat -d -s flutter:I | grep PERF_RESULT
// It replaces "PageWick debug", not the release app; reinstall the debug
// build afterwards. All files access must be on for the debug app.
//
// Uses an in-memory database, throwaway settings and a throwaway folder for
// the first pages, so the app's data on the phone is left alone. Only
// numbers are printed, never a file's name.
import 'dart:convert';
import 'dart:developer' show Timeline;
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
import 'package:pagewick/app/app.dart';
import 'package:pagewick/core/storage/app_storage.dart';
import 'package:pagewick/core/storage/database.dart';
import 'package:pagewick/core/storage/settings_store.dart';
import 'package:pagewick/core/util/logger.dart';
import 'package:pagewick/features/library/all_pdfs.dart';
import 'package:pagewick/features/library/pdf_row.dart';
import 'package:pagewick/features/updates/update_controller.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  // Draw real frames continuously, like the app does, so timings are honest.
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('All PDFs: scrolling', (tester) async {
    await pdfrxFlutterInitialize();
    SharedPreferences.setMockInitialValues({'onboardingDone': true});
    final prefs = await SharedPreferences.getInstance();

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
          // First pages go to a throwaway folder: all drawn afresh.
          appStorageDirProvider.overrideWithValue(
            Directory.systemTemp.createTempSync('perf_storage'),
          ),
          updaterConfigProvider.overrideWithValue(UpdaterConfig.disabled),
        ],
        child: const PageWickApp(),
      ),
    );

    Future<void> wait(Duration time) async {
      final end = DateTime.now().add(time);
      while (DateTime.now().isBefore(end)) {
        await Future<void>.delayed(const Duration(milliseconds: 16));
        await tester.pump();
      }
    }

    await wait(const Duration(seconds: 2));
    await tester.tap(find.text('All PDFs'));
    // Until the list has rows.
    for (var i = 0; i < 300 && find.byType(PdfRow).evaluate().isEmpty; i++) {
      await wait(const Duration(milliseconds: 100));
    }
    await wait(const Duration(seconds: 1));
    final count = binding.rootElement == null
        ? 0
        : ProviderScope.containerOf(
                tester.element(find.byType(AllPdfsTab)),
              ).read(allPdfsProvider).value?.length ??
              0;

    final list = find
        .descendant(
          of: find.byType(AllPdfsTab),
          matching: find.byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          ),
        )
        .last;
    final centre = tester.getCenter(list);

    /// Scrolls the way a thumb does: short drags, then flings, down and
    /// back up, recording how long each frame took to build and draw.
    Future<Map<String, Object?>> pass() async {
      final frames = <FrameTiming>[];
      void collect(List<FrameTiming> timings) => frames.addAll(timings);
      SchedulerBinding.instance.addTimingsCallback(collect);
      // When each gesture started (the engine's clock), to say which one a
      // slow frame came in, and where the list was then.
      final steps = <(int, String)>[];
      void step(String name) => steps.add((
        Timeline.now,
        '$name@${tester.state<ScrollableState>(list).position.pixels.round()}',
      ));
      for (var i = 0; i < 12; i++) {
        step('drag$i');
        await tester.timedDragFrom(
          centre + const Offset(0, 150),
          const Offset(0, -300),
          const Duration(milliseconds: 250),
        );
        await wait(const Duration(milliseconds: 150));
      }
      for (var i = 0; i < 12; i++) {
        step('fling$i');
        await tester.flingFrom(
          centre,
          Offset(0, i < 8 ? -600 : 600),
          3000,
        );
        await wait(const Duration(milliseconds: 700));
      }
      // The engine reports frame timings in batches, about once a second.
      await wait(const Duration(seconds: 2));
      SchedulerBinding.instance.removeTimingsCallback(collect);
      final s = FrameTimingSummarizer(frames).summary;
      String stepOf(FrameTiming frame) {
        final at = frame.timestampInMicroseconds(FramePhase.buildStart);
        var name = 'before';
        for (final (time, step) in steps) {
          if (time <= at) name = step;
        }
        return name;
      }
      return {
        'slow': [
          for (final frame in frames)
            if (frame.buildDuration.inMilliseconds > 16 ||
                frame.rasterDuration.inMilliseconds > 16)
              '${stepOf(frame)} b${frame.buildDuration.inMilliseconds}'
                  ' r${frame.rasterDuration.inMilliseconds}',
        ],
        'frames': frames.length,
        'over_budget_build': s['missed_frame_build_budget_count'],
        'over_budget_raster': s['missed_frame_rasterizer_budget_count'],
        'build_ms_avg_p90_p99_worst': [
          s['average_frame_build_time_millis'],
          s['90th_percentile_frame_build_time_millis'],
          s['99th_percentile_frame_build_time_millis'],
          s['worst_frame_build_time_millis'],
        ],
        'raster_ms_avg_p90_p99_worst': [
          s['average_frame_rasterizer_time_millis'],
          s['90th_percentile_frame_rasterizer_time_millis'],
          s['99th_percentile_frame_rasterizer_time_millis'],
          s['worst_frame_rasterizer_time_millis'],
        ],
      };
    }

    // First while first pages are being drawn, then with them all kept.
    final drawing = await pass();
    await tester.flingFrom(centre, const Offset(0, 3000), 8000);
    await wait(const Duration(seconds: 20));
    final kept = await pass();

    debugPrint(
      'PERF_RESULT ${jsonEncode({'pdfs': count, 'while_drawing': drawing, 'pages_kept': kept})}',
    );
  });
}
