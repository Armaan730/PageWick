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
| Search from current page | ✅ `startTextSearch(pattern, caseInsensitive:, goToFirstMatch:, startPageNumber:, maxResults:)` | `PdfTextSearcher(controller)`: `matches`, `currentIndex`, `isSearching`, `isResultLimitReached`, `goToNextMatch()`/`goToPrevMatch()`, `resetTextSearch()` (clears highlights), `stopTextSearch()`. It's a `Listenable`; it repaints the viewer itself (`controller.invalidate()`). Highlights: `PdfViewerParams.pagePaintCallbacks: [searcher.pageTextMatchPaintCallback]` (yellow, current orange). Tied to one controller, so make a new searcher when the viewer is rebuilt. Checked on the emulator 2026-12-01. |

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
- ⚠️ **Every annotation with a `/Contents`, `/T`, `/M`, `/CreationDate` or `/Subj` comes back as a `PdfLink`** (`_loadAnnotLinks`), with `dest` and `url` null and only `annotation` set: highlights and notes from Acrobat, and PageWick's exported copies. The default painter tints them like links, and a tap on one goes to `onLinkTap` instead of `onGeneralTap`. The reader paints only links with a `dest` or `url` (`customPainter`) and turns a tap on any other into a page tap, using the last pointer-down position and `controller.globalToDocument` (`reader_viewer.dart`).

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

## Permissions and saving a copy

- `document.permissions` is null for unencrypted files; otherwise `permissions` holds the raw P value. **Don't use its `allowsPrinting` / `allowsCopying` getters**: they read each other's bits (docs/gotchas.md). Printing is bit 3 (`& 4`).
- `document.saveTo((Uint8List buffer, int position) async => …, removeSecurity: true)` streams the document as it is open (in-memory page changes such as view rotation included) in 64 KB chunks, without the password. Exported by `package:pdfrx/pdfrx.dart` (extension `PdfDocumentSaving`). `encodePdf()` does the same into one `Uint8List`. Used for printing (2026-12-05, checked on the emulator with the locked sample, rotated).

## Making a new PDF (checked 2026-12-06)

- `PdfDocument.createNew(sourceName:)` makes an empty document; `PdfDocument.createFromJpegData(jpeg, width:, height:, sourceName:)` makes a one-page document with the JPEG filling a page of `width` × `height` points. Only JPEG; no margins, no EXIF rotation (turn the picture upright before encoding it).
- To join pages: `document.pages = [...document.pages, other.pages.first]`, then `await document.assemble()`, which copies pages from other documents in, after which the other document can be disposed. Then `saveTo` as above. Used one page at a time in `PdfService.writeJpegPdf`.
- `sourceName` must be unique among open documents; it's only an id.

## Rearranging a document's own pages (checked 2026-12-07): broken in 0.10.0

- ⚠️ **`document.pages = [...]` with pages of the same document, then `assemble()` / `saveTo()`, loses every move, deletion and duplicate.** Only turning (`rotatedBy`) survives. The setter wraps each moved page in `PdfPageRenumbered` (its new number), and `_DocumentPageArranger.doShufflePagesInPlace` then reads `page.pageNumber`, the new number, instead of the unwrapped source page's number, so it sees no change (and with fewer pages it just cuts off the end). Pages from *another* document go through the import path, which uses the right number: that's why New PDF works.
- **So page tools call PDFium directly** (`lib/core/pdf/page_arranger.dart`): `FPDF_ImportPagesByIndex` (the document into itself) for repeats, `FPDFPage_Delete`, `FPDF_MovePages` for the order, `FPDFPage_SetRotation`, then `FPDF_SaveAsCopy` with `FPDF_NO_INCREMENTAL`, which keeps the password. Pages that stay are the same page objects, so the outline and links still point at them (tested on the 120-page sample).
- **`PdfrxEntryFunctions.instance.compute(callback, message)`** runs a function on pdfrx's own PDFium worker isolate, so direct PDFium calls never run at the same time as pdfrx's (PDFium isn't thread-safe). Inside it, `getPdfium(modulePath: Pdfrx.pdfiumModulePath)` from `package:pdfium_dart` gives the bindings; pass the module path in the message. The functions must be static or top level. This is also the way in for annotation export (Phase 11, step 5).
- Re-check when updating pdfrx: if a newer pdfrx_engine fixes the arranger, `writeArranged` could go back to `pages =` + `saveTo`.

## Recognised text (checked 2026-12-08)

- `Rect.toPdfRect(page:, scaledPageSize:)` (pdfrx's `RectPdfRectExt`) turns a box in a picture of the page as shown (from `PdfPage.render`, any rotation) into a `PdfRect` on the unturned page, y up, the space of `loadText()`'s boxes. `PdfRect.toRect` goes back. Checked on a page turned a quarter (`integration_test/ocr_device_test.dart`).
- **Giving a page other text: a proxy page** (checked 2026-12-08). Selection, copying, search and the accessibility text all read a page's text through `PdfPageTextCache`, which calls `loadStructuredText()`, an extension that formats whatever `page.loadText()` returns. So a page that implements `PdfPageProxy` (base page plus your own `loadText`), put in `doc.pages` like a rotated page, gets your text everywhere, while drawing, links and size come from the base page. `PdfPageProxy` isn't exported (`package:pdfrx_engine/src/pdf_page_proxies.dart`), but the `pages` setter refuses any page that doesn't unwrap through it to a PDFium page. Proxies stack: `rotatedBy` keeps the proxy as its base, and its `loadText` passes the boxes through unturned. `RecognisedTextPage` in `lib/features/ocr/recognised_text_page.dart`.
- **Setting `pages` redraws the pages that changed** (each is reported "modified, content changed"), restarts a search that had scanned them, and marks the document edited (`_hasPageEdits`; only matters for pdfrx's own `saveTo`, which PageWick doesn't use on an open document). Reuse the same page objects for pages that didn't change.

## Writing annotations (checked 2026-12-07)

pdfrx 0.10.0 reads no annotations and writes none (it only renders them: `annotationRenderingMode`). `lib/core/pdf/annotation_writer.dart` uses PDFium directly, on pdfrx's worker as above.
- **pdfrx's coordinates start at the page's visible box.** Text boxes (`loadText().charRects`), links and `PdfPage.width/height` are shifted by `FPDF_GetPageBoundingBox`'s left and bottom (`bbLeft`/`bbBottom` in `pdfrx_pdfium.dart`). PDF annotations use the page's full space, so add that corner back when writing, and subtract it when reading. They're on the unturned page, y up, both in pdfrx and in the PDF.
- `FPDFPage_CreateAnnot(page, FPDF_ANNOT_HIGHLIGHT / UNDERLINE / STRIKEOUT / TEXT / INK)`, then `FPDFAnnot_SetRect`, `FPDFAnnot_SetColor` (its alpha becomes `/CA`), `FPDFAnnot_AppendAttachmentPoints` (an `FS_QUADPOINTSF`; upper left, upper right, lower left, lower right is the order Acrobat expects), `FPDFAnnot_AddInkStroke`, `FPDFAnnot_SetBorder(annot, 0, 0, width)`, `FPDFAnnot_SetStringValue` (UTF-16 with a terminating zero; `Contents`, `NM`, `M`), `FPDFAnnot_SetFlags`, and always `FPDFPage_CloseAnnot`.
- **`FPDFAnnot_SetAP(annot, FPDF_ANNOT_APPEARANCEMODE_NORMAL, stream)`** makes the appearance a form XObject with the annotation's rect as its `/BBox`, so the stream draws in page coordinates. When `/CA` is below 1 it adds `/ExtGState << /GS << /CA /ca /BM /Normal >> >>`: start the stream with `/GS gs`. There's no way to choose another blend mode (no multiply).
- `FPDF_GetDocPermissions(document) & 0x20` is the "add or change annotations" permission.
- Reading back for tests: `FPDFPage_GetAnnotCount`, `FPDFPage_GetAnnot`, `FPDFAnnot_GetSubtype`, `FPDFAnnot_GetStringValue` (call once for the length in bytes), `FPDFAnnot_GetAP`, `FPDFAnnot_CountAttachmentPoints`. Links are annotations too (subtype 2).
- Rendering with `annotationRenderingMode: PdfAnnotationRenderingMode.annotation` draws them; `PdfImage.pixels` is BGRA, top row first. `PdfRect.toRect(page:, scaledPageSize:)` maps a pdfrx box to pixels on a turned page.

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

## Performance on the real phone (2026-12-01)

The user's phone (a high-end model from 2019, 60 Hz), Android 17. Release or profile builds, arm64.

| Measure | Result | How |
|---|---|---|
| Cold start to the first screen | 232–282 ms (median ~250) | `am start -W` TotalTime, release, 5 runs |
| "Open with" → 1000-page book loaded | 640–751 ms (includes the cold start) | logcat timestamps, intent START → pdfrx "initial load", release, 3 runs |
| Opening pipeline → first page fully painted | 929 / 951 ms (no cold start) | `integration_test/perf_test.dart`, profile, until `visibleRenderState == ready` |
| Flinging through the 1000-page book | ~2,040 frames; **~9 % over the 16.7 ms budget on the UI thread**, ~1–2 % on the raster thread | same test, `FrameTiming` |
| UI-thread frame time | avg 6 ms, p90 14–15 ms, p99 36–37 ms, worst 40–42 ms | |
| Raster-thread frame time | avg 2.4–2.8 ms, p90 3.7–3.9 ms, p99 16–17 ms | |

So: start and first page meet Phase 3's "about 1 s"; scrolling is mostly smooth, with an occasional UI-thread hitch (p99 ≈ 2 frames) to profile in DevTools before v1 (Phase 6).
