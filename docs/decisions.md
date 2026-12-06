# Decisions

Newest first. Each entry says what was decided and why.

## 2026-12-06 — Phase 10, step 3: cropping a photo

- **Crop is one of the selected page's tools** (first in the row, as the tool used most on photos of documents). It opens a Crop photo screen with the photo as it stands on its page, turned as chosen, and a frame round it: drag a corner or an edge to resize it, or inside it to move it. Lines at thirds show while dragging, to line things up by. Reset puts the frame back round the whole photo; Done keeps the crop; Back leaves the page as it was.
- **Free cropping, no fixed shapes** (A4, square…): the page size already decides the paper, and a crop exists to cut off the table round a document. Straightening a photo taken at an angle is the scanner's job (step 4), which finds the page's corners itself.
- **The crop is kept in fractions of the upright photo, before the user's turns** (`PhotoPage.crop`), so turning a cropped page keeps the same part of the photo, and cropping a turned page crops what's shown (`turnPart` turns the frame both ways). Nothing is written to the photo; the crop is applied while the page is drawn, which decodes enough of the photo for the part kept to have the quality's pixels.
- **The handles are in the theme's main colour with a white rim**: white handles disappeared against white paper, which is what most of these photos are of. The dark themes use their darker inverse colour, for the same reason.
- **With TalkBack**, each edge of the frame is a control to adjust: "Top edge, 10% cut off"; swiping up cuts off 2% more, down 2% less. Fingers drag the frame as before.
- The frame can't get smaller than 48 dp on screen, and stays on the photo.
- Checked on the emulator: cutting the brown border off the landscape photo by dragging two corners, the page preview showing only the document, rotating it and reopening Crop (the frame turned with the photo), Back leaving it as it was, then Create PDF: page 1 is the document alone, turned clockwise, filling a portrait Letter page.

## 2026-12-06 — The reader's message field could be set only once

- **A bug in v1.2.0:** the reader keeps a reference to the screen's message bar (for "… deleted / Undo") in a `late final` field set in `didChangeDependencies`. Flutter calls that again whenever something the reader depends on changes, and leaving the app and coming back does that, so each return to a document threw an error (logged; once it showed "Something went wrong" over the whole reader). The field is now set as often as Flutter asks. Found on the emulator while checking cropping; the reader can't be built in widget tests (it needs PDFium), so it was checked by hand: going Home and back three times while reading logs no errors now, where each return logged several before.

## 2026-12-06 — Phase 10, step 2: arranging the photos

- **Tap a page to select it**: it gets an outline, and the Create PDF button gives way to its tools: "Page 2", Rotate, Move earlier, Move later, Remove and Done (✓). Tapping it again, Done or Back lets go. Tools for one page at a time, as in the reader's annotation tools, rather than small buttons on every thumbnail: the thumbnails stay big enough to recognise a page, and every tool has a full-size, labelled button (TalkBack included).
- **Hold a page to drag it** to another place; the pages make room as it passes. Move earlier and Move later do the same one step at a time, for TalkBack and for anyone who finds dragging fiddly.
- **Rotate turns the page a quarter clockwise**, on top of the photo's own EXIF orientation. The page turns with it (a landscape photo turned once gets a portrait page), and the preview shows it. Nothing is written to the photo: the turn is applied while the page is drawn.
- **Remove** says "Page removed" with Undo, which puts the page back where it was. Removing every page leaves "No photos left. Add some to make a PDF." and Create PDF turns off.
- **Add photos** (in the top bar) opens the photo picker again and adds the new photos at the end, scrolling down to them. The same photo picked twice gives two pages (each pick is its own copy).
- **Back with changes asks** "Discard these photos?" (Cancel, Discard), since the photos chosen and arranged would be lost. Back before anything was changed just leaves, as before; with a page selected, Back first lets go of it.
- **A photo that can't be read** now selects its page and says "Photo 2 couldn't be read. Remove it and try again.", so it can be removed right there.
- Cropping is step 3.
- Checked on the emulator: selecting a page, Rotate (the landscape photo's page turning portrait), Done, dragging a page to another place (by hand-made touch events; see docs/gotchas.md), Remove and Undo, Back asking first, Add photos, then Create PDF: four Letter pages in the order shown, the first one the landscape photo turned clockwise, and the photo copies deleted afterwards.

## 2026-12-06 — Longer flings in the reader

- **A thumb flick now carries the pages about as far as in any Android list.** With pdfrx's default friction (`interactionEndFrictionCoefficient` 0.0000135, which keeps 0.00135% of the speed after a second) a fast flick of about 5000 px/s stopped after about 450 px, half a phone screen, where an Android list goes about 3,200 px; reading a 100-page PDF by hand felt slow. The reader now uses 0.1 (`readerFlingFriction`): a medium flick (3000 px/s) goes about 1,300 px, as in a list, and a fast one about 2,200 px, five times as far as before. pdfrx's friction slows down evenly rather than like Android's lists, so very fast flicks still stop sooner than in a list; the page rail is there for long jumps.
- Not pdfrx's `scrollPhysics`, which would copy Android's flings exactly: it changes how the viewer keeps to its edges and how zooming out settles (pdfrx's notes mention layout problems), touching every mode for a feel that 0.1 already gives.
- Checked on the emulator in the 1000-page book: the same fast swipe moved 1½–2 pages before and 6 after, in both directions; a slow drag still stops where the finger lifts; One page at a time still turns exactly one page per fling.

## 2026-12-06 — Phase 10, step 1: a PDF from photos

- **Where it starts:** a "New PDF" button (a page with a plus) in the home screen's top bar, beside Settings. Not a floating button: it would cover the last row of all three tabs, and making PDFs isn't what a reader is mostly for. When the camera scanner comes (step 4), the button will offer both.
- **Choosing photos: Android's photo picker**, through our own Kotlin (`FileBridge.pickImages`), not the `image_picker` package: one intent, no new dependencies from Google Maven, and no permission (the picker hands over only the photos chosen). The photo picker is on Android 13+, and on 11 and 12 with a recent Google Play system update (SDK extension 2); without it, the system file picker opens, filtered to images. Up to the picker's limit (usually 100) at once, kept in the order picked. The photos are copied into `cache/photos/`, because Dart can't read `content://` files; the copies are deleted when the New PDF screen closes, and a new pick clears any left behind.
- **The New PDF screen** shows each photo as the page it will make (white paper, turned to suit the photo), with two choices above them. **Page size:** A4, Letter or Fit photo; it starts on Letter in the US, Canada, Mexico, the Philippines, Chile, Colombia and Venezuela, and A4 elsewhere, then remembers the last choice. **Picture quality:** Smaller (150 dpi, JPEG 60), Standard (200 dpi, JPEG 75, the default) or Best (300 dpi, JPEG 90), also remembered. Reordering, rotating, removing and adding photos are step 2; cropping is step 3.
- **Layout:** the page turns sideways for a landscape photo; the photo is as large as fits, centred, with nothing cut off and no margin, so a photo of a document fills its page like a scan. Fit photo makes the page the photo's shape, its long side as long as A4's (842 points), so photo pages come out about the size of document pages. A photo with fewer pixels than the quality asks for is never enlarged.
- **How a page is made:** Android decodes the photo at the size needed (not its full 12 or 50 megapixels), turned upright by its EXIF orientation; Flutter draws it onto the white page; the page is encoded as a JPEG (4:2:0, as cameras do) on a background isolate with the `image` package (MIT, already in the app through pdfrx), since Flutter itself only makes PNGs. pdfrx then makes a one-page PDF from each JPEG and copies the page into the new document (`PdfService.writeJpegPdf`), so only one photo is in memory at a time. No `pdf` package needed.
- **Saved to Documents/PageWick/** as "Photos 2026-12-06 19.22.pdf", through MediaStore (`saveToDocuments`), so it works with All files access off: an app may add files to Documents and read back by path the files it added. Android adds " (1)" if the name is taken. The new PDF then opens in the reader, in place of the New PDF screen, so Back goes home; it's in Recent like any other.
- **Errors:** a photo that can't be decoded stops the PDF and says which ("Photo 2 couldn't be read…"); nothing is saved. No space left gives the usual message.
- Checked on the emulator (API 37): the photo picker, three photos (a 4000×3000 landscape JPEG, a portrait JPEG stored sideways with EXIF orientation 6, a 1080×2340 PNG) in the order picked, the previews, Letter pages at 1700×2200 pixels (200 dpi) in about 2 seconds in a debug build, the PDF opening in the reader, Back to Recent, the cache emptied; then with All files access off, one photo at A4 and Best. The APK's permissions are unchanged.

## 2026-12-06 — Phase 9, step 6: annotations in backup and restore

- **Backups already held the annotations** (the zip carries a copy of the whole database); restore now adds them back. The manifest also counts them (`"annotations"`), which older apps ignore, so the backup format stays 1.
- **Restore merges, as it does for bookmarks**: nothing on the phone is deleted, and an annotation deleted on the phone comes back if the backup has it. Ids differ from phone to phone, so "the same annotation" is the same document, page, kind and shape, made at the same moment. When both have it, the one changed more recently wins (its colour and note). Restoring the same backup twice adds nothing.
- **A backup made before annotations** restores as before: its database goes through the normal migrations, which add an empty annotations table.
- **The message says what came back**: "Restored 6 documents and 2 annotations", "Restored 2 annotations", or as before when there are none. The Back up and Restore descriptions and the confirm dialog now mention bookmarks and annotations.
- Checked on the emulator: a highlight with a comment and a stroke, backup → uninstall → reinstall → restore ("Restored 6 documents and 2 annotations", both back with the comment), the same backup again ("Nothing new in this backup"), and the 2026-12-02 backup from before annotations.

## 2026-12-06 — Phase 9, step 5: editing, undo and the colour filter

- **Tap a highlight, underline, strikethrough or stroke to select it.** A rounded outline goes round it, and the bottom bar's buttons give way to its tools: its name, Colour, Note (marked text only), Delete and Done (✓). A tap elsewhere on the page, Done or Back lets go. The tap reaches 12 dp past the mark on screen at any zoom; strokes are tried before marks, since they're drawn on top. Notes aren't selected: tapping one opens it, as before.
- **With TalkBack**, choosing marked text in the Annotations list jumps to it and selects it, so its tools are reachable without aiming a tap. Sighted readers get the outline as a "here it is". A Drawing entry is many strokes, so it isn't selected.
- **Colours to change to:** five light ones for highlights (yellow, green, blue, pink, orange) and the pen's five for lines and strokes. A colour that isn't on the list is shown as "Other colour" and can be kept.
- **A highlight's comment** is the same `note` column a note uses, written in the note editor; the list already shows it under the quote. Delete in the editor takes the comment off, not the highlight.
- **Undo and redo last while the document is open** (`AnnotationHistory`), up to 100 changes; nothing is kept after closing it. Every change goes through it: marking text, notes (added, edited, deleted), strokes, the eraser, colours and comments. Each change keeps the rows as they were before and after, so undo puts back exactly the old rows, ids included (`swap`, in one transaction). One sweep of the eraser is one change: like a pen stroke, it's only final when the finger lifts (the strokes it touches are hidden until then), so a second finger starting a pinch, or a cancelled touch, brings them back. Changes run one after another, so an undo never overtakes the change it undoes.
- **Where Undo and Redo are:** in the drawing bar (where most quick changes happen), and at the top of the ⋮ menu once something has changed. Deleting shows "Highlight deleted" with Undo.
- **The colour filter (from step 3) goes by colour name**: a green highlight and a green stroke are both "Green", which is what someone looking for "the green ones" means. The chips are a second row under the kind chips, shown when there's more than one colour; tapping the chosen one again shows them all. Drawings in the list are now one entry per page **and colour**, so the filter can pick them out.
- Checked on the emulator: selecting a highlight, recolouring it, adding a comment, deleting and Undo from the message, Undo twice from the ⋮ menu, Undo and Redo while drawing, one eraser sweep over two strokes undone at once, selecting and recolouring a stroke, Back letting go of the selection, the colour filter, a jump from the list selecting the highlight, and the outline on a Night page.

## 2026-12-06 — Phase 9, step 4: the pen

- **Drawing is a mode**, opened with the Draw button in the bottom bar (beside Add note). The bar's buttons give way to the pen's tools: Pen, Eraser, colour, width, and Done (✓); Back also puts the pen away. A hint, "Draw with one finger. Scroll and zoom with two.", shows until the first touch.
- **One finger draws, two scroll and zoom.** pdfrx's `panEnabled: false` would free one finger for drawing, but its two-finger gesture then only zooms (a two-finger drag counts as a pan, and pans are off). So while drawing, a layer over the viewer takes every touch (`InkInputLayer`): one finger draws; a second finger drops the stroke just begun (it was the start of a pinch) and moves the viewer through `controller.goTo` until the fingers lift. No fling after a two-finger scroll; leave drawing for long distances.
- **A stroke stays on the page it starts on** (stopping at its edge); the eraser moves across pages. The eraser removes whole strokes it touches, within 14 dp on screen at any zoom; partial erasing would mean splitting strokes, for little gain on a phone.
- **Stored one row per stroke** (`kind` ink): `geometry` holds the width and the points in PDF page coordinates (`{"w":3,"p":[x1,y1,…]}`), so strokes follow a rotated view and grow with the zoom like ink. Points closer than 1.5 dp on screen aren't recorded, and on saving, points within 0.25 pt of a straight line are dropped (Ramer–Douglas–Peucker). Drawn as curves through the middles of the segments, with round ends.
- **The annotations list shows a page's strokes as one entry, "Drawing"**, so a sketch of forty strokes doesn't bury the highlights. Tapping it shows the area all of them cover.
- **Five colours** (black, blue, red, green, orange) **and three widths** (1.5, 3 and 6 pt: about 1, 2 and 4 dp on a phone with the page fitted to its width). They last until the app closes. Ink goes through the page colour as if printed: black turns light on Night, red stays red.
- **Undo comes with editing** (step 5, done); until then the eraser takes back a stroke.
- Checked on the emulator: drawing a curve, a second colour and width, the eraser, Back, Night, an app restart, the list entry, a quarter-turn rotation (drawing on it too) and zoom. Two-finger scrolling and zooming are checked in widget tests only: `adb` can't send two fingers.

## 2026-12-06 — Phase 9, step 3: annotations list and export

- **The list is a third tab, Annotations, in the contents sheet** (beside Contents and Bookmarks) rather than a screen of its own: it's where a reader already looks for "where was that", and Back from a jump works the same. Without a table of contents or bookmarks, the sheet opens on it. With large text the three tabs scroll instead of cutting a name off.
- **By page, then down the page**: page headings, then each highlight, underline, strikethrough and note from the top of the page, with the marked text in quotation marks or the note's words. Text marked in a PDF that doesn't allow copying shows as just "Highlight" (its words were never kept).
- **Tapping one goes to it**: the reader centres it on the screen at the zoom it has (in One page at a time, turns to the page first). Back returns to where reading was.
- **Filter by kind only**, with chips that appear when the document has more than one kind. **Filtering by colour (PLAN.md) waits for recolouring** (step 5): until then each kind has one colour, so a colour filter would repeat the kind filter.
- **Export hands out what the list shows** (all, or the chosen kind): "Save as Markdown" puts `<name> - annotations.md` in Downloads, like Save page as image; "Share as text" sends plain text through Android's share sheet (a notes app, email). Both have a heading with the document's name and the date, then each page with a list under it. In Markdown, characters that would format the words are escaped.
- Checked on the emulator: the tab and chips, a jump from page 10 to page 446 at normal zoom, zoomed in and in One page at a time, Back, the Markdown file in Downloads, the share sheet, and 200% text.

## 2026-12-06 — Phase 9, step 2: sticky notes

- **A note is placed with a button, then a tap**: the note button in the bottom bar (next to Page colour) shows "Tap where the note goes"; the next tap on a page puts the note there and opens the editor. A tap off the pages keeps waiting; the button again, the ✕ on the hint, or Back cancels. Long-press stays for selecting text, so there's no gesture to learn.
- **With TalkBack** there's no way to aim a tap, so the button puts the note straight at the top left corner of the page in view (half an inch in, worked out from the page as shown, so it's the corner on screen even on a rotated view).
- **Stored as a point** (the middle of the icon, PDF coordinates) in `geometry`, with the words in `note`; `kind` is `note`. Empty notes aren't saved: Save is off until there's text.
- **Icons are widgets over the pages, not painted on them** (pdfrx's `pageOverlaysBuilder`), so they keep their size at any zoom, stay upright on a rotated view and are real buttons for TalkBack. Each sits in a `PdfOverlayInteractionRegion`, which passes the tap to the note but leaves scrolling, zooming and text selection to the viewer. The 48 dp touch target holds a 28 dp icon. Each needs its own semantics node (`container: true`); without it the label merged into the viewer's node and TalkBack's focus box covered the screen.
- **The editor** opens with the keyboard for a new note, and without it for an existing one (usually opened to read). It has Delete for an existing note; 2000 characters at most, with no counter.
- Checked on the emulator: placing, the hint and Back, editing, a zoom, a quarter-turn rotation, an app restart, deleting, and TalkBack's focus box.

## 2026-12-06 — Phase 9, step 1: highlights, underlines and strikethroughs

- **The reader was split before Phase 9.** `reader_screen.dart` had grown to 1241 lines; the `PdfViewer` moved to `reader_viewer.dart` and the bars, rail and their buttons to `reader_bars.dart`, unchanged. Phase 9 adds to both.
- **Database v4 adds `annotations`**, the columns PLAN.md lists, with an index on (hash, page). The shape (`geometry`) is JSON: one box per line of text, in PDF page coordinates of the unrotated page, rounded to a hundredth of a point. A mark over several pages is one row per page. Like bookmarks, annotations move to the new row when the file at a path changes (dropping pages past the new end) and are deleted with their document.
- **Marking text is in the selection menu**: Highlight first (the most used), then Copy, Select all, Share, Underline and Strikethrough; Android moves what doesn't fit into the menu's ⋮. Each kind starts in its own colour (yellow, blue, red); choosing colours comes with editing.
- **The marked text is kept only when the PDF allows copying.** It's for the annotations list and export, which would otherwise hand out text the author locked.
- **Drawing:** marks are painted through `pagePaintCallbacks`, before search matches, so a search still shows on top. Highlights multiply with the page so text stays dark; on Night pages (light text on dark) multiplying hides them, so there they're 45% see-through instead. Underline and strikethrough lines are worked out in PDF coordinates before mapping, so on a rotated view they still run along the text.
- Checked on the emulator: one word, several lines, all three kinds, a quarter-turn rotation, Night, zoom at 2.5×, and an app restart.

## 2026-12-05 — Review fixes: shared copies, text check, large text, printing

A review listed seven possible problems. Checked one by one:

- **Shared files with the same name and size (fixed).** `importCopy` reused an earlier imported copy when the name and byte count matched, so a different PDF with both the same (a new month's statement) opened the old one. Now the file is always copied, and the earlier copy is kept only when the bytes are identical.
- **Search turned off for books with scanned front pages (fixed).** The text check looked only at pages 1–3, so a scanned cover and title pages marked a whole book "scanned". It now checks the first three pages and six more spread to the end, stopping at the first with text (so a normal PDF still reads one page).
- **200% text (fixed).** The page rail's bubble had a fixed height and width: "Page 57 of 120" overflowed and was cut off. It now grows with the text, and a test drags the rail at 200%. The bottom bar's page counter wasn't kept clear of the buttons: on a narrow phone "1000 / 1000" at 200% could run under them. It now stays between them and shrinks only if it must. Both checked on the emulator at 200% with the 1000-page book.
- **Two prints at once (fixed).** Every print of a locked or rotated document used the same `files/print/print.pdf`, and each print emptied the folder, so a second print started quickly could delete or overwrite a copy the first was still reading, and the first job's clean-up could delete the second's. Now each job has its own file, which its adapter deletes, and only copies over an hour old (left by a killed app) are cleared.
- **The update check meeting a vanished file (fixed).** If Android cleared the cache while the kept APK was being hashed, the exception left the sheet stuck. Now it counts as "not downloaded" and downloads again.
- **A folder entry that can't be read (not a bug).** Dart's `stat()` doesn't throw; it reports "not found". So one bad entry never failed the listing. Entries that vanish mid-listing are now skipped rather than shown with a 1970 date.
- **Leaving the reader while page 1's thumbnail renders (not a bug).** pdfrx 3.2.0 closes a document only after renders already running have finished, and refuses new ones, so PDFium never draws from a freed document; the thumbnail code already ignores the result once the screen is gone.

## 2026-12-05 — Updater: a kept download is checked again before it's installed

- **Reported:** a copy of the update APK kept in `cache/updates/` (after "Not now" on Android's install screen, or a trip to the install setting) was reused if its size was right, without checking its SHA-256 again. A copy cut short between the last byte and the check (the app killed at that moment), damaged on disk, or a release asset replaced at the same size would have gone to Android unchecked. Android would still refuse an APK not signed with PageWick's key, so the harm was an "install failed" rather than a wrong app, but the check should hold everywhere.
- **Now** a kept copy is checked for size and SHA-256 before it's used, and again when the user comes back from allowing installs. One that fails is deleted and downloaded afresh ("Checking the download…" shows meanwhile). The hash runs over the file as a stream, so it doesn't freeze the screen. Releases without a digest from GitHub are still checked by size only, as downloads are.
- **Also reported, in `UpdateInstaller.kt`:** starting Android's confirmation screen had no `try/catch`; it runs in a broadcast receiver, so an exception there (a device policy with no installer screen) would have crashed PageWick. Now it reports a failed install. And when copying the APK into the install session failed (most likely a full phone), the session wasn't abandoned, so the half-copied APK held space until Android cleared it days later; now it's abandoned at once. On the Dart side, an error from the install call (such as "already running") is now a failed install instead of an exception that left the sheet on "Installing…".

## 2026-12-05 — Phase 8: two pages side by side

- **When the window is wider than tall (a phone turned sideways, a tablet in landscape), pages show in pairs like an open book**: page 1 alone as the cover, then 2–3, 4–5 …, so even pages are on the left. In portrait nothing changes. It's on by default; the switch is in Settings ("Two pages side by side"), and in the reader's ⋮ menu while the screen is sideways (in portrait the menu item would do nothing, so it isn't shown). One setting for all documents, not one per document.
- **Scrolling** uses pdfrx's `FacingPagesLayout`: a column of pairs; Fit to width makes each page half the width, Fit to page fits the pair. The cover sits right of the middle, as in a book.
- **One page at a time** turns a pair at a time, swiping left and right like single pages. pdfrx's facing layout pages up and down, so PageWick has its own `SidewaysSpreadsLayout` (`lib/features/reader/page_layouts.dart`): a row of view-sized slots, each pair fitted whole, a page on its own (the cover, an even last page) centred, as pdfrx centres it when turning to it anyway.
- **The pairing is part of the layout** that Back compares against (`ReaderLayout`), so Back after a link returns to the exact spot only in the same layout, and otherwise to the page. It isn't kept in the reader state: the viewer and the jump history both work it out from the setting and the window's shape, so nothing is changed while the screen is building.
- Checked on the emulator: pairs in both modes, a landscape page (7) beside a portrait one, the cover, turning the phone with a document open (14 stays in view as 14–15), a link and Back, turning pairs off from the menu, and Settings. Not checked on a real tablet.
- **The "horizontal scroll option" of PLAN.md** is "One page at a time", which already swipes left and right (since Phase 3). A free-scrolling sideways strip wasn't added.
- Left out: right-to-left books (manga, Arabic), a choice of "no cover" pairing (1–2, 3–4) for slides, and showing "14–15" in the page counter.

## 2026-12-05 — Phase 8: print (without the `printing` package; changes PLAN.md)

- **Print opens Android's own print dialog, through a small adapter in Kotlin** (`FilePrintAdapter.kt`, behind `DocumentSource.printPdf`), instead of the `printing` package PLAN.md named. The adapter hands the PDF to the print system unchanged, streamed from disk off the main thread. `printing` would have sent the whole file through a platform channel as one block of bytes (memory trouble on a large book), added several dependencies, and its Windows build downloads its own PDFium, next to the one pdfrx already ships. Windows printing (Phase 13) will need its own `printPdf`.
- **It prints what the reader shows.** An ordinary file goes to the print system as it is. A file with a password can't be read by the print system, and a rotated view isn't in the file, so those print from a copy PDFium writes (`saveTo(removeSecurity: true)`, which keeps the rotation) into the app's private `files/print/`. The adapter deletes it when printing finishes or is cancelled, and the folder is emptied before the next copy anyway.
- **A PDF whose author turned printing off isn't printed**: the menu item stays, and tapping it says "This PDF's author has turned off printing." Chrome and Acrobat do the same. Opening it with the owner password lifts this.
- **pdfrx's `allowsPrinting` is wrong** (it reads the copy bit; see docs/gotchas.md), so PageWick reads the bit itself. The same mix-up hides Copy on a PDF that forbids printing but allows copying, and pdfrx's text selection is where that lives. Left for now; worth reporting to pdfrx.
- New sample `test_assets/no-printing.pdf` (opens without a password, printing off, copying on).
- **Checked on the emulator:** the 120-page sample shows 120 pages in the preview and prints to "Save as PDF" (120 pages, text intact). The locked sample, rotated, prints rotated from the copy, and Cancel deletes the copy. The no-printing sample shows the message. No new permission and no new dependency.

## 2026-12-05 — Phase 8: share the PDF, save a page as an image

- **Both are in the reader's ⋮ menu**, between the view options and Document info: "Share PDF" and "Save page as image". The top bar already holds four buttons, so neither earned its own.
- **Share PDF hands the file itself to Android's share sheet** (`share_plus`, BSD-3-Clause), under its own name. `share_plus` copies it into the app cache first, because other apps can't read a path under All files access. Nothing is sent anywhere by PageWick.
- **Save page as image renders the current page at 200 dpi, longest side capped at 4000 px** (an A4 page comes out 1654 × 2339), and saves it to Downloads as "*name* - page *N*.png" through MediaStore, the same way library backups are saved. It's drawn in the page's real colours, not the Sepia or Night reading mode. It runs at high priority, because the user is waiting for it. The scratch PNG in app storage is deleted whether or not Downloads accepts it.
- PNG rather than JPEG: text pages stay sharp and are usually smaller. Not added: choosing the resolution, exporting a range of pages, or sharing the image directly (save, then share it from Files or Photos).

## 2026-12-05 — Phase 8: favourites

- **A star on every Recent entry**, outlined until it's a favourite, then filled in brass. It's one tap and TalkBack reads it ("Add to favourites" / "Remove from favourites"). A long-press menu was the alternative, but it's hidden from people who don't know to look for it.
- **Favourites sit at the top of the Recent tab under a "Favourites" heading**, with "Recently opened" below. A document is listed once. With no favourites there are no headings, so the tab looks as it did in 1.0. Headings are marked as headings for TalkBack.
- **A favourite stays when it's taken off Recent** (swipe or Clear recent). Favourite rows aren't swiped away; they're unstarred. The database query behind Recent now returns favourites too (favourites first, then most recently opened), so both sections come from one live list.
- No database change: `documents.isFavorite` has been there since Phase 1, and backups already carry it. Not added: a star in the All PDFs and Folders lists, or in the reader. Those can come later if favourites get used.

## 2026-12-05 — Phase 8: bookmarks

- **One bookmark per page, no names.** A `bookmarks` table (document hash, page, when added; the key is hash and page). It's database v3; the step from v2 (what 1.0.0 shipped) only creates the table, and a migration test checks a 1.0.0 library comes through untouched.
- **Bookmarks belong to the document's hash, like the reading position.** When a file at a known path changes (new hash), its bookmarks move to the new row, except pages past the new last page. Deleting an imported copy deletes its bookmarks. There's no foreign key; the repository does both, since SQLite foreign keys would need `PRAGMA foreign_keys` on every connection.
- **Library backups include them** (the backup already copies the whole database). Restoring keeps the bookmarks from both the backup and the phone, in line with "restore never deletes".
- **In the reader:** a bookmark button in the top bar, left of Search, filled in brass while the current page is bookmarked (the same brass as the progress line, already contrast-checked against the bars). The contents button now opens one sheet with two tabs, Contents and Bookmarks; its tooltip is "Contents and bookmarks". When a document has no table of contents but has bookmarks, the sheet opens on Bookmarks.
- **Removing a bookmark in the sheet leaves it listed, with an empty icon, until the sheet closes,** so a slip is undone by tapping it again. A SnackBar Undo wouldn't show above a modal sheet.
- **The sheet is now a fixed 70% of the screen height** instead of a draggable sheet: a draggable sheet's scroll controller can drive only one list, and the two tabs are two lists.
- **Bug caught on the emulator:** the tab labels were almost invisible (1.08:1), because the blotter theme's tabs are coloured for the green frame. The sheet's tabs now take the paper's colours. Flutter's `textContrastGuideline` didn't flag it (it skips tab labels), so `bookmarks_test.dart` measures the tab colours against the sheet in all four looks, and runs the guidelines with semantics on.
- Left out for now: names or notes on bookmarks (highlights and notes are Phase 9), and bookmark marks on the page rail.

## 2026-12-05 — Phase 7: the release build on the user's phone

- **Installed** (the user's phone, Android 17, 60 Hz). The copy from 2026-12-03 had been signed with the debug key, before the release key existed, so Android refused to update it; it was uninstalled (nothing in it to keep, the user said) and the 14.4 MB build installed fresh. Every later release updates over this one.
- **Cold start 0.6 s** to onboarding. All files access from onboarding works. The update question appears; after "Turn on", the first real request to GitHub got "no release yet" and Settings shows "Version 1.0.0 is the latest". All eight samples behave: five open, the locked one refuses a wrong password and opens with `xpdf123`, and the damaged and fake files show their messages.
- **Profile-mode numbers** (`integration_test/perf_test.dart`, 1000-page book, two runs): first page in **703–731 ms** (target about 1 s). Memory (RSS) stays **241–273 MB** across 25 flings (peak 343–360 MB while the book opens), so it's flat. Of about 2,100 frames, **4.5% took longer than 16.7 ms to build** (p99 27 ms, worst 38 ms), and 2–10% to raster (the first run, with shaders still compiling, was the worse one). So scrolling is mostly at 60 fps, with an occasional dropped frame in hard flings, likely when new pages first appear. Not worth chasing before v1.0. The flings reach page 56, so "flat over 1000 pages" is inferred from a flat line over 56 pages rather than measured end to end.
- **The perf test had fallen behind the app:** it had no theme (the reader needs `PageWickDecor` since Phase 6) and no app storage folder (thumbnails since Phase 5). Both fixed; it uses the blotter light theme and a temp folder.
- Still for the user to check by hand: shares from Gmail, WhatsApp and Drive, turning access off, double-tap and pinch zoom, zoom restore, and copy and share on their own PDF.

## 2026-12-05 — Phase 7: release APKs are 64-bit ARM only

- **The release APK holds only `arm64-v8a`: 14.4 MB instead of 40 MB.** x86_64 (Intel/AMD) went first (26.6 MB), then 32-bit ARM. Devices that can't install it now (Android says the app isn't compatible): the few Intel/AMD Chromebooks and tablets, and budget phones whose Android runs 32-bit only, mostly Android Go models on Android 11–13. They can still build from source. Debug and profile builds keep all three, so the emulator still works.
- **How:** `ndk.abiFilters` doesn't work, because Flutter's Gradle plugin clears and resets it. `build.gradle.kts` instead excludes `lib/x86_64/**` and `lib/armeabi-v7a/**` when packaging the release variant (`androidComponents.onVariants`). Building with the environment variable `PAGEWICK_X86=1` puts x86_64 back, for trying a release build on the emulator.
- **32-bit ARM was kept on 2026-12-04, then dropped on 2026-12-05 by the user's choice**, knowing it shuts out 32-bit-only phones: every phone from the last several years is 64-bit, and the APK halves. If 32-bit users ask for it, the way back is per-processor APKs with the updater picking the right one, rather than one APK for everyone at twice the size.
- Still one APK for everyone, so the updater and Obtainium keep looking for a single `PageWick-x.y.z.apk` (the reasons against split-per-ABI APKs are below).

## 2026-12-03 — Phase 7: an opt-in update check (changes PLAN.md rule 6)

- **Why:** with no Play Store, people on 1.0 would never hear about 1.2 unless they used Obtainium, and the user didn't want PageWick to depend on it. The other options: F-Droid (it builds and signs its own APK, so it would be a separate install that can't update over ours, and review takes months; still possible later), or Play (impossible, because of *All files access*). The user chose a check built into the app.
- **Off until the user says yes.** The first time the home screen opens, PageWick asks "Check for updates?" ("Turn on" / "No thanks"; closing the dialog counts as no). The answer can be changed in Settings → Updates, and "Check for updates" there works even with automatic checks off.
- **What is sent:** one HTTPS GET to `api.github.com/repos/Armaan730/PageWick/releases/latest` with the header `User-Agent: PageWick/1.0.0`. No identifier, cookie or file data. GitHub sees the IP address and the version. Automatic checks run at most once every 23 hours (so a daily habit doesn't drift), when the app starts or comes back to the foreground. A failed automatic check shows nothing and is retried next time.
- **What happens when there is a newer version:** a bar on the home screen ("PageWick 1.2.0 is available." with Later and See update). Later hides it until a still newer version appears. The sheet shows the size and the release notes (Markdown reduced to plain text), then downloads the asset named `PageWick-x.y.z.apk` into the app's cache. The size and GitHub's published SHA-256 (the asset's `digest`) must match, or the file is deleted. A release without a digest is checked by size only; the signature check below still applies.
- **Installing:** Android's `PackageInstaller` session, limited to PageWick's own package. Android shows its own "Update this app?" screen every time, so nothing installs silently. The first time, Android also asks the user to allow PageWick to install apps; the install continues when they come back. Android itself refuses an APK signed with a different key or with a lower version; PageWick then points to the release page. Downloaded APKs are deleted on the next start once they're installed.
- **Permissions:** `INTERNET` is now declared (the `tools:node="remove"` is gone), plus `REQUEST_INSTALL_PACKAGES`. Since INTERNET is declared anyway, a dependency adding it no longer matters, but nothing else may use the network: Phase 12's OCR must use bundled models only, never downloaded ones.
- **Only in release builds** (app ID `com.armaan730.pagewick`). Debug and profile builds have the `.debug` ID, so a GitHub release would install beside them, not over them. To test the updater in a debug build, pass `--dart-define=PAGEWICK_UPDATE_URL=…` (see `docs/gotchas.md`).
- **Checked on the API 37 emulator** with two debug builds and a local server: the question, one request after "Turn on", the bar, the download, the "Install unknown apps" setting, Android's update screen and the install (1.0.0 → 1.0.1, settings and library kept). A release with a wrong checksum was refused with "The download didn't match the published file…", stayed on 1.0.1 and left no APK behind.
- **The README doesn't mention Obtainium** (removed 2026-12-05 by the user's choice): the in-app check and the releases page are the two ways to update. Obtainium still works for anyone who uses it, because it reads the same GitHub releases.

## 2026-12-03 — Phase 7: hardening and release preparation

- **History scan (the repo was already public):** all 23 commits on `main`, every file ever added and every revision's text. Commits use only GitHub noreply addresses. No keys, tokens, passwords, keystores or `key.properties`; no private or ignored files (`test_assets/private/`, `large/`, `build/`). The five committed PDFs are synthetic (made by `tool/make_test_pdfs.py`, ReportLab, author "anonymous"). The only email address is a third-party copyright line in a bundled licence. The phone model and the Windows user folder name appeared in these docs; on 2026-12-05 the user had them taken out of the current files (older commits still have them). Nothing else needed rewriting.
- **Release signing:** a 4096-bit RSA key (alias `pagewick`, PKCS12, valid until 2054, certificate `CN=Armaan730, O=PageWick`) in a folder outside the repo. `android/key.properties` (git-ignored) holds its path and a random password. Gradle signs release builds with it when that file exists, and otherwise falls back to the debug key with a warning, so clones and CI can still build. Certificate SHA-256: `08:3B:9C:32:AF:13:73:2F:26:DC:89:E5:89:31:3E:8B:72:EB:39:7F:A5:00:19:18:05:D9:38:66:44:21:EB:5B` (also in the README).
- **Debug builds are `com.armaan730.pagewick.debug`, labelled "PageWick debug"** (PLAN.md rule 8), so they install beside the release app. Flutter creates the `profile` build type by copying `debug` before `build.gradle.kts` configures it, so `profile` sets the same suffix explicitly.
- **One universal APK, with compressed native libraries** (`useLegacyPackaging = true`). The default stores the `.so` files uncompressed (82.5 MB for three ABIs); compressed it's 39.6 MB. Split-per-ABI APKs would be smaller still, but their version codes differ per ABI, which makes switching between them refuse to update; one APK is simpler for GitHub Releases and Obtainium.
- **Release build checked:** no INTERNET permission, label "PageWick", signed with the release key. On the API 37 phone emulator cold start is 0.7–0.9 s to the first frame (software rendering); all seven samples behave (five open, the locked one asks for its password and opens with it, damaged and fake files show their messages). The same on a Pixel Tablet emulator (API 37, 2560×1600), where cold start is 1.5–2.3 s. And on an **API 30 emulator without Google Play** (AOSP image, no GMS or Play Store): the same seven results at 0.8–1.1 s, onboarding asks for access on a fresh install, and the end-to-end test passes. That AVD (`Phone_API_30_NoPlay`) has a 2 GB data partition, because this PC's disk is nearly full; keep it for the "fresh install from the GitHub release" check. The tablet AVD was deleted afterwards for the same reason.
- **End-to-end test** (`integration_test/reading_flow_test.dart`): open by path from Folders → go to page 42 → search (lands on page 99) → contents → page 77 → saved position checked in the database → "kill" → a fresh app reopens on page 77. It's a device test only, not in `all_tests.dart`, because it needs the sample on the device and All files access. A real kill was checked by hand too: read to page 9, Home, `am kill`, relaunch → page 9.
- **Perf test** now also records memory (RSS) after every five flings and the peak, for the "memory flat over 1000 pages" check.
- **Repo files:** README rewritten for v1.0 (install, APK fingerprint, features, known limitations including the Arabic copy problem, screenshots in `docs/images/`), CHANGELOG, CONTRIBUTING, SECURITY (GitHub private vulnerability reporting), PRIVACY (now says what a library backup holds and that it survives an uninstall), and issue forms for bugs (warns against attaching private PDFs) and features.

## 2026-12-03 — Phase 7: the name and the permanent app ID

- **The name stays PageWick** (capital W, as on the home screen). The PLAN.md check found two reading-tracker apps called "Pagewick" on Google Play ("Pagewick: Reading Log & Timer", com.dolphinstudio.pagewick, and "Pagewick: Reading Tracker", com.neweraintelligence.pagewick). F-Droid has none, and GitHub has only a small JavaScript story site. The fallbacks were free (Readwick, Mekuri), but the user kept PageWick: it ships on GitHub only, the icon and branding are done, Readwick sounds close to Readwise Reader, and Mekuri means nothing to most readers. The WIPO trademark search couldn't be run from here (the site needs a browser); worth a manual look before v1.0.
- **Permanent app ID: `com.armaan730.pagewick`.** First set to `io.github.armaan730.pagewick` (the convention for apps without their own domain), but the user found it long and chose this one. Reverse-domain IDs only need to be unique, not owned; the one catch is that if someone else ever registers armaan730.com, they could in theory publish under the same prefix, which doesn't matter outside the Play Store. All lowercase, as is conventional (the user's first choice was `com.armaan730.PageWick`). It can never change after v1.0. The Kotlin package is the same, and the platform channels are `pagewick/file_bridge`, `pagewick/incoming_files` and `pagewick/import_progress`.
- **Renamed everywhere else too:** the Dart package (`pagewick`), `PageWickApp`, the database file (`pagewick.sqlite`), the log files (`pagewick.log`), the backup file names (`PageWick-backup-…zip`) and the safe-write temp suffix in PLAN.md rule 9 (`.pagewick-tmp`). Every "Pagewick" users can see now reads "PageWick". Kept: the test PDF's password `xpdf123` (test data, not branding), the device folder `/sdcard/Download/Pagewick-samples`, this project folder's name, and the history in this file and PLAN.md.
- **Old installs:** with a new ID, Android treats the renamed app as a different app, so a phone with the old `app.xpdf.xpdf` build keeps both. Backups still carry `"app": "pagewick"`, so making a backup in the old app and restoring it in the new one moves the library across. Then the old app can be uninstalled.

## 2026-12-03 — Phase 6, part D (accessibility, tablet and landscape)

- **One test checks every screen and dialog** (`test/features/accessibility_test.dart`). Screens: Recent, All PDFs, Folders, a folder, Settings (scrolled to the end), About. Dialogs and sheets: the missing-file sheet, the sort menu, Go to page, the password dialog, page colour, document info. For each of the four looks (blotter and Material, light and dark) it runs Flutter's own checks: every tap target is 48 dp or more and has a label, and text contrast meets 4.5:1. Each one is also laid out at 200% text on a phone, in phone landscape and on a tablet both ways, and must not overflow. It found two real bugs, both fixed: onboarding didn't scroll (at 200% it ran 900 px off the screen), and the page colour sheet overflowed in landscape (a sheet gets at most 9/16 of the height).
- **Tablets and landscape: content is at most 720 dp wide, centred.** Lists, Settings, About, imported copies and logs keep full-width scrolling (so a drag in the margins still scrolls), with side padding from `readableInsets()` in `lib/app/readable_width.dart`. Onboarding is capped at 540 dp. The reader, the page grid (more columns when wider) and bottom sheets (Material caps them at 640 dp) already adapt.
- **TalkBack in the reader:** the page counter reads "Page 12 of 240" instead of "12 slash 240", and page-grid tiles read "Page 3 of 120" (selected for the current page) instead of "3". With TalkBack on, a tap on the page no longer hides the bars, because a TalkBack user can't easily tap the page to bring them back. Reading the PDF's own text aloud stays out of scope (PLAN.md), though pdfrx already exposes each page's text lines to TalkBack.
- **Checked on the user's phone** (Android 17), with a sample PDF only. The reader's accessibility tree has a label on every control, and every button is at least 48 dp (132 px at 440 dpi). At 200% text the reader works in portrait and landscape, and Settings is centred in landscape. The phone's text size and rotation were put back afterwards. Tablets were checked only in the tests (no tablet to hand).
- **The generated strings are now made by hand (`flutter gen-l10n --no-nullable-getter --format`) and `l10n.yaml` is gone.** With it, `flutter pub get` and `flutter test` sometimes deleted `lib/l10n/app_localizations*.dart`: Flutter compares the recorded output paths case-sensitively, and `C:\` versus `c:\` made the same file look stale. Details in `docs/gotchas.md`.

## 2026-12-02 — Phase 6, part C (app icon, label, start-up screen, Material font)

- **The icon is a page with a bookmark ribbon**, from the user's own mockup ("Sheet and ribbon"): a white page with a folded corner and four grey lines of text, and a brass ribbon with a notched end hanging over its top edge, on the blotter green. A first version with a candle flame on the page (PLAN.md's suggestion) was replaced by it. The shapes were measured from the mockup and centred, so everything sits inside the 66 dp safe circle and circle, squircle and rounded-square masks all show it whole. Android 13's themed icons get a one-colour version: the page with the fold and lines cut out, and the ribbon in a slot 1 dp wider than itself so it still shows on the page.
- **Drawn by `tool/make_icon.py`, not `flutter_launcher_icons`** (PLAN.md task 6). The script writes vector drawables straight from the shapes, so the icon is sharp at every size and needs no source PNG and no new dependency. It can also render a PNG preview (with Pillow), cropped to the 72 dp a launcher shows, for checking by eye. Because minSdk is 30, every device uses the adaptive icon, so it lives in `mipmap-anydpi/` and Flutter's default PNG icons are deleted.
- **The app label is "Pagewick"** now. The app ID (`app.xpdf.xpdf`) still changes in Phase 7.
- **Start-up screen:** the blotter's paper (#F3F0E8 light, #131715 dark) instead of white or black, both on Android 11 (`launch_background`) and in Android 12's own splash screen (`values-v31`), which shows the icon. The window background behind Flutter uses the same colours.
- **The Material style's font is Atkinson Hyperlegible** (Braille Institute, SIL OFL), asked for by the user. It was drawn for low-vision readers: letters that are easily confused (I, l, 1; O, 0) have distinct shapes. It sets all Material text, including document names. Regular and Bold are bundled as they come from Google Fonts (about 55 KB each); weights 500 and 600 fall back to the nearest of the two. Material 3's extra letter-spacing on body and title text (up to 0.5 px) is taken off: Atkinson is wide already, and on the emulator running text looked stretched. The blotter keeps Literata plus the system sans. Its licence is on the licences page.
- **Verified on the emulator:** the launcher shows the icon and "Pagewick"; the splash shows the icon on paper in light and dark mode; the Material style shows Atkinson Hyperlegible. The themed icon was checked only in the preview: turning it on would mean changing the emulator's wallpaper settings.

## 2026-12-02 — Phase 6, part B (reader)

- **Two bars instead of one.** The top bar keeps only Back, the title (serif, one line), Search and ⋮, so long file names have room. A new bottom bar holds Contents, Pages, the page counter (tap for Go to page) and Page colour. Its top edge is a thin brass progress line, the same mark as in Recent. Both slide off their edges together on a tap (200 ms; none with "Remove animations").
- **The pages lie on the blotter.** In the blotter style the space around the pages is a deep green desk (#22382F light, #141C19 dark), a shade darker than the bars, with a soft shadow under each page. Material uses its surface tones. pdfrx's grey is gone.
- **A custom page rail replaces pdfrx's scroll thumb** (PLAN.md task 4; the blotter direction included it). It's a small green tab with a brass grip on the right edge, positioned by page number, not scroll offset, so it doesn't depend on pdfrx and is tested on its own (`test/features/page_rail_test.dart`). Dragging shows a bubble with a 36-dpi preview and "Page 57 of 120". The viewer follows with throttled jumps: the first at once, then at most one per 200 ms, then the last page on release. One drag counts as one jump for Back. Only the tab takes touches, so the rest of the edge still scrolls the page. The rail shows with the bars, while dragging, and for 1.5 s after the page changes. TalkBack reads it as a slider ("Page 7 of 100") that steps a page at a time.
- **Page colour: Normal, Sepia, Night** via `pageImageColorFilter`, which repaints without reloading and leaves search highlights alone. One setting for all documents (`pageColour`), chosen from the reader's bottom bar (a sheet with sample pages that doesn't dim the page) or Settings → Reading. Sepia maps each channel from brown ink to warm paper, so colour pictures stay recognisable. Night swaps light and dark but keeps hues (invert, then a 180° hue turn), so a red line in a chart stays red; it maps to soft ink on dark paper rather than pure white on black. The page grid and the rail preview use the same filter.
- **Page grid** sits on the same desk with the same bars; the current page has a brass outline and a brass number.
- **No page-curl or other page-turn effect.** pdfrx's paged mode already slides one page per swipe in 250 ms, which suits the style.
- **The search field takes the bar's colours** (light text, brass cursor), so it reads on the green bar.
- **Verified on the emulator** (blotter light and dark, Material light): bars hide and show, the rail drag lands on the page shown in its bubble, one drag is one step for Back, all three page colours (Night keeps blue links blue), the page grid, and search on the green bar. The check found two bugs, both fixed: the progress fill had no height (a `ColoredBox` with no child shrinks to nothing; now covered by a test), and the grid outline wrapped the grid cell rather than the page.
- `theme_test` now also checks the bars, the progress line and the rail tab (against a white page). It caught Material's dark-mode tab: the dark theme's primary is light brown, 1.7:1 on a white page, so dark mode uses `primaryContainer`.

## 2026-12-02 — Phase 6, part A (themes, style switch, font, transitions)

- **Both mockup directions ship, switchable in Settings → Appearance → Style.** PLAN.md task 1 said to pick one; the user chose the desk blotter but wanted refined Material 3 kept as an option. Desk blotter is the default. The choice is stored as `appStyle` in shared_preferences and applies instantly, cross-fading over 300 ms. Style and Theme (System/Light/Dark) are independent, so there are four looks.
- **Everything visual comes from `lib/app/theme/`.** `tokens.dart` holds the palettes, spacing, radii and motion; `app_theme.dart` builds one `ThemeData` per style and brightness. The few things Material has no slot for (the document-title font, progress colours, thumbnail corners) live in a `PagewickDecor` theme extension, so screens never check which style is on.
- **Blotter palette:** green #29443A and brass #C9A24A from the user, on warm paper (#F3F0E8 light, #131715 dark). Brass is only 2.1:1 on light paper, so thin marks (selected-tab rule, reading progress) use a deeper brass #9A7A2C (3.6:1) in light mode; brass text uses #7C6020. `test/app/theme_test.dart` checks the contrast targets (4.5:1 text, 3:1 marks) for all four looks.
- **The top bar is the green "frame"** in the blotter, like the leather edge of a desk blotter, with the paper below. A first version had the green only on buttons and it read as a beige app. On the frame: title 9.3:1, unselected tabs 5.7:1, brass rule 4.4:1 (dark frame #1E2B26: 11.2, 6.6, 6.1).
- **Literata (SIL OFL) for headings and document names** in the blotter; body text and labels stay in the system sans, which reads better small. Two static instances (Regular 400, SemiBold 600) are cut from the variable font and subset to Latin by `tool/make_fonts.py` (about 70 KB each). Its licence is on the licences page.
- **One transition, used everywhere in the blotter:** the new screen rises 4% and fades in over 280 ms (emphasized decelerate); going back reverses it in 220 ms. No transition at all when Android's "Remove animations" is on. Material keeps Android's default transition.
- **Left out on purpose:** version badges, a "resume last book" banner, all-caps eyebrow labels and decorative text from the mockup. Corners are small and firm (10 dp, 16 for dialogs and sheets, 2 for page thumbnails).

## 2026-12-02 — Phase 5, part D (backup and restore, first migration)

- **Database v2 adds two indexes** (`documents.path`, `documents.last_opened_at`): opening a file looks it up by path and Recent sorts by last opened. It is also the first real migration, so the tooling is in place before the first public release: `make-migrations` saved `drift_schemas/app/drift_schema_v2.json`, generated `database.steps.dart` and `test/drift/app/`, and `onUpgrade` uses `stepByStep` (one step per version; a released step is never edited). Checked on the emulator: an existing v1 library upgraded in place with all 6 rows.
- **A backup is one .zip:** `manifest.json` (app, format 1, schema version, date, document count), `library.sqlite` and `thumbs/<hash>.png`. The database copy is made with SQLite's `VACUUM INTO`, which gives a consistent snapshot of the open database. Zipping and unzipping run on a background isolate. Uses `archive` (MIT), which was already in the lock file through another package.
- **Not in the backup:** settings (small and quick to redo) and imported copies (they can be large; the originals are in the other app).
- **Saving goes through MediaStore** (`FileBridge.saveToDownloads`), not a file path. Since Android 10 an app can add files to Downloads without any permission, so backups work with All files access off. Files are named `Pagewick-backup-YYYY-MM-DD-HHmm.zip`; Android adds " (1)" if the name is taken.
- **Restore uses the system file picker** (`FileBridge.pickFile`, `ACTION_OPEN_DOCUMENT`), so a backup can come from Downloads, Drive or an SD card, also without All files access. The chosen file is copied into `cache/picked/` and deleted after the restore.
- **Restore merges, it never deletes.** For a document in both, the one read more recently wins (by `lastOpenedAt`). An imported copy whose file isn't on the phone comes back without showing in Recent, but sharing the same file again still resumes (the row is found by its hash). Path-based files that are missing show "File not found" with Locate…, as usual.
- **An older backup is upgraded before merging**: it's opened as an `AppDatabase`, so the normal migrations run on it. A backup from a newer app (higher format or schema version) is refused with a message to update.
- **Unpacking is strict:** only `manifest.json`, `library.sqlite` and `thumbs/<64 hex>.png` are written. Anything else, including `../` paths, is ignored. Files over 256 MB are refused (real backups are a few MB).
- The migration tests (`test/drift/`) run with `flutter test` only, not in `integration_test/all_tests.dart`: they use drift_dev's host-side schema verifier.
- **Verified on the emulator:** backup (6 documents, 4 thumbnails, 24 KB) → uninstall → reinstall with All files access off → restore from the picker → Recent identical, field-guide-120 resumes on page 7.

## 2026-12-02 — Phase 5, part C (settings, imported copies, About)

- **Settings are grouped** into Appearance (theme), Reading (default mode, default fit, keep screen on), Library (clear Recent, imported copies) and About, with the debug tools last and only in debug builds.
- **Reading defaults apply only to documents without a saved mode.** A document's own saved mode always wins; the fit default (width or whole page) is used on every open, because fit isn't saved per document. Both are stored in shared_preferences (`defaultScrollMode`, `defaultFitWidth`).
- **"Clear the Recent list" only clears `lastOpenedAt`**, like swiping one entry away, so reading positions survive. It asks first.
- **Imported copies** lists `filesDir/imported/` with sizes and a total. On Android, path_provider's support directory *is* `filesDir` (checked on the emulator: `thumbs/` and `imported/` sit side by side), so Dart and FileBridge.kt agree on the folder. Deleting a copy also removes its library rows (`forgetPath`) and thumbnails, so it leaves Recent. Leftover `.part` files from an interrupted import show up too, so they can be deleted.
- **About** shows the version (`package_info_plus`, BSD-3, no permissions; release manifest re-checked, still no INTERNET), links to the repository, issues and PRIVACY.md (opened in the browser), the licences page and Share logs.
- **PDFium's licences** (PDFium, pdfium-binaries and the 20 libraries built into it) are bundled from the pdfium-binaries chromium/8125 archive as assets and registered with `LicenseRegistry`. One upstream file (FreeType) was Latin-1; it was converted to UTF-8, and the loader decodes leniently so one bad byte can't break the page.
- **Share logs shows the log first** (older file, then current), then shares both files through the system share sheet. Paths in the log are cut to the file name and `content://` links to their app (`redactPaths`, PLAN.md rule 6) when written, so old and new entries alike are safe to share.
- **PRIVACY.md** added at the repository root; About links to it on GitHub.

## 2026-12-02 — Phase 5, part B (All PDFs tab)

- **All PDFs comes from Android's media index** (`MediaStore.Files`, all external volumes) through a new `FileBridge.queryAllPdfs`, matched by MIME type *or* a `.pdf` name, de-duplicated by path, skipping files that no longer exist (the index can lag behind deletions). It needs All files access to see other apps' files, so without it the tab shows the same "allow access" view as Folders (`NoAccessView`, now shared).
- **Tabs are Recent | All PDFs | Folders.** All PDFs has its own search box (name contains, ignoring case) and sort menu: date (newest first, the default), name, size (biggest first). The sort is kept for the session only, like the folder sort.
- **The top bar's folder sort button shows only on the Folders tab**, so each tab has exactly one sort control.
- **Refreshing:** pull to refresh, and automatically when the app comes back to the front. A file that was just downloaded appears once Android has indexed it, which normally happens within seconds; files copied with `adb push` need a media scan (docs/gotchas.md).
- `ListView.builder` keeps the list cheap with thousands of PDFs; the `DocumentSource` returns a plain `PdfFileInfo`, so the Windows version can list files its own way.

## 2026-12-02 — Phase 5, part A (Recent: thumbnails, times, remove, missing files)

- **Phase 5 is built in four parts:** A = Recent upgrade, B = All PDFs tab, C = settings, imported-copies manager and About, D = backup/restore and the first database migration.
- **Thumbnails are made by the reader, once per document**, after its first frame and at PDFium's `low` priority, so they never delay the page being read. PNG, 160 px wide, in app storage `thumbs/<hash>.png`; the path goes into `documents.thumbPath`. Documents opened before this feature get theirs the next time they're opened.
- **App storage is a provider** (`appStorageDirProvider`), set in `main()` like the logger, so tests use a temp folder.
- **Times** read "Just now", "5 minutes ago", "3 hours ago", "Yesterday", then the date (ICU plurals in the .arb).
- **Swipe to remove** clears `lastOpenedAt` only, so the reading position survives and opening the file again resumes. Undo puts the old time back. Swiped tiles are hidden at once in the widget, because a dismissed `Dismissible` must leave the tree in the same frame, while the database stream updates a moment later.
- **Missing files** are detected per tile (`fileExistsProvider`, checked once per path): greyed, "File not found", and a tap offers Remove or **Locate…**. Locate reuses the folder browser in a pick mode (`pickPdf`), fingerprints the chosen file and accepts it only if the SHA-256 matches, then re-links the row (`relink`) and opens it.
- Recent subtitles join their parts with commas ("Page 7 of 120, Just now"), like the folder list.

## 2026-12-01 — Phase 4, part C (select & copy; Hindi and Arabic)

- **Selection is pdfrx's own**: long-press selects a word, with handles; its menu already has Copy and Select all. Pagewick adds **Share** (`customizeContextMenuItems`), shown only when text is selected and the PDF allows copying (`isCopyAllowed`). Share uses **`share_plus`** (BSD-3, no permissions, also works on Windows for Phase 13); the release manifest was re-checked and is unchanged.
- **A tap with text selected clears the selection** instead of hiding the bars. (Our tap handler returns "handled", so pdfrx no longer clears it itself.)
- **Hindi and Arabic samples** are HTML pages in `tool/script-samples/`, printed to PDF with Edge into the git-ignored `test_assets/private/` (they embed Windows fonts). Tested on the emulator by long-press → Copy → paste into search:

  | Check | Result |
  |---|---|
  | Hindi: rendering (conjuncts क्ष ज्ञ श्र द्व, vowel signs) | ✅ correct |
  | Hindi: select, copy and search "विद्यालय" | ✅ whole word, copied intact, found 1 / 1 |
  | Arabic: rendering (joined letters, right to left, harakat) | ✅ correct |
  | Arabic: copy "كتاب" (no harakat) | ✅ copied correctly, found 1 / 1 |
  | Arabic: copy "المكتبة" | ❌ copied with the letters **reversed** (search still finds it, as it compares the same reversed text) |
  | Arabic: copy "كِتَابٌ" (with harakat) | ❌ copied as "كِتَب": alef and tanween dropped (pdfrx issue #431) |

  pypdf extracts every line of the same file correctly, so the reversal and the lost letters come from pdfrx's text extraction, not from the file. Edge stored the Arabic as presentation-form characters, so typed Arabic wouldn't match in search either; Word-exported PDFs usually store plain letters. **Next steps:** retest with a real Arabic PDF, check newer pdfrx releases, and report the reversal upstream if it remains. Not a v1 blocker for an English/Hindi reader, but it must be in the README's known limitations before v1.

## 2026-12-01 — Phase 4, part B (search)

- **Search replaces the top bar** (search icon): query box, `3 / 27` counter, previous/next, close. It ignores case, waits 400 ms after typing stops, and starts **from the current page** (wrapping round), so the counter can open at, say, `7 / 120`.
- **Results stop at 1,000** (`maxSearchResults`) and then show as `1000+`.
- **No progress percentage** while searching, just "Searching…": the scan starts mid-document and wraps, so a percentage would jump about. Matches appear as soon as they're found.
- **Back closes search first.** Starting a search counts as one jump, so the next Back returns to where reading was; stepping through matches doesn't add jumps.
- **Scanned PDFs** (no text layer) get "This looks like a scanned PDF, so it has no text to search." in the search box, with the buttons disabled. That's the hook for OCR (Phase 12).
- **A new viewer (mode, fit, rotation) gets a new `PdfTextSearcher`** and a running search restarts on it, because a searcher is bound to one controller.
- **The sample corpus has a scanned PDF now** (`scanned-2.pdf`, pictures of text, from `tool/make_test_pdfs.py`).
- **The top bar is crowded** (search, contents, pages, counter, ⋮): on a phone the file name shrinks to a few letters. Phase 6 (design) should rethink it, e.g. a bottom bar.

## 2026-12-01 — Phase 4, part A (thumbnails and document info)

- **Phase 4 is built in three parts:** A = thumbnails and document info, B = search, C = select & copy plus the Hindi/Arabic check.
- **Thumbnails are a full-screen page grid** ("Pages" button in the top bar), not a sheet: more pages fit, and Back closes it. `GridView.builder` builds only visible tiles; each is a `PdfPageView` at 72 dpi. It opens scrolled to the current page's row, computed from the grid geometry, because a lazy grid can't scroll an unbuilt tile into view. Picking a page is a jump, so Back returns.
- **The top bar's ⚙ menu became ⋮ ("More options")**, holding view options, rotation and Document info. With Contents, Pages and the counter, one more icon wouldn't fit on narrow phones.
- **Document info has no title or author yet.** pdfrx 3.2 doesn't expose the PDF's metadata, and its PDFium document handle is private. Opening the file a second time with raw PDFium calls could collide with pdfrx's PDFium gate. Revisit when pdfrx adds it, or with the PDFium work in Phase 11. The sheet shows name, pages, size, modified date, how it was opened, location, password and searchable text.

## 2026-12-01 — Phase 3, part C (resume)

- **The reading position is saved** (page, zoom, mode) one second after it stops changing, at once when the app goes to the background (`AppLifecycleListener.onHide`), and when the reader closes. Fit and rotation aren't saved.
- **Zoom is saved relative to the fit** (`currentZoom / coverScale`, 1.0 = fitted), so it still makes sense after rotating the phone. It is restored once, when the first viewer is ready.
- **Reopening after a kill uses `app_state.wasReading`:** set when the reader opens, cleared when the user leaves it. A cold start with no incoming file and `wasReading` set reopens `lastOpenDocHash`. The flag is cleared *before* reopening, so a deleted file shows its error once, not on every start. Swiping the app away from Recents also counts as a kill, so the book reopens next time.
- **Home has two tabs: Recent and Folders.** Recent opens first; when empty it offers "Browse folders". Recent shows name and progress only; Phase 5 adds thumbnails, times and swipe to remove.
- **One row per file path.** Paths are resolved to their real form first (`/sdcard/…` and `/storage/emulated/0/…` are the same file). When a file at a known path has changed (new hash), the old row is removed, and a brand-new row inherits its reading position and favourite flag. Without this the same file appeared twice in Recent.

## 2026-12-01 — Phase 3, part B (links, contents, rotation)

- **Back steps through every jump, not only links:** following a link, picking a table-of-contents entry and "Go to page" all record where you were (up to 50 jumps). Back returns there before it leaves the reader. A jump remembers the exact scroll and zoom; if the mode, fit or rotation changed since, Back goes to the remembered page instead.
- **Only `http`, `https` and `mailto` links may leave the app**, always after "Open in browser?". Other schemes in a PDF (`javascript:`, `file:`, `intent:` …) are refused, because every PDF is untrusted input (rule 11).
- **INTERNET is removed from the merged manifest** (`tools:node="remove"` in `src/main`). Checked: the release manifest has no INTERNET; the debug one keeps it (from `src/debug`) for hot reload. `url_launcher` needs `<queries>` for `http`, `https` and `mailto`, but no network permission.
- **Rotation is view-only and not saved.** It swaps in `PdfPage.rotatedBy` copies of the original pages and builds a fresh viewer, like a mode change: the old viewer kept its zoom and cut the rotated page off.
- **The table of contents is a bottom sheet** with an arrow to expand each part; tapping an entry jumps to it. The outline is loaded the first time the sheet opens. A broken outline counts as "no contents".
- **The sample `field-guide-120.pdf` now has a two-level outline** (`tool/make_test_pdfs.py`), which the corpus README listed as missing.
- **The release APK is 77 MB** because it bundles every CPU type. Splitting per ABI is for the release work in Phase 7.

## 2026-12-01 — Phase 3, part A (reading controls)

- **Phase 3 is built in three parts:** A = reading controls (bars, page counter, go to page, modes, fit, double-tap zoom, full screen, keep screen on), B = links, back history, table of contents, rotation, C = resume, recent files, reopening after the app is killed.
- **The pipeline's `PdfDocument` is shown with `PdfDocumentRefDirect`,** not `PdfViewer.file` as PLAN.md says, because the document is already open (password, text check) and is shared, not reopened (design rule 3).
- **Changing the mode or fit builds a new `PdfViewer` with a new `PdfViewerController`**, starting at the current page. pdfrx detaches the controller when the old viewer is disposed, which would cut off a controller handed to the new viewer.
- **One-page mode always fits the whole page** (swipes sideways, like a book). Fit to width is for continuous mode only; the menu greys it out in one-page mode, and the choice is kept for when continuous mode returns.
- **Double-tap zooms to 2.5× the current fit, and double-tap again returns** to the fit (`controller.coverScale`, pdfrx's "home" zoom).
- **The bars overlay the page**, so showing or hiding them doesn't resize the viewer. In continuous mode a top `boundaryMargin` the height of the bar keeps it from covering page 1. That height is read from the window (`View.of`), not `MediaQuery`, because MediaQuery's padding changes in full screen and every `PdfViewer` rebuild relays out.
- **Keep the screen on is on by default**, with a switch in Settings (`wakelock_plus`, BSD-3, no permission needed).

## 2026-12-01 — Visual Studio Build Tools 2026

- **Build Tools for Visual Studio 2026** (18.12, "Desktop development with C++") were installed instead of the 2022 version PLAN.md names; 2026 is the current release and Flutter 3.50 accepts it (`flutter doctor` is green for Visual Studio). Plain `flutter test` works on this PC again. `integration_test/all_tests.dart` stays as a way to run the same suite on a device.

## 2026-12-01 — Phase 2, part C (opening pipeline and basic reader)

- **Tests ran on the emulator through `integration_test/all_tests.dart`** while this PC had no Visual Studio (since fixed, see above). pdfrx's native build compiles a small C library for the host before *any* `flutter test`, even with `-d <device>`. `integration_test` builds only the Android app, so the same test files run inside it. CI still runs plain `flutter test` on Linux. Installing Visual Studio 2022 Build Tools ("Desktop development with C++") would bring local `flutter test` back, and Phase 13 needs it anyway.
- **The pipeline opens the PDF before writing the database row** (PLAN.md lists upsert first). Opening gives the page count, the encryption flag and the text-layer check, and a cancelled password or a damaged file then leaves no row behind.
- **The text-layer check samples the first 3 pages** (`loadSearchText`). Any non-blank text counts.
- **Stored hashes are reused when size and modified time match to the second.** drift stores `DateTime` in whole seconds, so comparing milliseconds would re-hash every time.
- **The reader is deliberately basic**: continuous vertical scroll, fit to width, pinch zoom, no bars. Phase 3 builds the real viewer. It owns the `PdfDocument` and disposes it.
- **`IncomingFileScreen` was replaced by `OpenDocumentScreen`**, which runs the pipeline for both the folder browser and shared files.

## 2026-11-30 — Phase 2, part B (files from other apps)

- **Without All files access, shared files are always imported**, even when Android would let us read the real path. Since Android 11, holding the sender's temporary URI grant also unlocks the file's path, but the grant expires; a stored path would then fail to reopen from Recent (Phase 5). With access, files open in place.
- **The `%PDF-` check happens in Dart** (`looksLikePdf`, first 1024 bytes), after the file has a path. Kotlin doesn't look inside files.
- **Share (SEND) accepts `application/pdf` only.** "Open with" (VIEW) also accepts `application/octet-stream`, as PLAN.md says. Adding octet-stream to Share would put Pagewick in the share sheet for every unknown file.
- **Re-sharing the same file reuses the earlier import** when a file with the same name and size is already in `filesDir/imported/`. Proper de-duplication by hash comes with the opening pipeline (part C).
- **Copies go to a `.part` file first** and are renamed when complete, so a failed or interrupted copy never leaves a half file that looks real. At least 50 MB must stay free after a copy.
- **The opening code lives in `lib/features/opening/`**, a folder PLAN.md's layout doesn't list. Part C adds the rest of the pipeline there.
- **`IncomingFileScreen` is temporary.** It shows what arrived and how, so each source can be checked on the phone. Part C replaces it with the real pipeline and the reader.

## 2026-11-30 — Phase 2, part A (permission and folder browser)

- **Phase 2 is built in three parts**, each checked on the phone: A = onboarding and folder browser, B = Kotlin `FileBridge` ("Open with" and shares), C = the opening pipeline, password dialog and error screens.
- **`compileSdk = 37`** (Flutter's default is 36), because `permission_handler_android` 14.1 requires it. `targetSdk` stays at Flutter's default, so runtime behaviour doesn't change. The `android-37.0` platform was already installed.
- **The home screen is the folder browser for now.** Recent and All PDFs arrive in Phase 5 (PLAN.md), so there are no tabs yet. Extra volumes (SD cards) are pinned at the top of the home list.
- **Storage roots come from `getExternalStorageDirectories()`**, cut at `/Android/`. No Kotlin needed for that.
- **The folder sort order is kept for the session only**, not saved. Revisit if it's annoying.
- **Onboarding is shown once.** "Not now" and "Allow access" both finish it. After that, the folder browser itself explains missing access and offers the grant button.

## 2026-11-30 — Phase 1 skeleton

- **Only the packages Phase 1 uses were added:** Riverpod, drift (+ drift_flutter), shared_preferences, path_provider, path and the l10n packages. pdfrx, permission_handler, url_launcher, wakelock_plus and crypto come in the phase that first needs them, so each one's manifest and licence impact is checked on its own. Bonus: without pdfrx, `flutter test` still runs on this PC.
- **Localization delegates come from `material_ui`.** gen-l10n still generates a `localizationsDelegates` list that points at the deprecated `flutter_localizations` classes, so `app.dart` builds its own list: `AppLocalizations.delegate` plus `GlobalMaterialLocalizations.delegates` from material_ui. The generated `lib/l10n/app_localizations*.dart` files are excluded from `flutter analyze` for the same reason. `flutter_localizations` stays a dependency only because the generated file imports it.
- **The friendly error view replaces the red error screen in debug builds too,** so you see what users would see. The full error still prints to the console and goes to the log.
- **Theme mode is stored with shared_preferences** (`SettingsStore`), not in the database. The database is for library data.
- **The app bar says "Pagewick"** (one string in `app_en.arb`). The launcher label, package name and app ID stay `xpdf` until Phase 7.
- **drift schema snapshots** are saved in `drift_schemas/` with `dart run drift_dev make-migrations` (set up in `build.yaml`). Phase 8 adds the first migration and can test the upgrade from v1 against this file.
- **The single-row `app_state` table has no CHECK constraint on `id`.** drift's `check(id.equals(0))` trips the `recursive_getters` lint; the row is created once in `onCreate`, which is enough.

## 2026-11-30 — The app's name is Pagewick

- **Pagewick** (*page* + *wick*, reading by candlelight) was chosen over Leafwick. "Page" says "documents" plainly, and "Leaf" is crowded with reader apps (Leaf e-Reader, LeafRead) and sounds close to Leafly.
- A quick web search found no app or brand named Pagewick. Other names checked and rejected: ArcPDF (two PDF products), FireflyPdf (Adobe Firefly), Leefly (sounds like Leafly), Folio and Folium (PDF readers), Pagio, Readmo, Wickly. Runner-ups if Pagewick fails the full check: Readwick, Mekuri.
- The code, folder and app ID keep "XPdf" until Phase 7, which runs the full name check and then renames everything.

## 2026-11-30 — The app goes public

- **Public, open-source app instead of personal use.** The source will be on a public GitHub repo under the **MIT** license, and signed APKs will be published on **GitHub Releases**. PLAN.md was updated throughout; the changes are marked **(public)**.
- **No Google Play.** Play restricts `MANAGE_EXTERNAL_STORAGE` and often refuses PDF readers, which would force a rework of the whole file-access model. Users sideload or use Obtainium. F-Droid stays possible later if the ML Kit parts can be left out of a build.
- **"XPdf" is now a working name.** Xpdf is an established open-source PDF project. The final name and the permanent application ID are settled in Phase 7, before v1.0. Candidates: Arc Mekuri, Arc Page. (ArcPDF is taken by two PDF products.)
- **The Phase 11 annotation writer now prefers PDFium over Syncfusion.** Syncfusion's license is proprietary, which sits badly with an MIT app; it stays as a fallback only if its terms allow open-source redistribution.
- **CI on GitHub Actions** runs analyze, tests and a debug build. The Linux runners can build PDFium for `flutter test`, which this PC can't do yet (no Visual Studio).
- **Release APKs are signed on this PC, not in CI,** so the keystore never leaves it.

## 2026-11-29 — Phase 0 setup

- **The "PDF scrolls and zooms on the phone" check moves to Phase 3.** PLAN.md's Phase 0 "Done when" asks for the spike PDF on the phone, but the spike branch was deleted before that ran. Only the `flutter create` demo app has run on the phone (Android 17), which proves the device and build pipeline. The first PDF on the phone will be the real Phase 3 viewer.
- **The viewer prototype became the Phase 0 spike.** A viewer was built in a parallel session before PLAN.md was adopted. It was kept on the branch `spike/pdfrx` (commit `38889f8`) as the pdfrx spike, and `main` was started fresh with `flutter create --org app.xpdf`. The branch was deleted on 2026-11-29 at the user's request; its findings are in `docs/pdfrx-notes.md`.
- **Flutter lives in the user's home folder (`%USERPROFILE%\flutter`)**, not `C:\src\flutter` as PLAN.md says. The plan's reason was "no spaces in the path", and this path has none either. Flutter 3.50.1, Dart 3.14.0.
- **Build tool versions are pinned to what's in the local Gradle cache:** AGP 9.2.1, Kotlin Gradle plugin 2.3.21, Gradle 9.6.0-bin. The template asks for AGP 9.3.1, Kotlin 2.4.20 and Gradle 9.5.0-all, but `dl.google.com` was unreliable from this network and builds kept failing mid-download. Revisit between phases when the network is stable (see "Dependencies" in PLAN.md).
- **`minSdk = 30`** (Android 11), per PLAN.md.
- **View rotation is possible in Phase 3.** The spike rotated pages in memory with `PdfPage.rotatedBy` and it worked on the emulator (see pdfrx-notes.md).
- **Git:** `core.longPaths = true` for this repo, because Gradle's `build/` paths go over Windows' 260-character limit and `git clean` fails without it.
