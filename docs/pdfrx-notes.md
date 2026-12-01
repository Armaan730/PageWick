# pdfrx 3.2.0 — API notes (Phase 0 spike)

Checked against the package source (`pdfrx-3.2.0`, `pdfrx_engine-0.10.0`) on 2026-11-29 with Flutter 3.50.1 / Dart 3.14.0.
The spike code lived on the `spike/pdfrx` branch, which was deleted on 2026-11-29. These notes are what's left of it.

## Things to know first

- **Material moved out of the SDK.** Flutter 3.50 templates import `package:material_ui/material_ui.dart` instead of `package:flutter/material.dart`. pdfrx does the same.
- **Initialise once** in `main()`: `await pdfrxFlutterInitialize();` (after `WidgetsFlutterBinding.ensureInitialized()`).
- **`flutter test` on Windows needs Visual Studio C++ tools.** `pdfium_dart` builds PDFium as a native asset for the host. Until VS is installed (Phase 13), widget tests that touch pdfrx can't run on this PC; tests that don't import pdfrx still fail at the native-assets step. Plan around it: keep pdfrx behind `PdfService` and test screens with a fake.
- **Every rebuild of `PdfViewer` marks its layout dirty** (`didUpdateWidget` sets `_layoutDirty = true`). Don't rebuild it when the page number or bar visibility changes. This is design rule 5 in practice. In the spike, the `PdfViewer` widget was cached in a field and recreated only when view settings changed.

## The "unverified" names from PLAN.md

| Name | Status | Notes |
|---|---|---|
| `paging` | ✅ `PdfViewerParams.paging: PdfPaging?` | `null` = continuous. `const PdfPaging()` = one page per swipe, PageView-like. Tunables: `duration`, `settleDelay`, `flingVelocity`. Combine with `SequentialPagesLayout(scrollDirection: Axis.horizontal, fitMode: PdfFitMode.fit)` for book-style swiping. |
| `FacingPagesLayout` | ✅ exists | `lib/src/widgets/layout/facing_pages_layout.dart`, exported. For Phase 8 two-page spread. Not tried yet. |
| `documentToLocal` | ✅ `controller.documentToLocal(Offset)` | Also `localToDocument(Offset)`. |
| `loadStructuredText` | ❓ not checked | Look in `pdfrx_engine` `PdfPage` before Phase 4/9. |
| `enableRenderAnnotations` | ❌ not a 3.2 name | Use `PdfViewerParams.annotationRenderingMode` (default `PdfAnnotationRenderingMode.annotationAndForms`). |
| `releaseCachedImages` | ✅ `controller.releaseCachedImages({keepVisible = true})` | Also `releaseCachedResources(...)`, `forceRepaintAllPageImages()`. |
| Search from current page | ❓ not checked | `PdfTextSearcher` is in `lib/src/widgets/pdf_text_searcher.dart`. |

## Opening documents

- `PdfViewer.file(path, passwordProvider:, firstAttemptByEmptyPassword: true, controller:, params:, initialPageNumber:)`.
- To own errors and the password flow yourself, open first, then hand the document over:
  ```dart
  final doc = await PdfDocument.openFile(path, passwordProvider: () => askPassword());
  PdfViewer(PdfDocumentRefDirect(doc, autoDispose: false), controller: c)
  ```
  With `autoDispose: false`, call `doc.dispose()` in your `State.dispose()`.
- **Passwords:** `PdfPasswordProvider = FutureOr<String?> Function()`. With `firstAttemptByEmptyPassword: true`, the empty password is tried first, then the provider is called **again after each wrong password** until it returns `null`. Then `openFile` throws `PdfPasswordException`. Count the calls to show "wrong password".
- **Errors:** anything else (not a PDF, truncated) throws `PdfException` (or another exception). Catch everything else as "can't open".
- `PdfViewerParams.errorBannerBuilder(context, error, stackTrace, documentRef)` exists if you let the viewer load the file instead.

## Layout, fit and zoom

- `layoutStrategy: SequentialPagesLayout(scrollDirection:, spacing: 8, margin: 8, fitMode:, crossAxisAlignment:)`.
- `PdfFitMode`:
  - `fill` = fit to the cross axis, which means **fit to width** for vertical scrolling.
  - `fit` = whole page visible (**fit to page**).
  - `none` = native size, the 2.x default.
  - `cover` = zoom the document to fill the view.
- In **horizontal** layouts the cross axis is height, so `fill` means fit-to-height. For width-fit in swipe mode, the spike used `fit` plus a zoom from `controller.calcFitZoomMatrices()` (returns `PdfPageFitInfo{pageNumber, matrix, visibleAreaRatio}`; `matrix.zoom` via the `PdfMatrix4Ext` extension).
- Zoom API: `currentZoom`, `setZoom(docPosition, zoom)`, `zoomUp()`, `zoomDown()`, `zoomOnLocalPosition(localPosition:, newZoom:)`, `minScale`, `maxScale`, `coverScale`.
- **Double tap has no built-in zoom.** Handle `PdfViewerGeneralTapType.doubleTap` in `onGeneralTap` (see Taps).
- ⚠️ To verify on device: is zoom `1.0` exactly "fit" after the layout scales pages? The spike assumes yes.

## Navigation

- `controller.goToPage(pageNumber:, anchor: PdfPageAnchor.top, duration:)`, `goToDest(PdfDest?)`, `goTo(Matrix4)`, `goToArea(rect:)`, `ensureVisible(rect)`.
- `controller.pageNumber`, `pageCount`, `isReady`, `document`, `pages`, `layout`, `visibleRect`, `viewSize`.
- Callbacks: `onViewerReady(document, controller)`, `onPageChanged(int?)`, `onViewSizeChanged(viewSize, oldViewSize, controller)`, `onDocumentChanged`, `onDocumentLoadFinished(ref, succeeded)`.
- Built-in scrollbar: `viewerOverlayBuilder: (context, size, handleLinkTap) => [PdfViewerScrollThumb(controller: c, orientation: ScrollbarOrientation.right)]`.

## Taps and links

- `onGeneralTap: (context, controller, details) => bool`. `details.type` is `tap | doubleTap | longPress | secondaryTap`. Also gives `localPosition` and `documentPosition`, and `tapOn` (`PdfViewerPart`). Return `true` to mark it handled.
- **Link taps are dispatched before `onGeneralTap`** (via the overlay hit tester), so using a single tap to toggle the bars doesn't break links.
- `linkHandlerParams: PdfLinkHandlerParams(onLinkTap: (PdfLink link) {...}, linkColor:, enableAutoLinkDetection: true)`. `PdfLink` has `url` (`Uri?`), `dest` (`PdfDest?`), `rects`, `annotation`. Use `controller.goToDest(link.dest)` for internal links.
- Auto link detection is **on by default**: plain text that looks like a URL becomes tappable.

## Rotation (view only)

- No viewer-level rotate. Rotate the in-memory pages instead; this re-lays out the viewer through `PdfDocumentPageStatusChangedEvent`:
  ```dart
  final original = doc.pages;                       // keep once
  doc.pages = [for (final p in original) p.rotatedBy(PdfPageRotation.values[turns])];
  ```
  Nothing is written unless you call `encodePdf()` / `saveTo()`.
- **After rotating, build a new `PdfViewer`** (new key, new controller, `initialPageNumber` = current page). The existing viewer relays out but keeps its zoom, so a rotated (wider) page is cut off at fit-to-width. Checked on the emulator on 2026-12-01.
- **So Phase 3 can include view rotation** (PLAN.md made it conditional).

## Thumbnails

- `PdfPageView(document:, pageNumber:, maximumDpi: 300, alignment:, decoration:, backgroundColor:, rotationOverride:)`. Use a low `maximumDpi` (the spike used 72) for grids.

## Look

- `backgroundColor` (default `Colors.grey`), `pageDropShadow` (`BoxShadow?`), `pageImageColorFilter` (for night and sepia in Phase 6).

## Emulator results (spike, 2026-11-29, Medium_Phone API 37)

| Check | Result |
|---|---|
| "Open with" (VIEW intent, `content://media/...`) while the app is running | ✅ `onNewIntent` → copy to cache → opens; 120-page file loaded in 12 ms |
| Continuous scroll, fit to width | ✅ |
| Internal link ("Go to page 42") | ✅ lands on 42; counter and rail update through `onPageChanged` |
| Web-link highlight | ✅ drawn with `linkColor`; tapping it not tested |
| Edge rail scrub with `goToPage(duration: Duration.zero)` per page change | ✅ works, but **pages stay blank while scrubbing** and render after release. Throttle as PLAN Phase 6 says. |
| View rotation via `doc.pages = ... rotatedBy(...)` | ✅ relayout keeps the current page; rotating 4× returns to normal |
| Paged swipe mode (`PdfPaging` + horizontal `fit`) | ✅ one swipe = one page |
| Password: wrong → re-prompt, right → opens | ✅ |
| Truncated PDF, and a text file named `.pdf` | ✅ `PdfException` → error screen, no crash |
| Not tested | the file picker UI, thumbnails sheet, double-tap zoom, fit to page, go-to-page dialog, landscape, the real phone |

Spike UI issue (not a pdfrx problem): the translucent bars let page text show through more than expected. Irrelevant now that `main` starts from Material 3.

## Android build notes from this machine

- AGP **9.2.1** and Kotlin **2.3.21** were already in the Gradle cache. The template's 9.3.1 / 2.4.20 had to be downloaded.
- Gradle **9.6.0-bin** was cached. The template asked for 9.5.0-all, a ~200 MB download that dropped.
- `dl.google.com` (Google Maven) was intermittently unreachable from this network on 2026-11-29. Builds failed until it came back.
- Android SDK **cmdline-tools** are not installed, so `flutter doctor --android-licenses` can't run yet.
