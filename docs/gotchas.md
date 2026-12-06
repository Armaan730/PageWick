# Gotchas

Pitfalls hit so far, so they only cost time once.

## Tooling (Windows)

- **Git Bash rewrites Android paths.** In `adb push file /sdcard/Download/`, Git Bash turns `/sdcard/...` into `C:/Program Files/Git/sdcard/...`. Run `export MSYS_NO_PATHCONV=1` first, or use PowerShell.
- **`flutter test` fails with "No Visual Studio installation found" / "No compiler configured on host 'windows_x64'".** `pdfium_dart` compiles a small C library (`pdfrx_pdfium_gate`) for the host before any test runs, even tests that don't touch pdfrx, and even with `flutter test -d emulator-5554`. Fix: install **Build Tools for Visual Studio 2026** with the "Desktop development with C++" workload (done on this PC on 2026-12-01), then reopen VS Code. Without it, the fallback is running the suite on the emulator: `flutter test integration_test/all_tests.dart -d emulator-5554`.
- **The emulator crashes at start-up (exit code 139, crash report mentioning gfxstream).** Start it with software graphics: `emulator -avd Medium_Phone_API_37.0 -gpu swiftshader_indirect`. Slower, but stable. A crash can also wipe the emulator's storage, so push the samples again.
- **Gradle fails with "Could not resolve …" or a plugin "was not found".** Usually `dl.google.com` (Google Maven) is unreachable. Check with `curl -I https://dl.google.com/dl/android/maven2/master-index.xml`, then just retry. Every successful attempt caches more, so the next try gets further.
- **`flutter doctor --android-licenses` doesn't work.** Install Android Studio → SDK Manager → SDK Tools → "Android SDK Command-line Tools (latest)".
- **The first debug launch on the emulator shows the Flutter logo for a while.** That's normal for debug (JIT) builds; profile and release builds start much faster.

## Flutter 3.50

- **Material is a package now.** Import `package:material_ui/material_ui.dart`, not `package:flutter/material.dart`. Older tutorials use the old import.
- **A `Center` (or `ReadableWidth`, which wraps one) in `bottomNavigationBar` takes the whole screen.** The bar gets loose constraints up to the full height, and `Center` grows to fill them, so the body is left with zero height and nothing in it is built (no error). Give the bar padding instead (`readableInsets`).
- **Localization delegates moved too.** Use `GlobalMaterialLocalizations.delegates` from `material_ui`, not the generated `AppLocalizations.localizationsDelegates` (which still points at the deprecated `flutter_localizations`). See `lib/app/app.dart`.
- **There is no `l10n.yaml`, on purpose; generate the strings by hand.** With an `l10n.yaml`, `flutter pub get` and `flutter test` regenerate `lib/l10n/app_localizations*.dart` and then sometimes deleted them again. Flutter's build system records each output's path and deletes outputs that "disappeared" since the last run, comparing paths case-sensitively. A run started from PowerShell records `C:\...`; one from VS Code or Git Bash records `c:\...`. The same file then looks like an old output and is deleted right after it's written. It happened three times (once the files were dropped from a commit). Without `l10n.yaml` that step is skipped, and `flutter gen-l10n --no-nullable-getter --format` (the same settings as the old file) regenerates them. Keep `generate: true` in `pubspec.yaml`: `flutter gen-l10n` refuses to run without it. The command writes CRLF line endings; git normalises them, so `git diff` shows nothing even if `git status` lists the files.
- **After editing an `.arb` file or a drift table, regenerate:** `flutter gen-l10n --no-nullable-getter --format` for the strings, and `dart run build_runner build` for `database.g.dart`. CI fails if the committed generated code is out of date.

## Widget tests

- **Screens that read real files hang `pumpAndSettle`.** The test clock doesn't advance real I/O, and a spinner keeps animating. Use `pumpUntilFound` from `test/helpers.dart`, which alternates short real waits (`runAsync`) with frames.
- **On a device (integration_test), animations take real time.** Wait for the thing you need to be gone or present (`pumpUntilGone`, `pumpUntilFound`), not for something that was already on screen underneath.
- **drift stores `DateTime` in whole seconds.** Compare file modified times at second precision.
- **drift's live queries (`.watch()`) never emit on the widget-test clock**, so a screen waiting on one spins forever and `pumpAndSettle` times out after 10 minutes. `pumpApp` overrides `recentDocumentsProvider` with a fixed list, and tests of the contents sheet override `annotationsProvider` with `Stream.value(rows)`. (Left un-overridden, the query's clean-up timer also fails the test: "A Timer is still pending even after the widget tree was disposed".) Run `flutter test --timeout 30s` to fail fast instead of hanging.
- **A stopped `flutter test` can leave `flutter_tester.exe` running**, which locks `build/native_assets/windows/sqlite3.dll`; the next run fails with "Flutter failed to delete file". End the leftover `flutter_tester` (and the `dart` started with it).
- **Every provider that is "overridden in main()" must be overridden in `pumpApp` too**, or the test fails with `UnimplementedError: Overridden in main()`.
- **A pushed page is still sliding in after `pumpUntilFound`.** Taps on it can land off-screen ("derived an Offset … that would not hit test"). Call `pumpAndSettle()` once the content is found.
- **Tests that need the whole settings list** set a phone-sized view (`tester.view.physicalSize`) and use `scrollUntilVisible` for entries below the fold; the default test screen is 800 × 600.
- **Tapping a settings entry below the fold needs three steps** (`tapSetting` in `test/features/settings_test.dart`): `scrollUntilVisible` (entries far down aren't built yet, so `ensureVisible` alone finds nothing), then `ensureVisible` (`scrollUntilVisible` stops at a tile that is built but still just below the screen), then `pumpAndSettle` before the tap.
- **Work that finishes after a SnackBar appears** (a `finally` clean-up) needs `pumpUntil(tester, () => …)` before checking its result.
- **A `ColoredBox` with no child has no size** inside loose constraints (e.g. under `Container(alignment: …)` or a `FractionallySizedBox` without `heightFactor`), so it draws nothing. Give it `heightFactor: 1` or an explicit size.
- **`meetsGuideline(...)` checks nothing unless semantics is on.** Call `tester.ensureSemantics()` first and `dispose()` the handle at the end of the test body (a teardown is too late: "A SemanticsHandle was active at the end of the test").
- **`textContrastGuideline` skips tab labels.** Faint tabs (1.08:1) passed it. Check such colours directly: read the `RichText` under the widget and compare its colour with the background (`contrast()` in `test/app/theme_test.dart`).
- **The blotter theme's tabs are coloured for the green frame.** A `TabBar` on paper (a sheet, a dialog) must set its own label, indicator and overlay colours.
- **The test font draws every letter as a square as wide as the font size**, so text measured in a widget test is far wider than on a phone ("Annotations" at 14 px is 154 px). Logic that measures text (whether the contents sheet's tabs fit) has to be checked on the emulator; tests can use the 800-wide default screen.
- **A `Stack` whose children are all `Positioned` fills the space it's given; one unpositioned child makes it as small as that child.** A `Consumer` in the reader's `Stack` that returned `SizedBox.shrink()` (when not drawing) shrank the whole reader to nothing: a blank paper screen, no error, no log. Keep `Positioned.fill` outside such a builder.
- **Hiding a SnackBar from `dispose()`** (so a "Page removed / Undo" message doesn't outlive its screen) must wait for the next frame and check `messenger.mounted` first. When the whole app is torn down (the end of every widget test), the `ScaffoldMessenger` is disposed in the same frame and `hideCurrentSnackBar` throws "AnimationController.reverse() called after AnimationController.dispose()". Capture the messenger in `didChangeDependencies`, since `context` can't be used in `dispose`.
- **Never set a `late final` field in `didChangeDependencies`.** Flutter calls it again whenever an inherited widget the State depends on changes (leaving the app and coming back is enough), and the second assignment throws `LateInitializationError`. Use a plain `late` field, or `initState` for things that never change. v1.2.0's reader had this bug.
- **Drags that pick a handle by where they start need `dragStartBehavior: DragStartBehavior.down`.** By default `onPanStart` reports where the finger was once it had moved far enough to count as a drag (about 18 px on), so the handle under the finger's landing spot is missed and the frame lags behind the finger by that much.
- **Riverpod 3's `Override` type is in `package:flutter_riverpod/misc.dart`**, not the main import.
- **Asset text files must be UTF-8.** `rootBundle.loadString` throws on any other encoding; licence files from upstream projects aren't always UTF-8.

## drift

- **`isNull` clashes in tests.** Both drift and `flutter_test` export `isNull`/`isNotNull`. In test files, import `package:drift/drift.dart` with `hide isNull, isNotNull`, or don't import it at all if you only need `drift/native.dart`.
- **"It looks like you've created the database class AppDatabase multiple times"** is printed in debug builds during a restore. It's expected: the backup's own file is opened as a second `AppDatabase` (on a different file, so no race), so its migrations run before merging.
- **The schema snapshots in `drift_schemas/` are history.** Never edit or delete one; after changing a table, bump `schemaVersion`, run `dart run build_runner build` and then `dart run drift_dev make-migrations`, and write the new `fromXToY` step.

## Android

- **Downloads gives a file the extension of its MIME type.** Saving `notes.md` as `text/plain` through MediaStore makes `notes.md.txt`; save Markdown as `text/markdown`.

## Emulator

- **`adb shell input` sends one finger only.** Draw a path with `input motionevent DOWN x y`, `MOVE x y` …, `UP x y` in one `adb shell "…; …"` call; pinches can't be sent, so two-finger gestures are tested in widget tests (`tester.startGesture` with a second `pointer`) and on a phone.

- **Running an integration test replaces `build/app/outputs/flutter-apk/app-debug.apk` with the test app.** Installed by hand, that APK sits on the start-up screen forever, waiting for a test runner. Run `flutter build apk --debug` again before installing the app itself.
- **Starting the emulator with `-no-snapshot-save` throws away everything done in that session.** The next start loads the old snapshot again, with the app data as it was then. Fine for tests; push samples and set up the app again each time.
- **The emulator crashed (exit code 139) twice right after opening Go to page in landscape** (the keyboard coming up sideways), on 2026-12-05. Not the app: the emulator process died. In landscape, move around by swiping or with links instead.
- **uiautomator dumps don't show SnackBars.** Waiting for a SnackBar's text with `uiautomator dump` times out even though it's on screen. Take a screenshot instead.
- **Black screenshots from the emulator?** Its screen went to sleep. Run `adb shell input keyevent KEYCODE_WAKEUP` and `adb shell svc power stayon true`.
- **Toggling All files access from adb needs `--uid`.** Granting it in Settings sets a UID-level app-op that overrides the package-level one. Use `adb shell appops set --uid com.armaan730.pagewick MANAGE_EXTERNAL_STORAGE allow|default` (debug and profile builds are `com.armaan730.pagewick.debug`).
- **Revoking All files access kills the app.** Android does that on purpose, so the app restarting at the home screen afterwards is expected. Granting it doesn't kill the app; the resume re-check picks it up.
- **App stuck on the splash screen after `pm clear` + `am start -W`?** The process record showed PID 0, meaning Android never started it. `am force-stop` and start again.
- **`permission_handler_android` needs compileSdk 37.** The build fails at `checkDebugAarMetadata` otherwise.
- **Testing "Open with" and Share from adb:**
  - `adb shell am start -a android.intent.action.VIEW -d content://media/external/file/<id> -t application/pdf --grant-read-uri-permission -n com.armaan730.pagewick.debug/com.armaan730.pagewick.MainActivity`. Find ids with `adb shell content query --uri content://media/external/file --projection _id:_data`.
  - For SEND, `--grant-read-uri-permission` does **not** cover `EXTRA_STREAM`: the grant only applies to the intent's data and ClipData, and real apps move the stream into ClipData for you, but `am start` doesn't. A SEND from adb without All files access therefore fails with "no access". Use VIEW to test imports.
  - A new file pushed with `adb push`/`dd` needs `am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/...` before MediaStore knows it.
- **"Intent verification failed … will be IGNORED in release builds" in logcat is harmless here.** Flutter 3.50 ignores *its own* settings (cached engine, Dart entrypoint, initial route) and deep links when an outside app starts the activity. `FileBridge` reads the file URI from the intent itself, which isn't affected.
- **`adb shell input draganddrop` doesn't start a Flutter drag.** Android holds for 400 ms (its long-press time) before moving, but Flutter's `LongPressDraggable` waits 500 ms (`kLongPressTimeout`), so the finger moves too soon and it's a scroll. Send the touches yourself: `input motionevent DOWN x y`, `sleep 0.9`, a few `MOVE`s, then `UP`, in one `adb shell "…"` call.
- **adb can't double-tap.** Each `input tap` starts a new process, so two taps land too far apart and count as two single taps. Test double-tap zoom by hand.
- **The first time the reader goes full screen, Android shows a "Viewing full screen" hint** over it. That's the system's, shown once per app.
- **`uiautomator dump` sometimes fails ("null root node") while the app starts**, and the old `/sdcard/ui.xml` is still there to be read by mistake. Delete it before each dump and retry.
- **A list tile's accessibility label can start with its progress value** (e.g. `6, field-guide-120.pdf …`, from the `LinearProgressIndicator`). Match on the file name, not the start of the label.
- **`/sdcard/…` and `/storage/emulated/0/…` are the same file.** `/sdcard` is a symlink. Compare paths only after `File.resolveSymbolicLinks()`.
- **Measuring performance:** `flutter test` has no profile mode (debug timings are meaningless), and `flutter drive --profile` hung on the phone without ever forwarding the VM service port. What works: build the test as an app (`flutter build apk --profile -t integration_test/perf_test.dart`), install it, start it with `am start`, and read the `PERF_RESULT` line from `adb logcat`. Android's `dumpsys gfxinfo` doesn't see Flutter's frames (they draw on their own surface); use `FrameTiming` instead.
- **Lazy lists only build visible rows**, so `uiautomator dump` can't see items below the fold. Filter or scroll to an item before checking for it.
- **`uiautomator dump` doesn't show `SelectableText`.** Take a screenshot instead.
- **Reading the app's log file:** debug builds allow `adb shell run-as com.armaan730.pagewick.debug cat files/logs/pagewick.log`.
- **`flutter test` on a device replaces the debug app with its test runner**, and writes the runner over `build/app/outputs/flutter-apk/app-debug.apk` too. Started by hand, the runner sits on the start-up screen waiting for the test tool. Run `flutter build apk --debug` again before installing the debug app.
- **`flutter test` on a device uninstalls the app afterwards**, taking All files access with it, and the app isn't installed yet when the run starts, so access can't be granted first. Install the debug APK yourself, grant access with `appops`, then run with `--no-uninstall` (see the header of `integration_test/reading_flow_test.dart`).
- **The emulator's `adb install` hung (both streamed and `--no-streaming`)** until it was cold-booted with `-no-snapshot-load`. A quick-boot snapshot can leave the package manager stuck.
- **Back after a jump returns to where you were**, and that includes the reader's toolbar arrow. An adb script that goes to a page and then taps Back once is still in the reader, back on the old page. Scroll with `input swipe` instead when a script needs to leave a document on a given page.
- **adb with `MSYS_NO_PATHCONV=1` needs Windows paths for local files** (`adb install 'C:\…pp.apk'`); `/c/Users/…` is passed through untouched and adb can't find it.
- **`sdkmanager` is now a thin wrapper around the new Android CLI** (`cmdline-tools/latest/bin/android.exe`). It splits `system-images;android-30;default;x86_64` into four unknown packages ("Package default not found"), and it fails with "Connection refused" while dl.google.com is unreachable. Use the CLI's own slash form: `android.exe sdk list --all`, then `android.exe sdk install system-images/android-30/default/x86_64`.
- **Merged accessibility labels:** a Settings section whose tiles share one `Semantics` node shows up in `uiautomator dump` as a single node, e.g. `content-desc="Updates&#10;Check for updates&#10;You have version 1.0.1"`. An exact match on "Check for updates" finds nothing. Match part of the label, or tap inside the node's bounds below the other tile.
- **Testing the updater on the emulator:** debug builds have it off (wrong app ID). Serve a fake release from this PC with `python -m http.server 8765 --bind 127.0.0.1` in a folder holding `latest.json` (shaped like GitHub's `releases/latest`, with `browser_download_url` on `http://10.0.2.2:8765/…` and `digest: "sha256:…"`) and the newer APK. Build both versions with `--dart-define=PAGEWICK_UPDATE_URL=http://10.0.2.2:8765/latest.json` and `--build-name 1.0.0 --build-number 1` (then `1.0.1`/`2`). The debug manifest allows cleartext HTTP for this. A wrong `digest` tests the refusal.
- **"Downloading… 100%" can sit for many seconds on the emulator:** the network (localhost) is faster than the emulated disk, so the file sink buffers and `close()` waits for the flush. The sheet shows "Checking the download…" at that point.
- **`ndk.abiFilters` in `build.gradle.kts` does nothing:** Flutter's Gradle plugin clears it and sets all its ABIs. To leave an ABI out, exclude its `lib/<abi>/**` at packaging (see the release block at the end of `build.gradle.kts`). Gradle also reported the old APK as up to date, so check `native-code` in `aapt2 dump badging`, not just the build log.
- **The release APK uses compressed native libraries** (`useLegacyPackaging = true`, so `extractNativeLibs=true`). Leaving the default doubles the download size (docs/decisions.md).

## pdfrx

See `docs/pdfrx-notes.md`. The biggest one: don't rebuild the `PdfViewer` widget on every page change, because each rebuild forces a relayout.

- **pdfrx 3.2.0's permission getters read the wrong bits.** `PdfPermissions.allowsPrinting` tests 16 and `allowsCopying` tests 4, but in the PDF spec (table 22) 4 is printing and 16 is copying. So use the raw `permissions` value (`PdfrxPdfService.allowsPrinting` does). pdfrx's own text selection uses `allowsCopying`, so on a PDF that forbids printing but allows copying, long-press selects text but shows no Copy menu (seen on `test_assets/no-printing.pdf`), and a PDF that forbids copying but allows printing can be copied. Not fixed in PageWick yet.
- **`PdfViewerController.invalidate()` throws before the viewer is ready** (it reaches its state with `!`). Check `isReady` first; a viewer that isn't ready paints everything when it first draws anyway.
- **`goToPage` zooms out to show the whole page, and `ensureVisible` counts the space under PageWick's bars as in view** (the bars sit over the viewer). To bring a spot into view at the reader's zoom, centre it: `controller.goTo(controller.calcMatrixFor(rect.center))` (`goTo` keeps it inside the document's edges).
- **Anything painted in `pagePaintCallbacks` goes through the page colour filter.** On Night the whole page is inverted, so a selection outline in the theme's dark green turns light, and a light one turns dark. The outline is two lines (light under coloured), so one of them shows on any page colour.
