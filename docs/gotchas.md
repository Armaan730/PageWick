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

## pdfrx

See `docs/pdfrx-notes.md`. The biggest one: don't rebuild the `PdfViewer` widget on every page change, because each rebuild forces a relayout.
