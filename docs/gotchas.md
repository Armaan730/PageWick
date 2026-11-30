# Gotchas

Pitfalls hit so far, so they only cost time once.

## Tooling (Windows)

- **Git Bash rewrites Android paths.** In `adb push file /sdcard/Download/`, Git Bash turns `/sdcard/...` into `C:/Program Files/Git/sdcard/...`. Run `export MSYS_NO_PATHCONV=1` first, or use PowerShell.
- **`flutter test` fails with "No Visual Studio installation found".** `pdfrx` pulls in `pdfium_dart`, which compiles PDFium for the host machine before any test runs, even tests that don't touch pdfrx. Install Visual Studio 2022 with "Desktop development with C++" (also needed for Phase 13), or run tests on the emulator with `integration_test`.
- **Gradle fails with "Could not resolve …" or a plugin "was not found".** Usually `dl.google.com` (Google Maven) is unreachable. Check with `curl -I https://dl.google.com/dl/android/maven2/master-index.xml`, then just retry. Every successful attempt caches more, so the next try gets further.
- **`flutter doctor --android-licenses` doesn't work.** Install Android Studio → SDK Manager → SDK Tools → "Android SDK Command-line Tools (latest)".
- **The first debug launch on the emulator shows the Flutter logo for a while.** That's normal for debug (JIT) builds; profile and release builds start much faster.

## Flutter 3.50

- **Material is a package now.** Import `package:material_ui/material_ui.dart`, not `package:flutter/material.dart`. Older tutorials use the old import.
- **Localization delegates moved too.** Use `GlobalMaterialLocalizations.delegates` from `material_ui`, not the generated `AppLocalizations.localizationsDelegates` (which still points at the deprecated `flutter_localizations`). See `lib/app/app.dart`.
- **After editing an `.arb` file or a drift table, regenerate:** `flutter pub get` regenerates the strings, and `dart run build_runner build` regenerates `database.g.dart`. CI fails if the committed generated code is out of date.

## drift

- **`isNull` clashes in tests.** Both drift and `flutter_test` export `isNull`/`isNotNull`. In test files, import `package:drift/drift.dart` with `hide isNull, isNotNull`, or don't import it at all if you only need `drift/native.dart`.

## Emulator

- **Black screenshots from the emulator?** Its screen went to sleep. Run `adb shell input keyevent KEYCODE_WAKEUP` and `adb shell svc power stayon true`.
- **Reading the app's log file:** debug builds allow `adb shell run-as app.xpdf.xpdf cat files/logs/xpdf.log`.

## pdfrx

See `docs/pdfrx-notes.md`. The biggest one: don't rebuild the `PdfViewer` widget on every page change, because each rebuild forces a relayout.
