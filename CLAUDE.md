# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

**PageWick** is a **public, open-source (MIT)** PDF reader built with Flutter + pdfrx (PDFium). It targets **Android first (minSdk 30 / Android 11)** and Windows later, from one codebase. Signed APKs go on GitHub Releases; there's no Play Store. The Dart package is `pagewick` and the **permanent app ID is `com.armaan730.pagewick`; never change it** (debug and profile builds add `.debug` and install beside it) (a new ID is a different app, and users would lose their library). "XPdf" was the working name: it survives only in this folder's name, in old docs/decisions entries and in PLAN.md.

Because the repo is public: check every new dependency's license is MIT-compatible, never commit personal data (emails, private PDFs, secrets), and keep ML Kit features optional behind interfaces (PLAN.md rule 10).

**`PLAN.md` is the source of truth.** It holds the agreed stack, architecture, design rules, database tables and a phase-by-phase plan (Phases 0–13), each with a "Learn first" list, tasks and a "Done when" checkpoint. Work one phase at a time and don't pull later-phase features forward. The user is new to Flutter, so explain Flutter/Dart concepts when they come up.

Current state: **Phase 5 is complete** (Recent upgrade, All PDFs tab, settings/imported copies/About, library backup and restore, database v2 with migration tests) and verified on the emulator, including backup → reinstall → restore. Phase 6 part A is done (two switchable styles, desk blotter by default and refined Material 3; Literata; screen transitions; see `lib/app/theme/`). Phase 6 part B (reader: top and bottom bars, page rail, Normal/Sepia/Night, page grid) and part C (icon from `tool/make_icon.py`, label "PageWick", paper-coloured start-up screen, Atkinson Hyperlegible for the Material style) are done and verified on the emulator. Phase 6 part D (accessibility test over every screen and dialog, 720 dp readable width on tablets and in landscape, TalkBack fixes in the reader) is done and checked on the user's phone, so Phase 6 is complete. Phase 7 is under way: done are the rename and the permanent app ID, the history scan (clean), release signing (key outside the repo, see `docs/releasing.md`), the `.debug` suffix for debug and profile builds, the end-to-end test, the release build checks on the phone, tablet and API 30 no-Play emulators, the repo files (README, CHANGELOG, CONTRIBUTING, SECURITY, issue forms), and an opt-in in-app updater (GitHub releases; verified on the emulator, including a refused tampered download). The release build is installed on the user's phone and the profile-mode numbers are in (docs/decisions.md, 2026-12-05). The user finished their hands-on phone checks, and **v1.0.0 was released on 2026-12-05** (tag `v1.0.0`, APK on GitHub Releases), so Phase 7 is complete. Phase 8 (v1.1 quick wins): bookmarks (database v3), favourites, Share PDF, Save page as image, Print (own Kotlin print adapter, not the `printing` package) and two pages side by side in landscape are done, checked on the emulator and on the user's phone (the "horizontal scroll option" is the existing One page at a time mode). **v1.1.0 was released on 2026-12-06** (tag `v1.1.0`) and reached the user's phone through the in-app updater, so Phase 8 is complete. Phase 9 (highlights and notes, stored in the app) is under way. Step 1 is done and checked on the emulator: database v4 (`annotations`), Highlight, Underline and Strikethrough in the text selection menu, drawn over the pages (`lib/features/annotations/`), and the reader split into `reader_screen.dart`, `reader_viewer.dart` and `reader_bars.dart`. Step 2 is done and checked on the emulator: sticky notes (note button in the bottom bar, then a tap on the page; icons are page overlays in `notes.dart`, editor in `note_editor.dart`). Step 3 is done and checked on the emulator: an Annotations tab in the contents sheet (`annotations_panel.dart`; tap to jump, filter by kind) and export as Markdown to Downloads or plain text to the share sheet (`annotation_list.dart`, `annotations_exporter.dart`). Step 4 is done and checked on the emulator: the pen (Draw button; one finger draws, two scroll and zoom through `InkInputLayer`; eraser, five colours, three widths; `ink.dart`, `pen.dart`, `draw_tools.dart`). Step 5 is done and checked on the emulator: tap a mark or stroke to select it, then recolour, comment or delete it (`selection.dart`, `SelectionTools` in `draw_tools.dart`, colours in `mark_colours.dart`); undo and redo for the open document through `AnnotationHistory` (every annotation change must go through it); a colour filter in the Annotations tab. Step 6 is done and checked on the emulator: restore merges annotations from a backup without duplicates (`library_backup.dart`), so Phase 9's features are all in. **v1.2.0 was released on 2026-12-06** (tag `v1.2.0`; the upgrade from v1.1.0 was checked first), so Phase 9 is complete. Phase 10 (image → PDF and scanner) is under way. Step 1 is done and checked on the emulator: New PDF in the home top bar, Android's photo picker (`pickImages` in `FileBridge.kt`), a screen showing each photo as its page with page size and quality (`lib/features/new_pdf/`), pages drawn by Flutter and encoded as JPEG with the `image` package, joined by `PdfService.writeJpegPdf`, saved to Documents/PageWick through MediaStore (`saveToDocuments`) and opened. Step 2 is done and checked on the emulator: tap a page for its tools (Rotate, Move earlier/later, Remove with Undo), hold to drag it, Add photos, and Back asks before discarding (`PhotoPage` in `page_setup.dart` carries each page's quarter turns). Step 3 is done and checked on the emulator: a Crop tool opens `crop_screen.dart` (drag corners, edges or the frame; TalkBack adjusts each edge), the crop kept as fractions of the upright photo in `PhotoPage.crop`. Step 4 is done and checked on the emulator: the camera scanner, Google's ML Kit Document Scanner through Play services (`DocumentScanner.kt`, `ScannerService` in `lib/core/platform/scanner_service.dart`, `NoScanner` without Play services); scanned pages land on the New PDF screen; ML Kit's usage logging is removed in `AndroidManifest.xml` and PageWick sends nothing (docs/decisions.md, 2026-12-07). Phase 10's features are all in. Phase 11 (page tools, saving, annotation export) is under way. Step 1 is done (unit tests only, no screen yet): the save pipeline, `DocumentSaver` in `lib/core/saving/` (temp file next to the original, re-open to check, backup folder with a `backup.json` holding a `LibrarySnapshot`, rename, media rescan, then `LibraryRepository.carryOver` moves the library data along a `PageMap`; Save as copy goes to Documents/PageWick). Every file PageWick changes must be saved through it. Step 2 is done and checked on the emulator: Organise pages from the reader's ⋮ menu (`lib/features/organise/`; reorder, turn, duplicate, delete; Save or Save as copy). pdfrx 0.10.0 can't rearrange a document's own pages (docs/pdfrx-notes.md), so `lib/core/pdf/page_arranger.dart` calls PDFium directly on pdfrx's worker (`PdfrxEntryFunctions.instance.compute`); `OpenedDocument.password` keeps the password in memory for saving. Step 3 is done and checked on the emulator: Extract or split pages in the reader's ⋮ menu (`lib/features/split/`; page ranges in `page_ranges.dart`, each new PDF through `DocumentSaver.saveCopy`) and Combine PDFs (`lib/features/combine/`; from the reader's ⋮ menu or New PDF on the home screen, which is now always a menu; `combinePdfs` in `page_arranger.dart`, saved through `DocumentSaver.saveNew`; the combined PDF has no password). Step 4 is done and checked on the emulator: Earlier versions (`lib/features/earlier_versions/`; Settings → Earlier versions of PDFs, and the reader's ⋮ menu when the file has some), restore through `DocumentSaver.restore` (the current file is backed up first, the version's library snapshot put back), Save as copy, Delete. "Backups" in Settings means the library zip, so this feature is called Earlier versions. Step 5 (the annotation export spike) is done, with tests only and no screen: PDFium writes the annotations (`writeAnnotatedPdf` in `lib/core/pdf/annotation_writer.dart`, on pdfrx's worker; Syncfusion not needed), each with its own appearance stream, highlights see-through rather than multiplied, positions shifted back by the page's visible-box corner, and PDFs that forbid annotating refused. pdf.js (Firefox) shows them all in the right places (docs/decisions.md, 2026-12-07); Acrobat is still to be checked by the user. Step 6 is done and checked on the emulator: *Save a copy with annotations* (reader ⋮ menu when there are annotations, and the Annotations list's Export menu) writes all of them into "Book (annotated).pdf" through `DocumentSaver.saveCopy(withAnnotations: false)` (`lib/features/annotations/annotated_copy.dart`; `PdfService.writeAnnotated`); the copy keeps bookmarks but not the rows, since the reader draws the file's own annotations. The reader now ignores pdfrx's target-less "links" (any commented annotation) when painting and tapping. Import of annotations from other apps (optional in PLAN.md) isn't done. **v1.3.0** (Phases 10 and 11, plus the reader crash fix and longer flings; no v1.2.1 hotfix) was released on 2026-12-07 (tag `v1.3.0`), so Phases 10 and 11 are complete. Its scanner failed in the release build only (R8 full mode removed a constructor ML Kit creates by reflection; `android/app/proguard-rules.pro` keeps it, docs/gotchas.md), so **v1.3.1** fixes it, checked in the release build on the user's phone. Phase 12 (OCR) is next. The per-phase tags were never made; releases are tagged `vX.Y.Z` instead.

## Working rules

- **Never `git commit`, `git push` or `gh repo create` until the user explicitly says so**, even though PLAN.md checkpoints say "commit, tag, push". Leave changes uncommitted and say what's ready.
- When a decision deviates from PLAN.md, record it in `docs/decisions.md` (newest first). Add new pitfalls to `docs/gotchas.md`.
- Before relying on a pdfrx API, check `docs/pdfrx-notes.md`. It lists which names really exist in 3.2.0. Some names in PLAN.md don't (e.g. `enableRenderAnnotations` → `annotationRenderingMode`).

## Commands

Flutter 3.50.1 is in `%USERPROFILE%\flutter\bin`. If a shell doesn't have it on PATH: `export PATH="$HOME/flutter/bin:$PATH"`.

```bash
flutter pub get
flutter analyze                      # must be clean at every checkpoint
flutter test --timeout 30s           # all tests, on this PC (the timeout stops hung tests early)
flutter test test/widget_test.dart --plain-name "<test name>"   # single test
flutter test integration_test/all_tests.dart -d emulator-5554   # the same tests, inside the app on a device
flutter test integration_test/reading_flow_test.dart -d emulator-5554 --no-uninstall   # end-to-end; setup in its header
flutter build apk --release          # signed only if android/key.properties exists; see docs/releasing.md
flutter gen-l10n --no-nullable-getter --format   # after editing lib/l10n/app_en.arb (no l10n.yaml on purpose, see docs/gotchas.md)
dart run build_runner build          # after changing a drift table (commit the .g.dart)
dart run drift_dev make-migrations   # after bumping schemaVersion (saves drift_schemas/)
flutter build apk --debug
flutter run -d emulator-5554         # emulator must be running

# Start the emulator (AVD with a Play image, API 37)
"$LOCALAPPDATA/Android/Sdk/emulator/emulator.exe" -avd Medium_Phone_API_37.0 -gpu swiftshader_indirect

# Regenerate the sample PDFs (needs reportlab + pypdf)
python tool/make_test_pdfs.py test_assets
python tool/make_test_pdfs.py test_assets --large   # also the 1000-page book (git-ignored)

# Redraw the launcher icon (edit the shapes in the script, never the XML)
python tool/make_icon.py --preview icon.png         # preview needs Pillow

# Phone performance check (see the header of integration_test/perf_test.dart)
flutter build apk --profile -t integration_test/perf_test.dart
```

Environment caveats (details in `docs/gotchas.md`):
- **`flutter test` needs Visual Studio Build Tools 2026 ("Desktop development with C++")**, installed 2026-12-01: pdfrx's `pdfium_dart` compiles a small C library for the host before any test runs. Keep pdfrx behind `PdfService` so screens can be tested with `FakePdfService`. Add each new test file to `integration_test/all_tests.dart` too, so the suite can also run on a device.
- **The emulator crashes with GPU rendering here.** Start it with `-gpu swiftshader_indirect`.
- **Google Maven (`dl.google.com`) is unreliable from this network.** Gradle failures like "Could not resolve…" or "plugin was not found" are usually this. Retry; each attempt caches more. That's why AGP 9.2.1, Kotlin 2.3.21 and Gradle 9.6.0-bin are pinned to versions already in the local Gradle cache. Don't bump them casually.
- **In Git Bash, set `MSYS_NO_PATHCONV=1` before `adb push/shell` with `/sdcard/...` paths**, otherwise they get rewritten to Windows paths.
- Android Studio's SDK cmdline-tools aren't installed yet, so `flutter doctor --android-licenses` fails.

## Flutter 3.50 specifics

- **Material is a package now.** Import `package:material_ui/material_ui.dart`, not `package:flutter/material.dart`. Most tutorials and examples use the old import.
- pdfrx must be initialised in `main()` with `await pdfrxFlutterInitialize();` after `WidgetsFlutterBinding.ensureInitialized()`.

## Architecture (planned in PLAN.md; build it phase by phase)

The big ideas that span many files:

- **Platform seam: `DocumentSource` interface** (`lib/core/platform/`). Android implements it with a Kotlin `FileBridge` over MethodChannel/EventChannel. Windows (Phase 13) implements it with plain paths. Screens never call platform code directly.
- **File access model:** All files access (`MANAGE_EXTERNAL_STORAGE`) and opening by **real path**.
  - Only `content://` shares that can't be resolved to a path (Gmail, WhatsApp, Drive) are copied into `filesDir/imported/`, never the cache.
  - The Kotlin side pulls the cold-start intent and pushes `onNewIntent` files. A consumed-intent flag prevents re-opening after the activity is recreated.
- **Document identity = SHA-256 of the file**, computed in a background isolate. It's reused when path, size and mtime are unchanged. Library data (last page, bookmarks, annotations, OCR) is keyed by that hash in drift, and the rows move to the new hash whenever PageWick saves a file.
- **`PdfService` wraps pdfrx** for everything except the viewer widget: open, metadata, outline, thumbnails, text-layer check, and later page ops and saving. Use one shared `PdfDocumentRef` per open file. Run thumbnails and OCR at low priority, because PDFium work likely runs on a single worker.
- **State: Riverpod 3 `Notifier`/`AsyncNotifier`, no codegen; plain `Navigator`.**
  - Never `watch` whole reader state in the widget that builds `PdfViewer`, because every `PdfViewer` rebuild forces a relayout. Use `select`, or isolate small changing widgets (page counter, bars).
- **Annotations live in the database** and are drawn as an overlay in PDF page coordinates. Writing them into the PDF is a separate export (Phase 11).
- **No network except the opt-in update check** (`lib/features/updates/`, decided 2026-12-03): INTERNET and REQUEST_INSTALL_PACKAGES are declared for it alone. It asks first, then checks GitHub's releases API at most once a day, verifies the APK's size and SHA-256, and installs through Android's PackageInstaller (`UpdateInstaller.kt`). It's enabled only in the release app ID or with `--dart-define=PAGEWICK_UPDATE_URL`. Nothing else may go online: re-check the merged release manifest after adding any dependency, and keep ML Kit on bundled models. The one exception is the Document Scanner, which only exists through Play services: its usage logging (`com.google.android.datatransport`) is removed in `AndroidManifest.xml`, and that must survive every Google library update (docs/gotchas.md). Links open externally via `url_launcher`, which needs `<queries>` entries.
- **Safe writes (Phase 11+):** write a temp file next to the original, re-open it to verify, back up the original to `filesDir/backups/`, then rename over the original.

## Repo layout notes

- `docs/`: `pdfrx-notes.md` (verified pdfrx 3.2.0 API, emulator results from the Phase 0 spike), `decisions.md`, `gotchas.md`.
- `test_assets/`: small synthetic PDFs (long with links, encrypted with password `xpdf123`, truncated, fake). See its README for what's still missing from the corpus. `test_assets/large/` and `test_assets/private/` are gitignored.
- `.gitattributes` marks `*.pdf` and other binaries as binary. The user's `core.autocrlf=true` would otherwise corrupt PDFs on checkout.
