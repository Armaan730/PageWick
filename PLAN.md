# Pagewick — Build Plan (Flutter + pdfrx, Android first, Windows later)

## Context

**Pagewick** is a **public, open-source PDF reader**: MIT-licensed source on GitHub, with signed APKs published on GitHub Releases for anyone to install. It ships on Android first, with Windows support added later. The code, folder and app ID still use the old working name **XPdf**; wherever this plan says "XPdf", read "Pagewick". The actual rename happens in Phase 7, after a full name check.

> **Changed 2026-11-30:** the plan was first written for personal use only. Going public adds a public repo, a license, repo and release hygiene, CI, a final name and app ID, and support for devices and users other than you. Those changes are marked **(public)** below.

**Why Flutter + pdfrx:** one Dart codebase covers Android now and Windows later. pdfrx bundles PDFium, the PDF engine Chrome uses, so rendering, text search and selection behave the same on both platforms.

### Decisions (agreed 2026-11-29, release model changed 2026-11-30)

| Topic | Decision |
|---|---|
| Release **(public)** | **Public app, distributed as signed APKs on GitHub Releases.** No Play Store: Google Play restricts All files access and PDF readers are often refused, which would force a rework of file access. Users install by sideloading and get updates through the opt-in check in the app. F-Droid is possible later only if the closed ML Kit parts can be left out of a build. |
| License **(public)** | **MIT.** Compatible with pdfrx (MIT), PDFium (BSD-3/Apache-2.0) and the closed Google ML Kit libraries. Every dependency must allow redistribution in an open-source app; check its license before adding it. |
| Name **(public)** | **Pagewick** (chosen 2026-11-30): *page* + *wick*, reading by candlelight. A quick web search found no app or brand with that name. "XPdf" stays as the working name in code until Phase 7, because Xpdf is an established open-source PDF project. Phase 7 runs the full name check, then renames the code and sets the permanent application ID (for example `io.github.<your-username>.pagewick`). |
| v1 scope | Viewing, plus **text search**, **select & copy**, and **table of contents** |
| Look | Build on plain Material 3. A dedicated **Design phase** chooses and applies the final look (the "desk blotter" idea is one candidate). |
| Experience | New to Flutter. Every phase has a "Learn first" list, and `docs/gotchas.md` collects pitfalls as you hit them. |
| Testing | Android Studio emulator day to day, **real phone** at every checkpoint. **(public)** Before each release, also an emulator matrix: API 30 (oldest supported), the latest API, a tablet, and one device without Google Play services. |
| File access | **All files access** (`MANAGE_EXTERNAL_STORAGE`). Files are opened by real path, as on Windows. Only shares from Gmail, WhatsApp or Drive are copied into the app. |
| Minimum Android | **Android 11 (API 30)**, the version that introduced All files access. No testing on older versions. |
| Highlights & notes | Stored **in XPdf's database** and drawn over the page. A separate "Export annotated copy" writes them into a real PDF later. |
| Later features | Highlights & notes, image → PDF / scanner, page tools, OCR |
| Version control **(public)** | Git plus a **public** GitHub repo. Commit to `main`, tag each phase. The repo can stay private until the name is settled and the history has been checked, then goes public, no later than the v1.0 release. Outside pull requests are welcome but not expected. |
| Pace | Part-time, about 10–15 h/week |

### Facts checked on 2026-11-29 (re-check in Phase 0)

**Confirmed from pdfrx and Flutter pages:**
- pdfrx **3.2.0** requires **Flutter 3.50 / Dart 3.14+**.
- Platforms: Android, Windows, iOS, macOS, Linux and Web.
- pdfrx has:
  - `PdfViewer.file/.data/.asset/.uri`, `PdfViewerController`, `PdfViewerParams`
  - `PdfPageView` (for thumbnails)
  - `PdfTextSearcher` and text selection
  - `loadOutline` (table of contents) and `passwordProvider`
  - `PdfPage.render` and `pageImageColorFilter`
  - Page rearrange and combine, image import, and `saveTo()` (new in 3.2.0)
- pdfrx **cannot create annotations** (issue #545 is open).
- Building for Windows needs **Developer Mode**.
- Flutter's minimum Android version is API 24.

**Unverified pdfrx names** (confirm in the Phase 0 spike before relying on them): `paging`, `FacingPagesLayout`, `documentToLocal`, `loadStructuredText`, `enableRenderAnnotations`, `releaseCachedImages`, and how to start a search from the current page.

---

## Architecture (set up in Phase 1, used by everything after)

### Stack

| Area | Package |
|---|---|
| UI | Flutter 3.50.x stable, Material 3 |
| State | `flutter_riverpod` **3.x**, using only `Notifier`/`AsyncNotifier` with no code generation. Ignore 2.x tutorials that use `StateNotifier`. |
| Navigation | Plain `Navigator` and `MaterialPageRoute`. Three screens don't need a router package. |
| Library data | `drift` (SQLite, also works on Windows). Commit the generated `.g.dart` files. |
| Settings | `shared_preferences` |
| Small helpers | `permission_handler` (All files access), `wakelock_plus` (keep screen on), `url_launcher` (open links), `path_provider` (app folders), `crypto` (file hash, run in a background isolate) |

### Folder layout (repo root)
```
android/app/src/main/AndroidManifest.xml   # permissions, intent filters, deep-link opt-out, <queries>
android/app/src/main/kotlin/.../MainActivity.kt   # incoming intents (pull on cold start + push on new intent)
android/app/src/main/kotlin/.../FileBridge.kt     # resolve content:// → path, copy shares (EventChannel progress), MediaStore "all PDFs" query
lib/
  main.dart                 # global error capture → local log
  app/                      app.dart, theme/tokens.dart, theme/app_theme.dart
  core/
    platform/               document_source.dart (interface), android_document_source.dart
    storage/                database.dart, tables.dart, settings_store.dart
    pdf/                    pdf_service.dart (wraps pdfrx: open, metadata, outline, thumbnails, text-layer check; later save/page ops)
    util/                   file_hash.dart, logger.dart, result.dart
  features/
    library/                home_screen.dart (Recent | All PDFs | Folders), folder_browser.dart, library_repository.dart
    reader/                 reader_screen.dart, reader_controller.dart, widgets/ (top_bar, page_indicator, go_to_page_dialog)
    thumbnails/  outline/  search/  settings/
  l10n/                     app_en.arb (all UI strings, so translations can be added later)
test/  integration_test/
test_assets/                # small sample PDFs that may be redistributed (committed; sources listed in its README)
test_assets/large/  test_assets/private/   # gitignored (big files, your own PDFs)
docs/                       pdfrx-notes.md, decisions.md, gotchas.md, test-checklist.md
.github/                    workflows/ci.yml, ISSUE_TEMPLATE/, pull_request_template.md, dependabot.yml   (public)
README.md  LICENSE  CHANGELOG.md  CONTRIBUTING.md  SECURITY.md  PRIVACY.md   (public)
```

### Key design rules

1. **File access.**
   - On first launch, an onboarding screen asks for **All files access**; `permission_handler` opens the system screen.
   - From then on, files are opened by **real path** with `PdfViewer.file`. There's no copying, and later saves can write back directly.
   - **Shares and "Open with"** arrive as `content://` URIs. Kotlin first tries to turn the URI into a real path, which works for the Files app and Downloads. If that fails, as with Gmail, WhatsApp and Drive, it copies the file into `filesDir/imported/`. The copy runs on an IO thread, checks free space first, and reports progress through an EventChannel.
   - Imported copies live in app storage, not cache, so Android never silently deletes them.
   - **(public) The app still works without the permission.** Some users will refuse All files access. Files opened from other apps ("Open with", shares) arrive as `content://` URIs and are imported, which needs no permission. Only the folder browser, All PDFs and saving back over originals need it; those screens explain why and offer to grant it.
   - **Why a `DocumentSource` interface:** Windows will implement the same interface with plain paths, and screens never touch platform code.

2. **Document identity.** Each document's key is the **SHA-256 of the whole file**, computed in a background isolate.
   - Lookups go by path first. If size and modified time are unchanged, the stored hash is reused; otherwise the file is hashed again.
   - Moving or renaming a file keeps its last page, bookmarks and highlights.
   - Whenever XPdf saves a file (Phase 11+), its rows move to the new hash.

3. **One open document per file.** Use one `PdfDocumentRef` shared by `PdfViewer` and `PdfService`.
   - pdfrx most likely sends all PDFium work through a single worker (unverified). If so, thumbnails and OCR compete with on-screen rendering, so run them at low priority and throttle them.
   - Always dispose thumbnail images and documents when done.

4. **`PdfService` wraps pdfrx for everything except the viewer widget**: open, metadata, outline, thumbnails, a text-layer check, and later page operations and saving. Screens use `PdfViewer` directly.

5. **Riverpod rebuild rule.** Never `watch` the whole reader state in the widget holding `PdfViewer`.
   - Watch with `select`, or put small changing parts such as the page indicator in their own widgets.
   - Use `ref.read` in callbacks and `ref.watch` in `build`.

6. **Privacy: no network, except an opt-in update check.**
   - *Changed 2026-12-03 (docs/decisions.md):* INTERNET is declared for one purpose, the update check, which is off until the user agrees and talks only to GitHub's releases API. Nothing else may use the network.
   - **Check the merged release manifest after every new dependency**: no new permissions, and no library that phones home (ML Kit must use bundled models).
   - Links open in the browser through `url_launcher`, which needs an `https` `<queries>` entry.
   - **(public)** Updates come from GitHub Releases, through the in-app check or by downloading them from the releases page.
   - **(public)** Logs never contain document text or passwords. File names in logs are shortened, and "Share logs" shows the log before it is shared.
   - **(public)** `PRIVACY.md` states all of this plainly: what the update check sends, no data collected, everything else stays on the device.

7. **Android manifest specifics.**
   - Turn off `flutter_deeplinking_enabled`, so incoming files never get treated as app routes.
   - Keep the default `singleTop` launch mode.
   - Intent filters cover `VIEW` for `application/pdf` **and** `application/octet-stream`, plus `SEND`. Confirm octet-stream files by checking for the `%PDF-` header.
   - Mark an intent as consumed so recreating the app doesn't reopen an old share.

8. **Debug and release side by side.** The debug build uses `applicationIdSuffix ".debug"`, so it installs beside the release build without clashing.

9. **Safe writes (Phase 11+):**
   - Write `name.pdf.pagewick-tmp` in the same folder and re-open it to verify.
   - Copy the original to `filesDir/backups/`, then rename the temp file over the original.
   - "Save as copy" is always available.

10. **(public) Google-only parts are optional.** ML Kit (scanner, OCR) is closed source and needs Google Play services, which some phones don't have.
    - Put each behind an interface (`ScannerService`, `OcrService`). Check at runtime whether Play services is present, and hide the feature with a short explanation if not.
    - Keep this separation clean so a later build without ML Kit (for example for F-Droid) only has to swap the implementation.

11. **(public) Every PDF is untrusted input.** Strangers will open files you've never seen. PDFium is hardened by Chrome's fuzzing, so the main defence is staying current: take pdfrx releases that update PDFium promptly. Never crash on a bad file; show the error screen instead.

### Database tables (drift)

**`documents`:**
- hash (PK), path, sourceKind (`path` | `imported`), displayName, sizeBytes, mtime, pageCount
- hasTextLayer, isEncrypted, lastOpenedAt, lastPage, lastZoom, scrollMode, thumbPath, isFavorite

**`app_state`:** `lastOpenDocHash`, `wasReading` (used to restore after the app is killed)

**Added later:**
- `bookmarks` (Phase 8)
- `annotations` (Phase 9)
- `ocr_pages` (Phase 12)

Every table keyed by page number gets remapped when page tools reorder or delete pages.

---

## Phases

Each phase ends with a **checkpoint**:
- `flutter analyze` and `flutter test` are clean, and **(public)** the GitHub Actions CI run on `main` is green.
- The phase's checklist has been run on the **real phone**.
- The merged release manifest has been checked.
- Work is committed to `main`, tagged `phase-N`, and pushed.

### PART A — v1: the reader (Phases 0–7, ≈ 16–20 weeks)

#### Phase 0 — Setup, learning and a pdfrx spike (2–3 weeks)
**Learn first:**
- Dart language tour: null safety, async/await, classes
- Flutter's "Your first Flutter app" codelab
- Widgets and layout (Row, Column, Stack), hot reload vs full restart

**Tasks:**
1. Turn on **Windows Developer Mode** yourself in Settings → System → For developers. Windows builds need it, and it's harmless for Android builds.
2. Install **Flutter 3.50.x stable** in `C:\src\flutter` (no spaces) and add it to PATH. Install **VS Code** with the Flutter extension; keep Android Studio for the SDK, emulator, and Kotlin editing (open `android/` there as its own project).
3. Run `flutter doctor` and `flutter doctor --android-licenses` until everything is green, except Windows desktop.
4. Set up devices:
   - Emulator: API 30 or newer, with Google Play image.
   - Phone: turn on USB debugging, confirm it appears in `flutter devices`, and confirm Google Play services is present (needed for ML Kit later).
5. Git: `git init`, plus a `.gitignore` that covers `test_assets/large/`, `test_assets/private/`, `key.properties` and `*.jks`. **(public)** Then:
   - **Before the first push,** set `git config user.email` to your GitHub "noreply" address (GitHub → Settings → Emails), because commit emails become public. Existing commits made with your personal email need re-authoring before they're pushed.
   - Create the repo with `gh repo create` (private until the name is settled, then public; see the Decisions table) and push.
   - Add `LICENSE` (MIT), a short `README.md` saying the app is in early development, and turn on Dependabot alerts and secret scanning in the repo settings.
6. Create the project with `flutter create --org app.xpdf --project-name xpdf --platforms=android .`. Set `minSdk = 30`. Run it on the emulator and the phone. **(public)** The `app.xpdf` ID is temporary; the permanent ID is chosen with the name in Phase 7.
7. **pdfrx spike** (throwaway branch):
   - Add `pdfrx: ^3.2.0` and show a PDF by path. The first build downloads PDFium, so it needs network.
   - Read pdfrx's **example viewer app** on GitHub, which shows thumbnails, outline, search and text selection, and copy its patterns.
   - Confirm every "unverified" API name above, plus go-to-page, zoom, fit, paging, rotation and character boxes for text.
   - Record findings in `docs/pdfrx-notes.md`.
8. **Start the sample corpus** with a small text PDF, a long book, a scanned file, an encrypted file, one with an outline, and one with links. Add the rest over time: mixed page sizes, Hindi, Arabic, forms, corrupt, and a file of 200 MB or more in `large/`. **(public)** Committed samples must be generated by `tool/make_test_pdfs.py` or be public domain, with the source listed in `test_assets/README.md`. Your own PDFs go only in `private/`.

**Done when:** the spike PDF scrolls and zooms on the emulator and the phone, `pdfrx-notes.md` is written, and the repo is pushed.

#### Phase 1 — App skeleton (1 week)
**Learn first:** Riverpod 3 (`Provider`, `Notifier`, `ref.watch`/`ref.read`), `Navigator` push/pop, drift basics.

**Tasks:**
- Create the folder layout and add the stack packages, pinned in the committed `pubspec.lock`.
- Theme: Material 3 light and dark from a single seed colour, with every colour, font and spacing value in `tokens.dart`.
- Add the drift database with `documents` and `app_state` plus migration v1, and a `SettingsStore` for theme.
- Add a `Result` type and one app-wide error widget, so failures never show a red error screen.
- Send `FlutterError.onError` and `PlatformDispatcher.instance.onError` to a rolling local log file.
- Create `docs/gotchas.md` and `docs/decisions.md`.
- **(public) Strings in one place:** set up `flutter gen-l10n` with `lib/l10n/app_en.arb` and use it for every UI string from the start. English only for now, but volunteers can add translations later without code changes.
- **(public) CI:** `.github/workflows/ci.yml` runs `flutter analyze`, `flutter test` and `flutter build apk --debug` on every push and pull request. GitHub's Linux runners can build PDFium for tests, so CI runs the tests even while this PC can't (no Visual Studio).

**Done when:** the app launches to an empty home screen, the theme setting persists, a forced error is logged instead of crashing, and the first CI run is green.

#### Phase 2 — File access and opening (2–2.5 weeks)
**Learn first:** MethodChannel and EventChannel (Dart ↔ Kotlin), Android intents, permissions on Android 11+. Remember that hot reload doesn't pick up Kotlin or manifest changes.

**Tasks:**
- **Onboarding:**
  - An All files access request with a plain explanation, re-checked whenever the app resumes.
  - A "permission denied" state that offers to open Settings.
  - **(public)** "Not now" is allowed. Without the permission, the app still opens files from other apps (rule 1); the folder browser shows an explanation and a grant button instead of a list.
- **Folder browser:**
  - Lists folders and PDFs under internal storage (and the SD card, if present) using `dart:io`.
  - Sort by name or date; hide `Android/data`.
- **Kotlin `FileBridge` and `MainActivity`:**
  - `getInitialIntent()` lets Dart pull the cold-start file; `onNewIntent` pushes files that arrive while the app is running.
  - The consumed-intent flag, set in `savedInstanceState`.
  - `resolvePath(uri)`.
  - `importCopy(uri)`, with progress over the EventChannel and a free-space check.
  - The manifest items from design rule 7.
- **Opening pipeline** (`OpenDocumentUseCase`):
  1. Get a path (direct or imported).
  2. Hash it, or reuse the stored hash.
  3. Upsert the database row.
  4. Check whether the file has a text layer (sample the first few pages).
  5. Open the reader.
- **Password PDFs:** `passwordProvider` with a dialog. Ask again on a wrong password, go back on cancel, and **never store passwords**.
- **Error screens:** not a PDF, corrupt, missing file, no permission, out of space.
- **Tests:** hash unit tests and the open pipeline with a fake `DocumentSource`.

**Done when:** on the phone, a PDF opens from the folder browser, from Files → Open with, from Downloads, and from a Gmail, WhatsApp and Drive share. Every corpus file either opens or shows the right error, a 200 MB share shows copy progress, and **(public)** with All files access refused, "Open with" and shares still work.

#### Phase 3 — Core viewer and daily-use build (2.5–3 weeks)
**Learn first:** `PdfViewerController`, how pdfrx handles gestures, `SystemChrome` for full screen, widget lifecycle and `dispose`.

**Tasks:**
- `ReaderScreen` with `PdfViewer.file` and a `ReaderController` (Riverpod) holding page, zoom, mode and bar visibility. Follow rule 5.
- Continuous vertical scroll by default, plus single-page mode.
- Pinch zoom, double-tap zoom (tap again to reset), fit-to-width and fit-to-page.
- Top bar with file name and `12 / 240`, a go-to-page dialog, and pdfrx's built-in scroll thumb.
- **Links:**
  - Internal links jump to the page.
  - Web links ask "Open in browser?" and then open via `url_launcher`.
  - Back steps through followed links before leaving the reader.
- **Table of contents:** `loadOutline` shown as an expandable tree, with "No contents" when there's none.
- Full screen: tap to show or hide the bars, using immersive mode. Keep the screen on while reading, with a setting to turn it off.
- **Resume:**
  - Save the last page, zoom and mode (debounced, and when the app goes to the background).
  - Reopen at that position.
  - A minimal home screen lists recent files (name and progress).
- **After the app is killed:** a cold start with no incoming file reopens `lastOpenDocHash`. Test with Developer options → "Don't keep activities" and `adb shell am kill app.xpdf`.
- View-only rotation only if the Phase 0 notes show pdfrx supports it; otherwise move it to Phase 8.

**Done when:** you can use XPdf as your **daily reader**. A 1000-page book scrolls smoothly on the phone, the first page appears in about 1 s, links and the table of contents work, and reading resumes after the app is killed.

#### Phase 4 — Thumbnails and text (2–2.5 weeks)
**Tasks:**
- **Thumbnails:** a grid from `PdfPageView`, rendered lazily at low priority (rule 3), with the current page highlighted. Tap to jump.
- **Search:**
  - `PdfTextSearcher`, with all matches highlighted, a `3 / 27` counter and next/previous.
  - Ignores case, can be cancelled, and is capped at `maxResults`.
  - If `hasTextLayer` is false, the message is "This looks like a scanned PDF — no searchable text". That message is the hook for OCR later.
- **Select & copy:**
  - Long-press to select, with handles.
  - Menu: Copy, Select all, Share text.
- **Document info sheet:** title, author, pages, size, path, and whether the file is imported or opened in place.
- Test Hindi and Arabic samples and record the results in `decisions.md` (pdfrx issue #431 covers Arabic diacritics).

**Done when:** search and copy work on text PDFs, including at high zoom, scanned PDFs show the clear message, and thumbnails don't stutter while scrolling.

#### Phase 5 — Library and settings (2 weeks)
**Tasks:**
- **Home tabs:**
  - **Recent:** first-page thumbnail, name, progress, time. Swipe to remove.
  - **All PDFs:** a Kotlin MediaStore query for every PDF on the device, possible thanks to All files access. Shows a search box and sort options, and refreshes on pull.
  - **Folders:** the Phase 2 browser.
- **Missing files:** if a recent file's path is gone, offer to remove the entry, or "Locate…", which re-links it by hash.
- **Imported copies:** a manager showing each copy's size, with delete.
- **Settings:**
  - Theme
  - Default scroll mode and zoom
  - Keep screen on
  - Clear recents
- **Library backup and restore:** export or import the database and thumbnails as a single `.zip` to Downloads.
- **About screen:** version, open-source licenses (`showLicensePage`), and "Share logs".
  - **(public)** Add a link to the GitHub repo, the issue tracker and `PRIVACY.md`, opened in the browser.
  - **(public)** Register PDFium's license with `LicenseRegistry`. It's native code, so it doesn't appear on the licenses page automatically.

**Done when:** every PDF on the phone is listed, the library survives a backup → reinstall → restore cycle, and database migration tests pass.

#### Phase 6 — Design phase (1.5–2 weeks)
**Tasks:**
1. Make **2 mockups** (desk blotter vs refined Material 3) and pick one together **before** any styling code.
2. Apply the choice through `tokens.dart`: colours (light and dark), typography (bundled font files), shapes and spacing.
3. Restyle the home screen, reader bars, thumbnails, search, sheets and dialogs.
4. **Custom page rail**, if the chosen direction includes it: drag along the edge, with a page bubble and mini thumbnail, and throttled rendering. Otherwise restyle pdfrx's built-in thumb.
5. **Page reading modes** via `pageImageColorFilter`: normal, night (inverted), sepia.
6. App icon with an adaptive icon (`flutter_launcher_icons`) and app label. Android 12+ provides the splash screen on its own. **(public)** Design the icon and label for **Pagewick**, for example a candle flame on a page in the brass and green colours, so they match the Phase 7 rename.
7. Short, purposeful transitions.
8. **Accessibility for XPdf's own controls:**
   - TalkBack labels
   - Text scaling up to 200%
   - 4.5:1 contrast
   - Touch targets of at least 48 dp

   Reading the PDF content aloud is out of scope.

**Done when:** every screen matches the chosen direction in light and dark, a TalkBack pass over the controls is clean, and **(public)** the layouts work on a tablet and in landscape.

#### Phase 7 — Hardening and the first public release, v1.0 (2.5–3 weeks)
**Tasks:**
- **(public) Rename to Pagewick and set the permanent app ID, before anything else in this phase:**
  - Check "Pagewick" on GitHub, Google Play, F-Droid and a trademark search (WIPO Global Brand Database). If it's taken, fall back to Readwick or Mekuri.
  - Set the permanent application ID, for example `io.github.<your-username>.pagewick`. **It can never change after v1.0**, because Android treats a new ID as a different app, and users would lose their library.
  - Rename the label, Kotlin package, docs, temp-file suffix (rule 9) and repo. GitHub redirects the old repo URL.
- **Profile mode** (`flutter run --profile`) with DevTools:
  - Scrolling at 60 fps or better
  - Memory flat over a 1000-page scroll
  - Cold start under 1.5 s
  - Fix anything over budget: render scale, cached image release, thumbnail size.
- Run the full corpus on the phone and on the **(public)** emulator matrix from the Decisions table (API 30, latest API, tablet, no Play services).
- **Integration tests** (`integration_test`): push sample files with `adb`, then open by path → go to page → search → table of contents → kill → resume.
- **Release signing:**
  - Generate a keystore and keep `key.properties` out of git.
  - **Back up the keystore off this PC.** **(public)** Losing it now hurts everyone: no user could install an update without uninstalling first and losing their library.
  - **(public)** Sign release APKs on this PC, not in CI, so the keystore never leaves it. CI only builds unsigned and debug APKs.
- Run `flutter build apk --release` and install it on the phone. Confirm the merged manifest has **no INTERNET**.
- **(public) Repo and release hygiene:**
  - `README.md`: what the app does, screenshots, install steps (allow installs from unknown sources), the signing certificate's SHA-256 fingerprint so users can verify the APK, build-from-source steps, and known limitations.
  - `CHANGELOG.md`, `CONTRIBUTING.md` (how to build, code style, "open an issue before a big PR"), `SECURITY.md` (report problems privately through GitHub's private vulnerability reporting), `PRIVACY.md`.
  - Issue templates for bugs and feature requests. The bug template asks for device, Android version and app version, and warns: **never attach a private PDF**; share a sample or describe it.
  - Before making the repo public, scan the whole history for secrets, private PDFs and personal details. Nothing deleted later disappears from a public repo's history.
- **(public) Publish:** make the repo public, then create GitHub release `v1.0.0` with the signed APK, its SHA-256 checksum, and the changelog notes. Use **semantic versioning**, and increase `versionCode` with every release.

**Done when:** you've read on the release build for several days with no crashes, and **(public)** a fresh install from the GitHub release works on the phone and on the API 30 emulator.

---

### PART B — Feature-rich Android (Phases 8–12, ≈ 14–19 weeks)

**(public) Releases:** each phase in Part B ends in a GitHub release (v1.1, v1.2, …). Builds that need wider testing go out first as GitHub pre-releases. A database migration must never lose a user's library; test the upgrade from the previous release before publishing.

**Why this order:** highlights are your top want and, stored in the database, low-risk, so they come right after the quick wins. The scanner is quick because ML Kit does most of the work. All PDF-writing work (page tools, saving over originals, exporting annotations) sits in one phase so the save pipeline is built once. OCR comes last because it builds on search and on PDF writing.

#### Phase 8 — v1.1 quick wins (1.5 weeks)
- **Bookmarks:** a `bookmarks` table, a toggle in the top bar, and a Bookmarks tab beside the table of contents.
- **Favourites** on the home screen.
- **Two-page spread** in landscape, and a horizontal scroll option.
- **Print** (`printing` package), **Share** the PDF, and **export the current page as PNG**.
- View rotation, if it was deferred from Phase 3.

#### Phase 9 — Highlights and notes, stored in the app (3–4 weeks)
- **`annotations` table:** id, docHash, page, type (highlight / underline / strike / note / ink), colour, geometry in **PDF page coordinates**, quoted text, note text, timestamps.
- **Overlay painter** above each page, converting PDF coordinates to screen coordinates with pdfrx's coordinate helpers, so it stays aligned at any zoom.
- **Text markup** from selection. Character boxes are merged into line rectangles; the API names come from the Phase 0 notes.
- **Sticky notes:** tap to place, with an icon and editable popup text.
- **Freehand ink:** pen width and colour, an eraser, and smoothed strokes.
- **Editing:** tap an annotation to select it, recolour it, edit its note or delete it. Undo/redo during the session.
- **Annotations panel:** list by page with quoted text, tap to jump, filter by type or colour. Export as Markdown or text notes.
- Annotations are included in library backup and restore.
- **Not in this phase:** writing annotations into the PDF (Phase 11).

#### Phase 10 — Image → PDF and scanner (1.5–2 weeks)
- **Camera scanner:** Google ML Kit Document Scanner (`google_mlkit_document_scanner`). It provides edge detection, crop, enhance and multiple pages, and **outputs a PDF**.
- **From photos:** Android Photo Picker, then reorder, rotate and crop, choose a page size (A4, Letter or fit) and quality. Build the PDF with pdfrx image import, or the `pdf` package if import is limited.
- Saves to `Documents/<app name>/` (a real path, thanks to All files access) and opens straight away.
- Re-check that the merged manifest has no INTERNET permission, and that the scanner still works without it.
- **(public)** The camera scanner sits behind `ScannerService` (rule 10). It needs Google Play services, so on phones without it, only "From photos" is offered. "From photos" uses only open-source code.

#### Phase 11 — Page tools, saving, and annotation export (4–5 weeks)
- **Save pipeline:** the rule 9 steps, then move rows to the new hash.
  - Remap bookmark, annotation and OCR page numbers after any reorder or delete.
  - Restore from `backups/`.
- **Page organiser:** a thumbnail grid where you drag to reorder, and rotate, delete, duplicate, or extract to a new PDF. Uses pdfrx page re-arrangement and `saveTo()`.
- **Merge** several PDFs in a chosen order. **Split** by page range or every N pages.
- **Annotation export spike (3–4 days):** pick a writer and record the choice in `decisions.md`.
  - **(A) (public) Preferred: PDFium** through the `pdfium_dart` bindings that pdfrx 3.x is built on (annotation creation plus save-as-copy). Open source, already in the app, and works on Windows too. Viable only if pdfrx exposes the native document handle and lets this work run on its PDFium worker.
  - **(B) Fallback: `syncfusion_flutter_pdf`.** Pure Dart and easier, but **its license is proprietary.** An MIT app may depend on it only if Syncfusion's terms allow redistribution in an open-source project, and anyone building from source would have to accept those terms. Check the license text before choosing it, and record the result.
  - Test: does Chrome or Adobe show the exported highlights? This depends on appearance streams.
- **"Export annotated copy"** writes the database annotations into a new PDF through the pipeline. Optionally, "Import annotations from a PDF" for files annotated elsewhere.
- **Verification:** every saved or exported file re-opens in XPdf **and** in Chrome or Adobe.

#### Phase 12 — OCR (3–4 weeks)
- Render pages at **200 dpi** to a temporary **JPEG**, then run ML Kit Text Recognition v2 with `InputImage.fromFilePath`.
  - Bundle the scripts you want at build time: Latin by default, Devanagari optional. Each adds to app size.
  - **Arabic isn't supported** by ML Kit.
  - **(public)** OCR sits behind `OcrService` (rule 10). The bundled text-recognition models work without Google Play services, but they are closed source, so a future F-Droid build would need an open engine such as Tesseract instead.
- **Stage 1 — inside the app:**
  - A background job, page by page, with progress and cancel, at low priority (rule 3).
  - Results are stored in `ocr_pages` with word boxes.
  - XPdf's own search covers OCR text, drawing highlights mapped from image coordinates to PDF coordinates.
  - Select and copy work on scanned pages.
- **Stage 2 — searchable PDF (Latin text only, stretch goal):** write an invisible text layer through the Phase 11 writer so other apps can search the file too.

---

### PART C — Windows (Phase 13, ≈ 4–6 weeks, later)

#### Phase 13 — Windows port
- **Toolchain:** Visual Studio 2022 with "Desktop development with C++", Developer Mode (already on), then `flutter create --platforms=windows .`.
- **`WindowsDocumentSource`:** `file_selector` for opening files. Plain paths, matching the Android model, so the opening pipeline, hashing and saving are reused as they are.
- **`.pdf` association and "Open with":**
  - Read the file path from the command line.
  - A single-instance helper (package to verify) forwards new files to the running window.
  - Per-user file association.
  - Inno Setup installer, published on GitHub Releases next to the APK. **(public)** Without a code-signing certificate, Windows SmartScreen warns on first install. Either explain that in the README, or sign with a low-cost service such as Azure Trusted Signing. Optionally add a `winget` manifest.
- **Desktop input:**
  - Keyboard shortcuts: arrows, PgUp/PgDn, Home/End, Ctrl+F, Ctrl+±, Ctrl+0, Ctrl+O, F11
  - Mouse wheel and Ctrl+wheel zoom
  - Hover states and right-click menus
  - Drag and drop to open (`desktop_drop`)
- **Window:** remember size and position (`window_manager`), a wide layout with side panels for thumbnails, contents and annotations, and two-page spread by default. Tabs are a stretch goal.
- **Feature parity:**
  - Annotations, page tools and export work unchanged (the database is pure Dart, and the Phase 11 writer, PDFium or Syncfusion, runs on Windows too).
  - The scanner becomes image import only.
  - OCR uses the text layer written in Stage 2; Windows' built-in OCR only if needed.
- **Known issue to check:** pdfrx #682 (`onExitRequested` not firing on Windows).

---

## Cross-cutting practices
- **Git:** small commits to `main`, a tag at every phase end, and a short-lived branch only for spikes. Never commit the keystore, `key.properties`, or private or large PDFs. **(public)** Everything committed becomes public, including old history: no personal paths, emails or files in commits. Outside contributions come in as pull requests and must pass CI.
- **Dependencies:** upgrade only between phases, after reading pdfrx's changelog (3.0 removed several parameters). Check the merged manifest after every new dependency. **(public)** Also check every new dependency's license is compatible with MIT and redistribution. Security fixes (for example a pdfrx release that updates PDFium) are the exception to "only between phases": take them promptly and ship a patch release.
- **Testing layers:**
  - Unit tests: hash, repository, page remapping, save pipeline
  - Widget tests: screens with a fake `PdfService` and `DocumentSource`
  - Integration tests: real pdfrx on the emulator
  - **(public)** CI: analyze, unit and widget tests, and a debug build on every push and pull request
  - Manual `docs/test-checklist.md` on the phone at every checkpoint
- **Performance budgets:**
  - First page visible in about 1 s
  - 60 fps scrolling
  - No memory growth over long scrolls
  - Cold start under 1.5 s
- **Logging:** a local rolling log and "Share logs". No analytics and no crash reporting services.
- **Docs:** `pdfrx-notes.md` (real API notes), `decisions.md` (every spike result and choice), `gotchas.md`, `test-checklist.md`.
- **(public) Issues and support:** triage at your own pace; a part-time project doesn't owe anyone a response time, and `CONTRIBUTING.md` says so. Label issues (`bug`, `feature`, `needs-sample`), and close requests that are out of scope with a short reason.

## Risks and mitigations

| Risk | Mitigation |
|---|---|
| Learning curve as a Flutter beginner | Learning time in Phase 0; copy pdfrx example patterns; a daily-use build by Phase 3 keeps momentum |
| Shared files that can't be turned into a path (Gmail, WhatsApp, Drive) | Import a copy with progress; test every source in Phase 2 |
| Unverified pdfrx API names | Phase 0 spike checks them before any feature depends on them |
| PDFium single worker causing stutter | Shared document ref; low-priority, throttled thumbnails and OCR |
| ML Kit adding the INTERNET permission back | `tools:node="remove"`; check the merged manifest every phase |
| Exported annotations invisible in other apps | Phase 11 spike tests Chrome and Adobe before building the export |
| OCR quality or script coverage (no Arabic) | 200 dpi with re-run at higher dpi; scripts chosen up front |
| Lost keystore | Off-PC backup in Phase 7. **(public)** Losing it blocks updates for every user, so keep at least two backups |
| Windows-specific bugs | Separate phase; plain-path model is already shared with Android |
| **(public)** Name clash: "Xpdf" is an established open-source PDF project | Renamed to Pagewick; the code is renamed and the permanent app ID set in Phase 7, before v1.0 |
| **(public)** "Pagewick" turns out to be taken | Phase 7's full check (GitHub, Play, F-Droid, WIPO) runs before the rename. Runner-up names: Readwick, Mekuri |
| **(public)** Personal data leaking into the public repo (commit email, paths, private PDFs) | Noreply commit email before the first push; history scan before going public; private PDFs only in gitignored folders |
| **(public)** Users refuse All files access | The app still opens files from other apps without it (rule 1) |
| **(public)** Phones without Google Play services | Scanner and OCR are optional behind interfaces (rule 10); the reader itself needs no Google code |
| **(public)** Closed or restrictive dependency licenses (ML Kit, Syncfusion) | License check for every dependency; PDFium preferred for annotation export; ML Kit kept swappable |
| **(public)** Malicious or broken PDFs from strangers | Keep PDFium current through pdfrx; error screen instead of crashes (rule 11); `SECURITY.md` for private reports |
| **(public)** Issue load on a part-time project | Issue templates, clear scope in the README, no promised response time |

## Verification (how each phase is proven)
1. `flutter analyze` and `flutter test` are clean.
2. From Phase 3, run `flutter test integration_test` on the emulator.
3. On the **real phone**, run that phase's section of `docs/test-checklist.md` against the sample corpus, using debug builds during the phase and `--profile` for performance checks.
4. From Phase 2, check each way of opening: folder browser, All PDFs, Files → Open with, Downloads, and Gmail, WhatsApp and Drive shares.
5. At Phase 7 and later releases, check the merged release manifest has no INTERNET, the release APK installs beside the `.debug` build, and the release has been used for several days of real reading. **(public)** Also: CI is green, the emulator matrix passes, the upgrade from the previous public release keeps the library, and the APK attached to the GitHub release matches its published checksum.
6. In Phases 10–12, every file XPdf writes re-opens in XPdf **and** in Chrome or Adobe.

## Timeline (at 10–15 h/week, beginner pace)

| Part | Phases | Estimate | Milestone |
|---|---|---|---|
| A — v1 reader | 0–7 | ≈ 17–21 weeks | Daily-use build ≈ week 8–10, first public release v1.0 ≈ month 4–5 |
| B — feature-rich Android | 8–12 | ≈ 14–19 weeks | Highlights in-app ≈ 6 weeks after v1.0 |
| C — Windows | 13 | ≈ 4–6 weeks | — |
