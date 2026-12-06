# Changelog

What changed in each release of PageWick. Versions follow [semantic versioning](https://semver.org/).

## 1.2.0 (2026-12-06)

Highlights and notes. They're kept in PageWick, not written into the PDF, so other apps don't see them yet.

### Marking up
- Highlight, underline or strike through text: long-press to select it, then choose from the menu. A mark can run over several lines and pages.
- Sticky notes: tap the note button in the bottom bar, then the spot on the page. Tap a note to read, change or delete it.
- Draw on the page with the pen, in five colours and three widths. One finger draws; two fingers still scroll and zoom. The eraser removes whole strokes.
- Tap a highlight, underline, strikethrough or drawing to select it, then change its colour, add a comment to marked text, or delete it.
- Undo and Redo for every change while the document is open: in the drawing tools, in the ⋮ menu, and on the "deleted" message.

### Finding them again
- An Annotations tab beside Contents and Bookmarks lists them all, page by page, with the marked text and your notes. Tap one to go to it.
- Show only one kind (highlights, notes, drawings…) or one colour.
- Export what's listed as a Markdown file in Downloads, or share it as plain text.

### Library
- Annotations move with a document when it's moved or renamed, and are included in library backups. Restoring a backup adds its annotations without duplicating ones you already have.

## 1.1.0 (2026-12-06)

### Reading
- Bookmarks: bookmark a page from the top bar, and find your bookmarks in a tab beside the table of contents. They're kept when a file is moved or renamed, and included in library backups.
- Share PDF: send the document you're reading to another app, from the ⋮ menu.
- Save page as image: save the current page as a PNG in Downloads, from the ⋮ menu.
- Two pages side by side: turn your phone or tablet sideways to read pages in pairs, like an open book. Turn it off in Settings or the ⋮ menu.
- Print, from the ⋮ menu, through Android's print dialog (any printer, or Save as PDF). Password-protected files print too, and a rotated view prints rotated.

### Library
- Favourites: star a document in Recent to keep it at the top, under Favourites. It stays there even after you remove it from Recent.

### Fixes
- Books that open with scanned pages (a cover, a title page) are now searchable when the rest of the book has text.
- At the largest text sizes, the page counter and the page bubble on the edge no longer overflow.
- A different PDF shared from Gmail or WhatsApp with the same name and size as an earlier one no longer opens the earlier copy.
- The updater checks a previously downloaded update again before installing it, and reports an installer error instead of stopping.

## 1.0.0 (2026-12-05)

The first public release: a complete PDF reader.

### Opening files
- Browse folders, or see every PDF on the phone in one list, sorted by name, date modified or size.
- Open PDFs from other apps with "Open with" or Share. Files that can't be opened where they are (from Gmail, WhatsApp, Drive) are copied in, and the copies can be managed in Settings.
- Recent list with a thumbnail and reading progress for each document.
- Password-protected PDFs. Passwords are never saved.
- Clear messages for damaged files, files that aren't PDFs, and files that have been moved or deleted.

### Reading
- Scroll continuously or one page at a time; fit to width or to page; rotate the view.
- Pinch and double-tap zoom.
- Table of contents, a page grid, go to page, and a page scrubber along the edge.
- Links inside the document; web links open in the browser after you confirm.
- Search with every match highlighted.
- Select text, then copy or share it.
- Reopens every document on the page and zoom you left it at, even after the file is moved or renamed, and after Android closes the app in the background.
- Normal, Sepia and Night page colours; keep the screen on while reading.

### Look and settings
- Two styles: Desk blotter (green leather and brass) and Material. Light, dark or follow the system.
- Works with TalkBack and at large text sizes; lays out for tablets and landscape.
- Back up the library (Recent, reading positions, thumbnails) to a .zip, and restore it.
- About screen with the open-source licences and a log you can read before sharing.

### Updates
- Optional update check: if you agree, PageWick asks GitHub about once a day for a newer release, downloads it with one tap, checks its checksum and hands it to Android to install. Off unless you turn it on; Settings → Updates also has *Check for updates*.

### Privacy
- No ads, no analytics, no accounts. The update check is the only thing that goes online.
