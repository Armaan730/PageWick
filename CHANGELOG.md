# Changelog

What changed in each release of PageWick. Versions follow [semantic versioning](https://semver.org/). Android and Windows each have a version number of their own; releases for Windows say so.

## Not released yet

### Fixes
- After *Save* in *Organise pages*, the reader could go on showing the old pages until you opened the PDF again. The saved file itself was right.

## Windows 0.1.0-beta.1 (2027-01-01)

The first PageWick for Windows. It's a beta: it does most of what the Android app does, but fewer people have tried it, so keep copies of PDFs that matter to you.

### Made for Windows
- PDFs open in tabs, in the window's title bar. One opened from Explorer goes to the window that's already open.
- The library has your folders on the left, a table or a grid in the middle and details of the chosen PDF on the right. You choose which folders it lists.
- The reader has a toolbar at the top, with contents, pages, bookmarks and annotations beside the page.
- The mouse and keyboard work as in Explorer: right-click menus, Ctrl and Shift to choose several, arrow keys, and Escape to go back.
- It follows Windows' light or dark theme and its accent colour, or ones you choose.
- *Print* opens Windows' own print dialog.

### The same as on Android
- Highlights, notes, drawing, bookmarks, search and page colours.
- *Sign*, *Fill in form*, *Organise pages*, *Extract or split*, *Combine PDFs*, *Compress PDF* and photos to PDF.
- Your PDFs stay where they are, and nothing is sent anywhere.

### Not in it yet
- Updates inside the app. Until then, download new versions from GitHub.
- *Recognise text*, and scanning with a camera.
- *Print* leaves out highlights, notes and drawings made in PageWick. *Save a copy with annotations* and print that to have them on paper.

## 1.9.0 (2026-12-26)

### Smaller PDFs
- *Compress PDF* saves a smaller copy of a PDF with scans or photos in it, for a website or email with a size limit. Choose *Sharp*, *Balanced* or *Small*, or the size to stay under, and compare a piece of a page before you save. The text stays text and the original isn't touched. It's in the reader's ⋮ menu and among the tools on Home, where it takes the place of *Print*; *Print* stays in the ⋮ menu.

### Contents and bookmarks
- Contents opens where you are: the chapter you're reading is open, with your section marked and how many pages it has left. Chapters you open stay open while you read the PDF.
- A long table of contents has a search button, to find a section by its name.
- A PDF without a table of contents offers its pages instead, with *Show pages*.
- Bookmarks show a small picture of each page and the section it's in, and the page you're on stands out.

### A livelier app
- *Continue reading* opens like a book: the page on the card grows and its cover swings open, with your page already underneath. It's also ready sooner than before. Going back closes it onto the card again.
- *Continue reading* on Home moves: when you come back from reading, the wick burns down to the page you reached and the flame flares. After that a light runs along the wick every few seconds, and rests when you haven't touched the screen for half a minute.
- Switching between Home, All PDFs and Folders is animated: the new tab slides in, and the highlight moves from one button to the other. The + button turns into the ✕, and the ways to make a PDF rise out of it. Switching is also smoother on slower phones.
- More changes are animated: the reader's bar at the bottom changes smoothly between reading, drawing, a selected mark and search, *Recent* and *Favourites* slide in on Home, and stars, bookmarks and ticks pop into place. *Remove animations* in Android's settings turns all of these off.

### Icon and page colours
- PageWick has a new icon: the page and bookmark you know, with rounder shapes, on sea teal. It also follows your wallpaper's colours if you use themed icons.
- The page colours are now *Normal*, *Sepia*, *Night* and *Black*. *Grey* and *Green* are gone; if you used one of them, your pages are *Normal* again.

## 1.8.0 (2026-12-25)

### A new look
- PageWick has a new style, *Expressive*: bold headings, big round corners and three colours that go together, in light, dark and black. Choose from Green, Oxblood, Navy, Walnut, Teal, Dusk and Black in Settings → Style.
- It takes the place of *Desk blotter*. If you had a leather, you get the colour of the same name. *Material* stays, with its colours and schemes, and has the new layout too.
- Home, All PDFs and Folders have a new layout: the tabs float over the list with a New PDF button beside them, titles are large, and rows and folders are cards.
- The reader has floating bars too: tools with their names at the bottom, the page showing between the buttons, and the page colours, pen colours and text tools right where you use them. Contents opens at the section you're in, and search has *Previous* and *Next* at the bottom.
- *Sign* and *Fill in form* have floating bars as well: *Signature*, *Initials* and *Date* are one tap away, and a form shows how much is filled in, with *Previous* and *Next* to go from field to field.
- *Organise pages*, *Extract or split*, *Combine PDFs* and *New PDF* have large pages on cards and floating bars. *Extract or split* shows its three ways side by side, and its button says how many PDFs or pages you'll get.
- Settings has larger rows with an icon each, and its sheets leave the screen bright, so you see a choice at once.
- Home has *Sign* and *Fill in form* among the tools. While selecting, it says how big the PDFs are together, and *Select all* takes every PDF listed.

### Fixes
- A PDF with the same name and folder as one you deleted in PageWick no longer gets the deleted one's bookmarks, annotations and reading position. The deleted one keeps them, for when you put it back from the trash.
- With the phone on its side and the keyboard up, you can see what you type in *Go to page*, the password dialog and notes.
- Pressing Back while PDFs are being deleted no longer leaves them in the list.
- Moving PDFs to or from an SD card shows how far it is.
- First pages on Home, All PDFs and Folders are sharper. All PDFs draws them again the first time, and a PDF you've opened before gets its sharper picture when you next open it.
- In the Material style, the scheme *Expressive* is now called *Playful*, so it isn't mistaken for the style.
- With very large text, Home's cards and tools now get the room they need, instead of breaking names in the middle of a word.
- In *Fill in form*, a value in Hindi or another script no longer loses its field's frame and colour on pages a PDF stores sideways. Undo is only on when there's something to undo, and a signature field says at once if the PDF's author doesn't allow signing.
- Typing on the page: leaving an empty text for another shows that one's text, and long text stays on the page.
- A signature in a form whose view is turned is saved the way you see it.
- Tapping where a link is while adding a note, or with a mark selected, no longer follows the link.
- Ctrl+C on a keyboard copies wherever the PDF allows copying, and only there.
- The tab for moving through pages is easier to see on *Night* and *Black* pages.
- *All PDFs* can be pulled down to refresh when only a few PDFs are listed.
- When only some PDFs could be moved to the trash, PageWick says how many. A PDF that can't be taken off its SD card is no longer left in both places by *Move*.
- Restoring an earlier version of a deleted PDF no longer lists it twice in Recent, and a PDF renamed since keeps its new name.
- A PDF put back from the trash and starred again no longer shows as missing in Favourites.
- *Search* in a scanned PDF says there's no text yet without cutting the words off, also on small phones.
- With the phone on its side, the field you're filling in stays clear of the buttons at the top, and lists keep clear of the camera and Android's buttons.
- The card that shows how far text recognition has got no longer covers things while you sign, fill in a form or draw.
- If Android closes PageWick in the middle of a long *Move*, the PDFs already moved keep their place in Recent, their star, bookmarks and notes.
- *Organise pages* no longer saves over a PDF that was changed after you opened it. It says so, and leaves the file alone.
- A PDF without any pages is reported as damaged, and two PDFs being saved at the same time no longer get in each other's way.

## 1.7.0 (2026-12-23)

### Fill in a form
- *Fill in form* in the reader's ⋮ menu, and a card when a PDF with fields opens: tap a field to type in it, tick a box, choose from a list, or sign a signature field. Undo takes back the last change.
- *Save* makes "Form (filled).pdf" in Documents/PageWick. The original isn't changed, and the values can still be edited in other apps.
- A form without fields, like a scan, can be filled by typing on the page: tap to put text or a tick where it goes.
- Hindi, ₹ and other scripts can be typed in both.
- If a PDF has a certificate signature, PageWick tells you before you fill it in.

### Sign a PDF
- *Sign* in the reader's ⋮ menu: draw your signature or initials with a finger, tap where they go, then move or resize them. Today's date can go on the page too.
- *Save* makes a signed copy in Documents/PageWick, ready to share. The original isn't changed.
- A signature can be kept for next time. It stays on your phone, and out of library backups and Android's own backup.
- This is a picture of your handwriting, as on paper, not a digital signature with a certificate. If a PDF already has one of those, PageWick tells you before you add yours.

### Text recognition
- *Recognise text* now works in PDFs that mix typed and scanned pages. Open a page without text and it's in the ⋮ menu; it reads only the pages that need it. Then you can search, select and copy their text, and *Save a searchable copy* for other apps.

### Annotations
- Drawing, and changing a highlight, underline, strikethrough or stroke, now have a ✕ at the top left to cancel. It takes back what you drew or changed, and asks first. The ✓ keeps it, as before.

### Fixes
- Opening a PDF from another app no longer ends on the last PDF you were reading, when Android had closed PageWick in the background.
- *Search* in the reader opens the keyboard straight away, also after you've scrolled. Before, you had to tap the search box first.
- Pressing Back just as a PDF finishes opening takes you back to your library, not to a PDF with nothing behind it.
- A PDF that arrives from another app while PageWick is saving or opening another stays on screen, and the other is there when you go back.
- Android's own backup, if it's on, no longer takes the copies PageWick keeps of your PDFs, the pictures of their pages or its logs to your Google account. Your library and notes can still be in it, and `PRIVACY.md` now says so.

## 1.6.1 (2026-12-20)

### Fixes
- On some phones with a custom Android build, PageWick could stay black after unlocking the phone, reopening the app or leaving the scanner, and *Scan with camera* could be missing from Home.
- The Annotations list no longer offers "Other colour" because of a sticky note. Notes are always the same colour, so use the *Notes* filter to find them.
- Underline and Strikethrough follow the text on pages a PDF stores sideways or upside down. They used to be drawn at its end, or above it. Remove and redo any you already have on such pages.
- The menu for selected text (Highlight, Copy and so on) no longer hides behind the reader's bars, and stays in reach after *Select all*.
- Restoring an earlier version works when the PDF's folder has been deleted: the folder is made again.
- When an earlier version can't be deleted, PageWick says so instead of "Version deleted", and *Delete all* still deletes the rest.
- The letters down the side of *All PDFs* always fit the screen.
- The first screen and About no longer say PageWick never uses the internet: it checks for updates if you turn that on.

## 1.6.0 (2026-12-17)

### Home
- *Tools* are rounded squares in the colour of your style, each with its name underneath.

### Reader
- Three more page colours: Grey, a soft Green, and Black for reading in the dark.
- The ⋮ menu is now a sheet that slides up from the bottom, with its items under View, Pages, and Share and save. Scroll or One page, Fit width or Fit page, and Rotate view sit at the top, and the sheet stays open while you try them. Undo, Redo and Document info are beside the PDF's name.

### Page tools and New PDF
- *Organise pages*, *Extract or split*, *Combine PDFs* and *New PDF* have new screens, with a bar at the bottom that says what you'll get before you save it.
- *Organise pages*: select several pages to turn, move, duplicate or delete them together, or drag them as one. *Move* sends them to the start, the end or after a page you type. Undo and Redo step through your changes, and pages you've moved show the number they had.
- *Extract pages*: tap the pages you want, or hold one to take every page up to it. The page numbers are filled in for you, and you can still type them.
- *Split* lists the PDFs it will make, with their first pages, before you save.
- *Combine PDFs*: tick several PDFs at once from a list of every PDF on your phone. Each shows its first page and which pages it becomes.
- *New PDF*: select several photos to turn, move or remove them together. Page size and picture quality moved into a sheet that says what each choice means.
- You can name a combined PDF, or one made from photos or a scan, before it's made.

### Settings
- Settings is a shorter list under clear headings, each row showing what it's set to. Style, Theme, Page colour and *PDFs open with* open in a sheet, and a new style or theme shows behind it as you choose.
- The Material style comes in six colours (brown, slate blue, sea teal, mist blue, sage and lavender) and six schemes, from nearly grey to vibrant. Choose Material under Style to see them.
- The Desk blotter style comes in five leathers: green and brass, oxblood and brass, navy and silver, walnut and copper, and black and pewter. Choose Desk blotter under Style to see them.
- *Black backgrounds*, under Theme, makes dark mode fully black, which can save battery on OLED screens.
- The list also shows how much space imported copies and earlier versions of PDFs take.

### Fixes
- Turning the pages while *Recognise text* is running no longer puts a page's words in the wrong places.
- Starring a large PDF in All PDFs or a folder keeps the star, even if you scroll on or leave before it's done.
- When you have two copies of a PDF, starring one no longer puts the star on the other.
- However many favourites you have, the PDFs you open still show in Recent.
- Black underlines and strikethroughs show on Night and Black pages, like black pen strokes.
- The outline round a selected mark is easy to see on light pages in dark mode.
- Messages with a button, such as *Underline deleted* with *Undo*, close by themselves after a few seconds instead of covering the bar until you swipe them away. With TalkBack on, they still stay until you dismiss them.
- The drawing tools fit narrow screens: slide them sideways to reach Undo and Redo.
- *Combine PDFs* asks before Back throws away a list you've reordered, removed from or named. *New PDF* asks after you've named it.
- With very large text on a tablet, the names in the bar for selected PDFs or pages are no longer cut short.
- TalkBack can choose a style, and a page colour.
- Files left behind when Android closes PageWick in the middle of something no longer take up space: they're deleted the next time it starts, once they're a day old.

## 1.5.1 (2026-12-15)

### Fixes
- Printing with the pages turned no longer changes how the open PDF is shown, and recognised text stays selectable afterwards.
- A PDF whose author turned copying off no longer offers Copy or Share for selected text, and its highlights don't keep the text.
- Search no longer says *No matches* after you turn the pages, change the fit or switch to two pages: it says how many it found, and the arrows start from the page you're on. It no longer jumps back to the first match when recognised text arrives, and starts as soon as you press search on the keyboard.
- A favourite taken out of Recent comes back to Recent on Home when you open it again.
- A favourite whose file is gone can now be removed from Home.
- Shared logs no longer show folder names that have spaces in them.
- A very long page number in *Extract or split* says it's out of range instead of showing an error.

## 1.5.0 (2026-12-14)

A new library: a Home to get back to what you were reading and start something new, every PDF on the phone with its first page, and folders that show where your PDFs are. Select several PDFs to combine, share, move or delete them.

### Home
- The library opens on Home. *Recent* shows your PDFs as pages side by side, newest first. The first, *Continue reading*, says which page you're on and narrows as you slide the row. *Favourites* follow, then *Tools*.
- *Tools* puts PageWick's tools in one place: Scan with camera, Photos to PDF, Combine PDFs, Extract or split, Organise pages, Recognise text, Print and Share PDF. The ones that work on a PDF ask which one first.
- Home, All PDFs and Folders are now tabs at the bottom of the screen, where your thumb is.

### All PDFs
- Every PDF on the phone shows its first page, its folder, size and date, and how far you've read it. The star works for PDFs you've never opened too.
- Chips under the search field show All, Favourites, Not opened yet, or one folder. The list is split under headings by date, letter or size. Sorted by name, a letter rail down the side jumps to a letter.
- *Show as grid* shows the PDFs as pages, three across on a phone.
- Search, sort, chip and view are remembered.

### Folders
- Folders lists the folders that hold PDFs, each with its newest first pages, how many PDFs it holds and the date of the newest. Sort them by name or date.
- Pin the folders you use most to keep them at the top. A pinned subfolder says which folder it's in.
- *Storage* at the end of the list opens every folder on the phone, and an SD card has its own row.
- Inside a folder, the path at the top takes you back to any folder above, and its PDFs show as in All PDFs, as a list or a grid.

### Selecting several PDFs
- Hold a PDF in All PDFs, Folders or inside a folder to select it, then tap others to add them.
- *Combine* joins them into one PDF in the order you picked them. *Share* sends them all to another app.
- *Move* puts them in another folder, chosen from every folder on the phone or SD card, with Undo. They keep their place in Recent, their stars, bookmarks, annotations and earlier versions.
- *Delete* asks first, then moves them to the phone's trash, where they stay for 30 days and can be restored with a file manager such as Files by Google.
- A folder left with nothing in it after a move or delete closes.

### Updates
- *What's new* in Settings shows what changed in the version you have, and Settings says when updates were last checked.
- Release notes in the update sheet show their headings and lists, with the buttons always in reach.

### Accessibility
- TalkBack no longer stops on each reading-progress bar to read a bare number, in All PDFs, folders and Recent; the page is read out in words, as before.

## 1.4.0 (2026-12-09)

Scanned PDFs can now be searched, selected and copied from: PageWick reads the text on their pages, on your phone. Also comments on selected text, and scrolling that feels like the rest of Android.

### Reading the text of scanned PDFs
- A scanned PDF is a set of pictures of pages, so until now it couldn't be searched or copied from. *Recognise text* in the reader's ⋮ menu reads the words on its pages. It's offered for PDFs with no text of their own.
- The pages are read one at a time on your phone, by Google's text recogniser built into PageWick: nothing is sent anywhere, and it works offline and without Google Play services. A small card above the bottom bar shows the page it's on, with a Cancel button. Keep reading while it works.
- Cancel stops after the page being read. Choose *Recognise text* again later to carry on from there. Leaving the document stops it too.
- When it's done, a message says how many pages had text, and whether any looked blank.
- The text is kept with the document, like your bookmarks: each page is read only once, and the text moves with its pages when you organise them. It's kept in earlier versions and library backups too. If another app changes the PDF, its recognised text is dropped, since the pages may be different; choose *Recognise text* to read them again.
- Recognises text in Latin script (English, French, Spanish, German and similar languages). Other scripts aren't read yet.

### Searching and copying recognised text
- Search finds recognised words, highlighted where they are on the page, just as in any other PDF. It works as soon as the first page has been read.
- In a scanned PDF that hasn't been read yet, Search says so and offers *Recognise text*.
- Long-press a word on a recognised page to select it, then copy, share, highlight, underline, strike through or comment on it, as on any other page.

### Saving a searchable copy
- *Save a searchable copy* in the reader's ⋮ menu saves "Book (searchable).pdf" in Documents/PageWick with the recognised words written in as invisible text, the way scanners make searchable PDFs. The pages look exactly the same, but other apps can now search, select and copy the text. Your scan itself isn't changed.
- The copy keeps your bookmarks, annotations and reading position. A password-protected PDF's copy keeps its password.
- PDFs whose author doesn't allow changes can't be copied this way. PageWick says so, and you can still search them in PageWick.

### Marking up
- *Comment* in the text selection menu: long-press to select text, choose Comment, and write your comment. The text is highlighted with your comment on it. Cancel leaves the text unmarked, and one Undo removes both the highlight and the comment.
- The button on a selected highlight, underline or strikethrough now says *Add comment* or *Edit comment*, and its editor is titled Comment, so comments on marked text are no longer called notes. Sticky notes keep the name Note.

### Scrolling
- *Scroll continuously* now moves like any other Android list. A small move stops where you leave it, instead of drifting on, which was most noticeable when zoomed in. A hard flick still carries the pages a long way, and the pages no longer bounce at the start or end of the document.
- Touching the screen while the pages are still moving stops them, in both reading modes. That touch doesn't show or hide the bars or follow a link.

## 1.3.1 (2026-12-07)

### Fixes
- *Scan with camera* always said "The scanner couldn't start" in 1.3.0. The scanner now opens. Making the app smaller for release had removed a part Google's scanner needs to start; only the released app was affected.
- After the scanner failed to start once, every later try failed too until PageWick was closed. Now each try starts afresh.

## 1.3.0 (2026-12-07)

Make a PDF from photos, or by scanning pages with the camera; rearrange the pages of any PDF; take pages out of a PDF, split it into several, or combine several into one; save a copy with your highlights and notes in it, for other apps to show.

### Starting a new PDF
- New PDF is in the top bar of the home screen, beside Settings. It offers *Scan with camera* (on phones with Google Play services), *Choose photos* and *Combine PDFs*.
- *Choose photos* opens Android's photo picker (on Android 11 and 12 without the photo picker, the system file picker). Pick as many as you like at once; they become pages in the order you picked them. PageWick sees only the photos you choose and needs no photo permission.

### Scanning with the camera
- *Scan with camera* opens Google's document scanner. It finds the page's edges, straightens a page photographed at an angle, and can clean it up (filters, and removing stains and fingers). Take as many pages as you need in a row, retake or delete any of them, then tap Done.
- The scanner can also find the page in a photo you already have: use its gallery button.
- The first time, Google Play services downloads the scanner, which takes a moment and shows its own progress screen.
- If the scanner can't start, PageWick says so and you can use *Choose photos* instead.

### Arranging the pages
- Before the PDF is made, every photo or scan is shown as the page it will become, on white paper of the chosen size.
- Tap a page to select it. Its tools take the place of the Create PDF button:
  - **Crop:** drag a corner or an edge of the frame to resize it, or drag inside it to move it. Lines at thirds help you line it up while you drag. *Reset* puts the frame back round the whole photo; *Done* keeps the crop; Back leaves the page as it was. With TalkBack, each edge of the frame can be adjusted by swiping up or down.
  - **Rotate:** turns the page a quarter turn clockwise. A landscape photo turned once gets a portrait page. Turning a cropped page keeps the same part of the photo.
  - **Move earlier** and **Move later:** move the page one place at a time.
  - **Remove:** takes the page out, with *Undo* on the message that follows.
- Or hold a page and drag it to another place; the other pages make room as it passes.
- *Add photos* and *Scan more pages* in the top bar add pages at the end, so photos and scans can be mixed in one PDF.
- Back with a page selected lets go of it. If you've made changes, Back asks before throwing them away.
- Photos taken sideways come out upright, as the camera recorded them.

### Page size and quality
- **Page size:** A4, Letter, or *Fit photo*, where each page takes the photo's own shape, its longest side as long as an A4 page's. It starts on Letter in the US, Canada, Mexico, the Philippines, Chile, Colombia and Venezuela, and on A4 elsewhere, then remembers your choice.
- A landscape photo gets a sideways page. Each photo is as large as fits on its page, centred, with nothing cut off.
- **Picture quality:** *Smaller* (150 dpi, smallest file), *Standard* (200 dpi) or *Best* (300 dpi, sharpest). Also remembered. A photo with fewer pixels than the quality needs is never blown up.

### Creating the PDF
- *Create PDF* shows its progress page by page, then opens the new PDF straight away. Back from it goes home, and it's in Recent like any other document.
- It's saved in Documents/PageWick as "Photos 2026-12-07 08.54.pdf", or "Scan …" when you started with the scanner. If that name is taken, Android adds a number.
- Saving works even if you haven't given PageWick access to all files.
- If a photo can't be read, nothing is saved: PageWick says which page it is and selects it, so you can remove it and try again.
- The copies of your photos and scans that PageWick worked on are deleted when you leave the New PDF screen.

### Organising pages
- *Organise pages* in the reader's ⋮ menu shows every page of the document. Tap a page to turn it, move it earlier or later, duplicate it or delete it (with *Undo*), or hold it and drag it somewhere else.
- **Save** changes the file itself. PageWick writes the new version next to it, opens it again to check it, and keeps the old version in its own backups before replacing it, so a failed save never damages the original.
- **Save as copy** leaves the file alone and saves "Book (edited).pdf" in Documents/PageWick, with a button to open it.
- Bookmarks, highlights, notes, drawings and your reading position move with their pages. A deleted page takes its own with it; a duplicated page gets copies of them.
- The table of contents and links inside the document still go to the right pages.
- Password-protected PDFs keep their password, and you aren't asked for it again after saving.
- If the folder can't be written to, PageWick says so and suggests *Save as copy*. Other apps see the changed file straight away.

### Extracting and splitting pages
- *Extract or split pages* in the reader's ⋮ menu saves some or all of a document's pages as new PDFs in Documents/PageWick. The document itself stays as it is.
- **Extract pages:** type the pages you want, such as "1-3, 7, 10-12". They go into one new PDF in the order you type them, so "10-8" puts them backwards and a page can appear twice.
- **Split:** saves all the pages as several PDFs, either a set number of pages in each (10 to start with for longer documents) or one PDF for each range you type.
- The screen tells you what it will make before you save ("Makes 12 PDFs."), and points out page numbers that aren't in the document.
- The new PDFs are named after their pages, like "Book (pages 1-3, 7).pdf", and take the bookmarks, highlights, notes and drawings of their pages with them. The table of contents and links of the pages kept still work, and a password-protected PDF's pages keep its password.
- Splitting shows how far it's got and can be cancelled; the PDFs already saved are kept. When there's only one new PDF, a button opens it.

### Combining PDFs
- *Combine PDFs* (from New PDF on the home screen) or *Combine with other PDFs* (from the reader's ⋮ menu, starting with the document you're reading) puts the pages of several PDFs into one new PDF.
- Add PDFs one at a time with *Add PDF*, and drag them by their handles into the order you want. The same PDF can be added more than once. Password-protected PDFs ask for their password when added.
- The new PDF is saved in Documents/PageWick as "Combined 2026-12-07 11.30.pdf" and opens straight away. The PDFs you combined stay as they are.
- The combined PDF has no password, even if some of the PDFs in it had one (the screen tells you), and no table of contents.

### Earlier versions
- Whenever PageWick saves changes over a PDF, it keeps the version it replaced. *Earlier versions* in the reader's ⋮ menu (when the PDF has some) and *Earlier versions of PDFs* in Settings list them, with when each was replaced, its size and its folder.
- **Restore this version** puts the file back as it was, with the bookmarks, highlights, notes and drawings it had then. The version it replaces is kept in the list, so you can switch back. If the file has been deleted, it's put back where it was.
- **Save as copy** saves the version as "Book (earlier version).pdf" in Documents/PageWick, leaving the file as it is.
- **Delete this version**, or *Delete all*, frees the space. PageWick keeps the 20 newest versions, up to 512 MB in all; the oldest go first.

### Highlights and notes in other apps
- *Save a copy with annotations*, in the reader's ⋮ menu (when the document has some) and in the Export menu of the Annotations list, saves "Book (annotated).pdf" in Documents/PageWick with your highlights, underlines, strikethroughs, notes and drawings written into the PDF. Other apps, such as Chrome, Firefox or Adobe Acrobat, show them, and list the notes and comments.
- In other apps highlights are a see-through yellow, so the text under them stays readable.
- The copy keeps your bookmarks and reading position, and a password-protected PDF keeps its password. The document itself stays as it is.
- Some PDFs' authors don't allow annotations to be added; PageWick says so and saves nothing. You can still save the annotations as Markdown.

### Reading
- Flicking through a document now carries the pages much further: a quick flick moves about six pages where it used to move one or two, about as far as a list scrolls in other apps. A slow drag still stops where your finger lifts, and *One page at a time* still turns one page per flick.

### Fixes
- Highlights, notes and other annotations made in other apps were drawn with a blue box like a link, and tapping them did nothing. They now look as their app made them, and a tap on one works like a tap on the page (for example to show the bars or place a note).
- Coming back to PageWick while a document was open (after switching to another app, or from the home screen) could replace the page with "Something went wrong". The document now stays as you left it.

### Privacy
- Google's scanner comes with a usage-reporting component that would send details about your phone and the app to Google from inside PageWick. PageWick removes it, so PageWick itself still sends nothing, and it asks for no new permissions.
- The scan screen belongs to Google Play services, which uses the camera on its own behalf (PageWick has no camera permission) and is covered by Google's privacy policy. PRIVACY.md explains this.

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
