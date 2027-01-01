# Decisions

Newest first. Each entry says what was decided and why.

## 2027-01-01 — Windows: a beta with a version of its own

One project and one `main`, but the two apps are released separately: Android stays stable while Windows is a beta. The user agreed to this instead of splitting the code, most of which is shared.

- **Windows starts at 0.1.0-beta.1 and keeps its own numbers,** also once it's stable (1.0.0). Calling it 1.9.0 would say it's as tried as the Android app, and a fix for one would leave gaps in the other's numbers. This replaces "the same number for both".
- **The number is given to the build** (`--build-name`); `pubspec.yaml` stays Android's. Settings → What's new looks for `## Windows <version>` in CHANGELOG.md.
- **Tags are `windows-vX.Y.Z`,** and a release for Windows is never GitHub's "Latest", where phones look for their update.
- **An urgent fix for Android** can start from its last tag, without the work on Windows since.
- **PRIVACY.md has a part on Windows:** the library stays after uninstalling, and other programs can read it there.

## 2027-01-01 — Windows: choosing a PDF for a tool

A tool on Home that needs a PDF (Sign, Fill in form, Organise pages, Extract or split, Compress PDF, Share PDF) asked for it in the phone's sheet, with recent PDFs only. On Windows it's a dialog now, `ChoosePdfDialog` in `choose_pdf_windows.dart`, made of the same parts as Combine's *Add PDFs*. Android keeps its sheet.

- **The title says what for:** "Choose a PDF to sign".
- **The five opened last come first,** then every other PDF in the library, in All PDFs' order, each listed once. One opened from outside the library's folders is there too.
- **A click chooses, a second one takes it,** as in the library. The keyboard stays in the search box: typing finds, the arrows choose and Enter takes.
- **Browse folders opens Windows' own dialog** over this one, so cancelling it goes back to the list.
- **Text boxes show the accent colour when they have the focus.** They were meant to all along, but the two edges counted as equal, so Flutter never drew the second.

## 2027-01-01 — Windows: an icon of its own

The Windows app's icon is a blue page with a honey bookmark and white lines. The user chose it from 19 drawings, "2. Teal page", and asked for Windows' blue. Android's icon stays sea teal.

- **No tile behind it.** Windows 11's own icons have a shape of their own, and the page is larger that way: in the taskbar an icon is only 24 pixels.
- **The blue is light at the top left and dark at the bottom right** (`#38A3F3` to `#0062BA`), with Windows' own blue, `#0078D4`, near the middle.
- **Up to 24 pixels it's a simpler drawing,** with two lines instead of four and its edges on whole pixels.
- **Still drawn by `tool/make_icon.py --windows`,** which also writes the installer's two pictures: the large one at the side (`setup.png`) and the small one (`setup_small.png`).
- **PDFs that open in PageWick get the same icon.**

## 2027-01-01 — Windows: the installer

`PageWick-Setup.exe` (17 MB, 56 MB installed), made by Inno Setup from `windows/installer.iss`. Steps in docs/releasing.md.

- **For this user only,** in `%LOCALAPPDATA%\Programs\PageWick`, so Windows doesn't ask for an administrator. It adds PageWick to the Start menu, and to the desktop if asked.
- **PageWick is in *Open with* for PDFs and in Windows' Default apps,** but doesn't become the default: Windows lets only the user choose that.
- **An update is the new installer, run over the old version.** It finds the old one by `AppId` (`com.armaan730.PageWick`), which must never change. What the new version no longer has is removed.
- **PageWick has to be closed first.** Setup asks for it, by the lock that keeps PageWick to one window, rather than closing it: a form or a signature may not be saved.
- **Uninstalling leaves the library** (`%APPDATA%\com.armaan730\PageWick`), so installing again brings everything back.
- **Microsoft's C++ runtime comes along,** beside the app (`windows/CMakeLists.txt`). PageWick doesn't start without it, and a clean Windows may not have it.
- **Not signed,** so Windows' SmartScreen warns about it. A certificate costs money every year; the README will explain the warning when the beta is out.
- **The profile build has an installer of its own** (`/DTrial`, "PageWick Debug"), to try installing without touching the real one.
- **Not done:** a Windows version for Arm (the 64-bit one runs there, translated), and `winget`.

## 2027-01-01 — Windows: one window

Windows starts a program again for every file opened with it. The second PageWick now hands its PDF to the window that's already open, where it gets a tab, and ends (about 0.3 s). Two windows would each save their own tabs, and the last one closed would win. Android isn't touched.

- **No package** (PLAN.md expected one). `windows/runner/single_instance.cpp` is about 100 lines on Windows' own means: a named lock that the running PageWick holds, a mark on its window, and a message (`WM_COPYDATA`) with the paths. Nothing is listening on a port or a pipe.
- **The window comes to the front,** also from minimised, and so does a dialog that's over it. Starting PageWick again without a file does just that.
- **The last time's tabs come back first,** then the PDFs that were opened. Those that arrive while the app is still starting wait in the runner until it asks for them (`pagewick/files`). Several files on one command line all open; it used to be only the first.
- **A start while the window is closing waits for the end** and then opens a window of its own.
- **If the running PageWick hangs, or runs as administrator, a second window opens** after some seconds. That's better than a PDF that doesn't open.
- **Debug and profile builds have a window of their own,** as they have a library of their own.
- **Not done:** PageWick isn't in Explorer's *Open with* by itself. The installer adds that (see the entry above).

## 2026-12-31 — Windows: printing

*Print* is in the reader's ⋯ menu on Windows, with Ctrl+P. Android isn't touched.

- **Windows' own print dialog** (`PrintDlgEx`, in `windows/runner/printing.cpp`): the printer, the pages, copies, both sides and the printer's own settings. On Windows 11 it's the new one. It says "This app doesn't support print preview": Windows only shows one for apps that print through its newer system (`PrintManager` with Direct2D), which is a much bigger job. The reader shows the same pages anyway.
- **PDFium draws the pages into the printer** (`FPDF_RenderPage`, in `lib/core/pdf/page_printer.dart`), not as pictures. Text and lines are as sharp as the printer can make them, and only see-through parts of a page become pictures. No package: `printing` brings a second PDFium.
- **Form fields and annotations become part of the page first,** in memory only, because PDFium leaves form fields out when it draws for a printer. Chrome does the same.
- **A page is made as large as the printer can print it,** in the middle of the paper, and turned a quarter if it lies the other way. The dialog starts with the paper on its side if the first page is wide. The paper isn't changed from page to page, because some printers then start a new sheet in the middle of printing on both sides.
- **The printer makes the copies.** If PageWick did, the second copy of a PDF with an odd number of pages would start on the back of the first.
- **A dialog shows the page being printed, with Cancel** (`printing_dialog.dart`). On Android the system prints without the app; here PageWick does the work, so the PDF's tab and the window can't close until it's done. The other tabs can be used meanwhile, since the pages are drawn one at a time.
- **It prints the file, as on Android:** annotations made in PageWick aren't on the paper unless you print a *Copy with annotations*.

## 2026-12-31 — Windows: the page tools

Organise pages, Extract or split, Combine PDFs, New PDF from photos, Crop photo, Compress PDF, Earlier versions, Move to and drawing a signature have the plain Windows 11 look, as on "Windows 11 tools" on the design canvas. The user saw samples in frosted glass too and chose the plain one. Android isn't touched.

- **A tool is two parts** (`WindowsTool` in `lib/features/tools/windows_tool.dart`): the pages in the lighter panel on the left, under the tool's name and its commands, and the choices on the right with the main button always in sight at the bottom. On the phone the same choices come in sheets, one after another.
- **Small jobs are dialogs** (`WindowsDialog`): where to move pages or PDFs, adding PDFs, a size limit, a signature. Every other sheet from the bottom is a dialog on Windows too (`showFloatingSheet`).
- **Pages are selected as in Explorer** (`WindowsPageGrid` in `windows_page_grid.dart`), with the same keys as the library's list. A click selects one page, Ctrl adds and Shift takes every page between; the tick box adds without a key, and so does a finger. In *Extract*, where picking many pages is the whole job, every click adds a page or takes it off.
- **A dragged page moves when it's dropped,** with a line where it will go. On the phone the pages make room while dragging, which with a mouse and many small pages is restless.
- **Escape first unselects, then closes.** A selection alone never keeps a tool, a tab or the window open: only real changes are asked about.
- **The choices stay beside the pages in a narrow window,** 240 pixels wide instead of 300. The drawing had them below the pages, but the smallest window is only 400 high.
- **Earlier versions has the whole tab,** without the library's list that the drawing had beside it, since it opens from the reader too.
- **Names for new PDFs are typed at the side** instead of in a dialog, and Crop has a box for each edge, which also serves a screen reader.

## 2026-12-31 — Windows: the mouse and the keyboard

The library's list, menus and Back work as in Explorer. Android isn't touched.

- **The list has the keyboard as a whole** (`WindowsList` in `windows_list.dart`), for the table and the grid both. The arrows, Page Up, Page Down, Home and End select, with Shift they add, and with Ctrl they only move. Space selects and Ctrl+Space adds. Enter opens, Delete asks and then deletes, and Tab goes on to the next part of the window. Focus on each row, as before, meant one Tab for every PDF, and lost its place when the row scrolled away.
- **A frame shows where the keyboard is,** from the first key until the next click. A screen reader is told that the row has the focus.
- **Folders are gone through too, but never selected,** since nothing can be done with several of them. One click still opens a folder.
- **Shift+click** selects from the last click to this one.
- **Down or Enter in the search box** goes to the first PDF found.
- **Alt+Up, Alt+Left and Backspace** go up a folder, and so does the mouse's Back button. The keyboard is then on the folder that was left.
- **The right button opens a menu,** as do the Menu key and Shift+F10: for the selected PDFs (the same commands as the panel at the right, from `pdfCommands`), a folder, Home's cards, and a tab, which can also close all the others. Right-clicking a PDF that isn't selected selects it first.
- **Escape closes a screen that lies over a tab,** such as Organise pages, and so do Alt+Left and the Back button. Each is the same as Back, so a screen with something unsaved asks first. In the reader the Back button goes back after a jump, as Alt+Left does.
- **Tab goes through one part of a window after another:** the side, the middle, the details; in the reader the list, the pages, the annotations.
- **Not done:** keys and right-click menus inside the tool screens (selecting pages in Organise, for example) come with those screens' Windows look.

## 2026-12-31 — Windows: the tabs in the title bar

The last of the four steps of "Tabs and panels". The tabs are now in the window's title bar, with Windows' three buttons at their right, so a PDF gets 32 pixels more height.

- **The app draws the title bar, and Windows still runs it.** The runner (`windows/runner/title_bar.cpp`) tells Windows which part is a place to move the window by and which are the buttons. Moving, a double click, the window's menu and the layouts at the maximise button are therefore Windows' own. Drawing buttons that only call "maximise" would have lost those layouts.
- **No package for it.** `window_manager` and `bitsdojo_window` do more than this and don't show the layouts at the maximise button. The app only sends three numbers: the bar's height, where the tabs end, and how wide a button is (`AppWindow` in `title_bar.dart`).
- **There's always 48 pixels to move the window by,** however many tabs are open. The rest scroll, as before.
- **The window can't be made smaller than 640 × 400,** so the reader's toolbar always fits at the usual text size.
- **During the welcome** the bar shows PageWick's name in place of the tabs.

## 2026-12-30 — Windows: PDFs in tabs

Several PDFs can be open at once on Windows, each in a tab over the window, with the library in the first one (`lib/features/tabs/`). At first the strip sat under the ordinary title bar (see the entry above). Android opens one PDF at a time, as before.

- **A PDF is open once.** Opening it again, from anywhere in the app, goes to its tab. A tool chosen for it in the library starts there, unless a form or a signature is being worked on.
- **The tabs come back at the next start,** with the same one in front. A PDF is only read once its tab is in front, so many tabs don't slow the start.
- **Each tab has its own screens.** Organise pages, for example, covers its own tab alone, and the others can still be used. A copy that PageWick saves opens in a new tab beside the original; *Save* over the PDF stays in its tab.
- **Nothing unsaved is lost quietly.** Closing a tab or the window, and deleting or restoring a PDF that's open, first asks about a form, signatures or a tool that isn't finished. The window asks through a channel of its own (`pagewick/window`), because Flutter's own question isn't reliable (docs/gotchas.md).
- **A tab follows its file:** it goes along when the library moves the PDF, and closes when the library deletes it.
- **Closing a tab goes back to the one that was in front before it,** not to its neighbour.
- **+ in the strip opens a PDF from anywhere,** and takes the place of *Open a PDF* in the library's list. Back and the PDF's name are gone from the reader's toolbar, since the tab does both.
- **Keys:** Ctrl+O opens, Ctrl+W closes, Ctrl+Tab and Ctrl+Shift+Tab go round. The middle mouse button closes a tab.
- **Every screen opens a PDF with `openDocument`** (or `openInPlaceOf`, for a screen that made one), in `open_document_screen.dart`. They push a screen on Android and use a tab on Windows.
- **Two PageWick windows at once** each saved their own tabs, so the last change won. Since 2027-01-01 there's only one window (see the entry above).

## 2026-12-30 — Windows: the reader

The reader as drawn on "Windows 11, redesigned", in the look of the entry below. Android's reader is as it was.

- **Every tool is in the toolbar over the pages** (`windows_toolbar.dart`), and nothing lies on them but short hints. While drawing, changing a mark, signing or filling in a form, the middle of the toolbar has the tools for that, with *Done* or *Save*. Back and the PDF's name were at its left until there were tabs.
- **Lists stand beside the pages** (`windows_reader.dart`, `windows_panels.dart`): contents, bookmarks or small pages on the left, with Find in their place while searching, and the annotations on the right. They stay open, also for the next PDF. Under 1044 pixels there's room for one of them, and under 800 they lie over the pages until something in them is chosen.
- **Zoom is in percent of the size on paper,** from 10 to 600. A PDF opens at 100%, or at its whole width if the window is narrower. *Fit width* and *Fit page* go by the page being read. Pages fitted to the window stay fitted when a list opens or the window changes size.
- **Going to a page keeps the zoom,** also when a link or the contents ask for another. pdfrx's own jumps would change it, so the reader has its own on Windows (`_showPage`, `_showDest`).
- **Highlight can be left on:** text is then highlighted as soon as it's selected. Otherwise selected text gets a small menu beside it, and a double click selects a word.
- **Two pages side by side are off by default on Windows.** Nearly every window is wider than it's tall, so every PDF would have opened that way. This changes the entry of 2026-12-29.
- **A scroll bar takes the place of the page tab** at the edge, which is made for a thumb.
- **Keys:** Ctrl+F, Ctrl+Z and Ctrl+Y, Ctrl with + − 0, Page Up, Page Down, Space, Home, End, the arrows, Alt+Left for back, and Escape, which steps out of what's being done but never out of the reader. More of them, and right-click menus, come with their own step.
- **Not changed yet:** the other screens a tool opens, such as Organise pages and drawing a signature, still have the phone's layout.

## 2026-12-30 — Windows: the Windows 11 look

The user asked for the look of ordinary Windows 11 apps ("Windows 11, redesigned" on the design canvas), after a first Windows version that looked dated and one of glass. The theme, the library, Home and Settings have it. The reader and the tool screens keep the phone's bars, in Windows' colours, until their own steps.

- **Only the Windows app changes.** `buildWindowsTheme` (`lib/app/theme/windows_theme.dart`) takes the place of the two styles there. Android's look is untouched.
- **A tinted window with one lighter panel on it,** cards with a thin line, small corners, controls 32 to 36 pixels high, and Windows' own font, Segoe UI Variable. What's chosen is grey with a short bar in the accent colour. The accent is only on what matters.
- **The accent colour is the one set in Windows,** read from the registry at the start and whenever the window is back in front. PageWick's seven colours can be chosen instead. A colour that can't be read as text, like yellow on white, gives way to its next darker shade. Style, colour scheme and black backgrounds aren't offered on Windows; what a phone has set for them stays as it is.
- **The title bar gets the window's tint** through Windows. The see-through "Mica" isn't used, because Flutter's view can't be seen through, so the tint is a plain colour.
- **Windows' own icons, in a font of our own.** `tool/make_windows_icons.py` takes about fifty from Microsoft's Fluent icons (MIT) into a 12 KB font. Their Flutter package would have added about 1.4 MB to the Android app (docs/gotchas.md).
- **Settings is a place in the window,** like the folders, and its choices are made in a list on the row instead of in a sheet.
- **Typing in the search box on Home** goes on in All PDFs.

## 2026-12-29 — Windows: tabs and panels, the library first

The user picked layout 3 on the design canvas, "Tabs and panels", in place of the side rail of the entry below. It's built in four steps, each on a branch of its own and usable after each: the library, the reader's panels, several PDFs open in tabs, and the tabs in the title bar.

- **The library is one window** (`lib/features/library/library_window.dart`): Home, All PDFs, Favourites, Not opened yet and the folders in a list on the left, the PDFs in a table or grid in the middle, and the chosen PDF on the right. Under 1080 pixels the details open over the list from a button, and under 840 the list on the left shows only its icons.
- **One click chooses a PDF and two open it,** as in Windows' own Explorer. Ctrl and a click choose several. A click on a column's name sorts by it.
- **Added to the drawing:** *Not opened yet*, and *Move* and *Delete* in the details, because the phone has them too. *Open a PDF* is in the list on the left until there are tabs.
- **The phone's library is as in v1.9.0 again.** The first step had fitted it to Windows in a few places, and Windows no longer uses those screens. What both share is in `pdf_selection.dart`, `pdf_row.dart`, `pdf_grid.dart` and `home_tab.dart`.
- **Two pages side by side stay on by default,** so a PDF's first page sits on the right, like the cover of an open book.

## 2026-12-28 — Windows: work on short branches, basics first

The user wants PageWick on Windows too, without risk to the Android app. A trial in a separate copy (2026-12-27) showed that nearly everything already works there.

- **One project, one `main`, a short branch for each step** (`windows-basics` is the first), merged once both versions are tested. Betas for Windows go out as pre-releases, which the Android updater never sees; later, each release carries both files. A release without an APK must never be marked "latest": phones would find no update.
- **The layout will be a side rail** (option 2 on the design canvas), in the step after this one. (Changed on 2026-12-29: tabs and panels, above.) Until then Windows shows the phone's layout.
- **Android stays the default.** Code asks `onWindows` (`lib/core/platform/on_windows.dart`), and everything else goes Android's way. Only what depends on the computer's own files asks `Platform.isWindows`, so that the tests on this PC check it for real.
- **The user chooses the folders** PageWick looks in, and Documents\PageWick, where new PDFs go, is always one of them. Looking through the whole PC would be slow and bring up other programs' PDFs. The folders take the place of All files access: no folder yet, and the lists offer to choose one. Taking a folder off the list touches no files.
- **PDFs are read into memory on Windows.** Windows refuses to replace, move or delete a file that is open, and PDFium keeps it open. It costs memory for very large PDFs.
- **Delete uses the Recycle Bin,** one file at a time. Windows itself asks first if a file can't go there.
- **The library is in `%APPDATA%\com.armaan730\PageWick`,** and debug and profile builds have their own, `PageWick Debug`. These names must never change, like the app ID.
- **PDFs that are only in OneDrive's cloud get no picture in the lists,** because drawing it would download the whole file.
- **Not there yet:** printing, text recognition, the scanner and updates in the app. None of them is offered on Windows meanwhile.
- **New packages:** `file_selector_windows` (BSD-3-Clause), used for Windows alone, and `win32` (BSD-3-Clause), which `share_plus` already brought in.

## 2026-12-26 — README pictures on a plain card

The user wanted a simple, plain background that belongs to the page. It replaces the sea teal with the burning wick of the entry below.

- **The card is the grey GitHub uses for code blocks,** and the captions have GitHub's own text colours.
- **Each picture is made twice,** for GitHub's light theme and its dark one, and the README picks with `<picture>`, as it does for the logo. One picture for both would be a bright box on a dark page, or the other way round.

## 2026-12-26 — The light on the wick is drawn without a gradient

Found while trying v1.9.0 on an Android 11 emulator that draws with OpenGL: the Continue reading card had lost its page number and its arrow, because Flutter can't draw most gradients there and then leaves out what comes after (docs/gotchas.md). The light and the glow are now triangles with a colour at each corner, which look the same except that the light stops 2 pixels before the round ends of the line. A test keeps gradients out of the wick.

## 2026-12-26 — README: new pictures, background and logo

- **The background is the app's own reading progress.** A wick runs behind the phones and has burnt further in each of the four pictures, with its flame lighting the sea teal of the icon. It replaces the green card with a gold rule, from the style that went in v1.8.0.
- **The screens are drawn by `flutter test`** (`tool/readme_screens.dart`): the real app, PDF engine and fonts, with sample PDFs as its library. The emulator kept closing by itself on 2026-12-26, and by hand the pictures took dozens of steps; now three commands make them all.
- **A fourth picture** shows Fill in form, Organise pages and Compress PDF.
- **The logo is the icon with the name beside it,** in one version for GitHub's light theme and one for its dark theme (`tool/make_icon.py --logo`). The letters are shapes, because GitHub can't load the font for a picture.
- **The rules between sections are gone:** GitHub draws its own.

## 2026-12-26 — Continue reading opens like a book

The user found the plain opening flat. Now the page on the card grows to the size of the screen while its cover swings open, with the reader already lying under it. Going back, the reader shrinks onto the card and the cover closes over it.

- **`CardRoute`** (`lib/features/opening/card_route.dart`), only from the Continue reading card. Every other PDF comes in on `ReaderRoute` as before, and so does this one when large text leaves no room for the page on the card. If the page has gone from the card by the time the reader closes, the reader fades out.
- **The loading screen and the reader are two such routes, and the second goes on where the first has got to** (`startAt`). The file is open after 0.1 s, so the reader loads its page during the movement instead of after it.
- **So it's quicker, not slower.** On the user's phone, in profile mode, from the tap to the page being fully drawn: 0.30 to 0.38 s (8 runs) against 0.48 to 0.52 s before (14 runs). The first tap after starting the app: 0.39 s (one run). About as many late frames as before, opening and closing.
- **The cover shows the first page, as on the card,** and the reader opens where you were: that's why it swings open rather than just growing.
- **Android's preview while swiping back** isn't shown for a reader opened this way; it goes back into the card once you let go. Every other screen has it still.
- **Drawn at full size and only scaled,** so nothing is laid out again while it moves.

## 2026-12-26 — Continue reading burns down to the page you reached

Drawn first on the design canvas ("PageWick Expressive", page "Moving card"), and picked there by the user, who asked for a light like the green bar of Windows' copy window.

- **Back on Home after reading further,** the wick burns from the old page to the new one, counting the pages, while a light runs along it. When the light reaches the flame, it flares and the shape behind the arrow turns once, clockwise. The arrow itself stays still.
- **At rest the light runs along the wick again and again,** 1.1 s with a pause of 1.7 s. Only the wick, not the whole card, so it never crosses the book's name. The flame glows a little as it goes by; the shape doesn't turn.
- **After 11 runs, about half a minute, without a touch the light rests,** because of what it costs (below). A touch anywhere, coming back to Home or to PageWick, or a new page starts it again. The user chose this after the numbers from the phone.
- **`BurningWick`** (`lib/app/parts/wick_motion.dart`) does the timing and `Wick` the drawing. The page number, the turn and the wick are listened to apart, so a light on the wick paints only the wick. Nothing is drawn during a pause.
- **It stands still** under another screen, on another tab, scrolled away, and with *Remove animations*. It learns what was read by comparing with what the card last showed, so a PDF that has only just become the newest one shows its page at once.
- **On the user's phone, in profile mode:** the burn is smooth (252 of 256 frames on time, counting the reader closing). The repeating light takes about a third of one processor core while it runs (PageWick 22 to 24%, Android's screen composer 12%, 25 frames a second on average); at rest, and on another tab, it takes nothing. What that is in battery wasn't measured, since the phone was charging.

## 2026-12-26 — Grey and Green page colours are gone

The user dropped them. Normal, Sepia, Night and Black stay, in one row, or two rows of two where the names need the room. A phone set to Grey or Green shows Normal, as for any name it doesn't know. The README's picture of the page colours still shows six; it's to be made again for the next release.

## 2026-12-26 — More animations: the reader's dock, stars and ticks, Recent and Favourites

The user picked these three from a list. All are short, settle without a bounce, and stand still with *Remove animations* on.

- **The reader's docks are one dock that changes** (`TurningDock` in `lib/app/parts/turning_dock.dart`). Reading, drawing, a selected mark and the matches are given the same `GlobalKey`, held by the reader, so Flutter keeps one dock and only changes what's on it: the tools fade over, the pill grows or shrinks, and Draw's square button becomes the round Done. When a search has nothing to show yet, the dock slides away. A new dock in the reader takes the key too.
- **`InTurn`** (`lib/app/parts/in_turn.dart`) is the change itself, for the tools, the button's name, and Recent and Favourites on Home: the old one leaves as the new one comes in, and can't be tapped or read out meanwhile.
- **`Pop`** (`lib/app/parts/pop.dart`) is for stars, bookmarks and ticks. It moves only when something is turned on, never as a list scrolls, another page comes or the library has just been read: a key says which PDF or page it is, and whether the data is there.
- **The pen's colours open once its dock is there,** a frame later, so they fade in.

## 2026-12-26 — A new app icon

- **The page and bookmark, redrawn for the Expressive style:** a white page with round corners, four thick lines and a honey bookmark on sea teal (`#0D696F`). The user picked it as Q4, from drawings on the design canvas ("PageWick Expressive", page "App icon, third set"), over a dozen newer ideas and three other teals. It takes the place of the icon of 2026-12-02 (deep green and brass, a folded corner).
- **Still drawn by `tool/make_icon.py`,** which writes the Android files. The README's `docs/images/icon.png` is the same drawing in a circle.
- **The app's own default colour stays green.** The icon and the app share the honey and the white page.
- **The themed icon's page is cut round the bookmark** in one outline, because the bookmark now reaches the page's round corner, where a separate cut-out would fill in outside the page.
- **Checked on the emulator:** the launcher, the start-up screen in light and dark, and themed icons in Android's own preview.

## 2026-12-26 — Compress PDF: the screens

`lib/features/compress/`, from the reader's ⋮ menu and in *Print*'s place among Home's tools. It isn't in PLAN.md. It follows the drawings, except where noted.

- **Three sizes and a limit:** Sharp (200 dpi, quality 75), Balanced (150, 60; the default) and Small (110, 45). Below Small, small print breaks up, so nothing smaller is offered. A size limit takes the sharpest of these, or 130 dpi at 50, that fits.
- **The sizes shown are tried, not guessed:** two images (the largest, and one from the middle of the list) are made smaller at every level, and the rest worked out from those by their pixels. With one or two images it's exact; on the samples it was within about 2%. Trying a third took half as long again for no real gain. If a copy is still over the limit, the next level down is tried, and if none fits nothing is saved.
- **Each level is made from the image as it is**, never from one already made smaller: that blurred it, and the sizes came out a tenth too low.
- **Sizes here are counted in thousands** (`sizeLabel`), unlike the rest of the app. Limits may be meant either way, and staying under 2,000,000 bytes meets both. With 1024s, a 511,000-byte copy read "499 KB" beside a 500 KB limit it couldn't meet.
- **Compared on a piece of a real page:** the largest image's busiest part, on the left as it is and on the right as it would be. The limit's sheet hasn't a second one, as the drawing had: the one behind it changes with the choice.
- **Said before saving:** the copy of a locked PDF won't ask for a password; a certificate signature won't count (asked as for Sign). Refused: PDFs whose author turned anything off.
- **A PDF that wouldn't get a tenth smaller** is called already small, and offers *Extract pages* instead. The drawing's *Another PDF* was left out: ✕ does the same.
- **On the user's phone, in profile mode:** a six-page scan was saved in 2.5 s and a 30-page one (67 to 5.6 MB) in 13 s, with about 50 MB more memory. Checking the sizes took 5 to 6 s with three images, and 4 to 5 s with two.
- **Cancel** stops after the image it's at. The working files are in `save-work`, which start-up already tidies.

## 2026-12-26 — Making a PDF smaller: PDFium reads the images, PageWick swaps them in the file

A test before building Compress PDF: can PageWick make the images in a PDF smaller without harming anything else? Yes (`openPdfShrinker` in `lib/core/pdf/image_shrinker.dart`, and `saved_images.dart` for the file), but not by letting PDFium put the new images in.

- **PDFium can put a JPEG into an image (`FPDFImageObj_LoadJpegFileInline`), but then has to write the page again** (`FPDFPage_GenerateContent`), and that loses gradients, see-through edges and inline images. A plain scan survives it; a page made with a drawing program doesn't.
- **So the page is never touched.** PDFium saves a plain copy, which always has the same simple form: one table of objects, none packed into others, every length written out. PDFium finds and decodes the images, and their objects are swapped in that file, with the table's offsets moved. An image on a page is matched to its object by its stored bytes.
- **Left as they are:** one bit per pixel (small already, and a JPEG would blur the edges), stencils, images with a colour that's see-through, inline images, and any image a JPEG wouldn't make at least a tenth smaller.
- **Checked** at 150 dpi and quality 60: a made-up six-page 300 dpi scan went from 13.4 to 1.1 MB, a page of everything from 9.0 to 0.2 MB. No pixel differed by more than JPEG's own noise, in PDFium and in Windows' PDF engine. Text, outline and page count stayed the same, also for every sample in `test_assets`.
- **On the user's phone, in profile mode:** half a second for each 300 dpi page, and up to 85 MB more memory. A 30-page scan went from 67 to 5.6 MB in 14 s. PDFium's worker is only held for one image at a time, so the reader can draw in between.
- **The copy has no password**, since the swapped images would have to be encrypted again. A PDF that forbids printing, copying, annotating or changing is refused, because the copy would allow it.
- **Not done:** see-through edges, whose own images aren't made smaller.

## 2026-12-26 — Contents opens where you are

The table of contents opened with every chapter closed and forgot what had been opened, bookmarks were bare page numbers, and a PDF without contents got one line of text. Drawn first, then built as drawn.

- **The chapter being read is open and its section in sight**, with how many pages the section has left: up to where the next section that isn't part of it starts. An open chapter is a card holding its sections.
- **Chapters opened by hand stay open until the PDF is closed** (`_openedSections` in the reader's state, `OutlineList.opened`). Not in the database: it's about this sitting. The chapter being read is opened each time but not remembered, or every chapter read would pile up open. Entries are told apart by identity, since two may have the same name and page.
- **An open chapter is a sliver with a card drawn behind it** (`DecoratedSliver`), not one tall widget, so only what's near the screen is built even when one entry holds the whole book. The section is found by guessing how far down it is and correcting from what that built.
- **The sheet's heading is the PDF's name**, not "Contents" over a tab that says Contents.
- **Bookmarks show a picture of the page and its section's name** (`PagePicture`, in the reader's page colour). A removed one still stays listed until the sheet closes, and now says so.
- **Finding a section is offered only above 20 entries** (`ContentsTabs.findAbove`); fewer are quicker to look through. It looks in closed chapters too. Back leaves finding first, then the sheet.
- **A PDF without contents offers the page grid** (*Show pages*). A single page has no grid worth offering.

## 2026-12-25 — Switching tabs in the library is animated

After v1.8.0 switching between Home, All PDFs and Folders looked like a stutter on the user's phone. Timed there in profile mode, drawing only when the app asks to.

- **Nothing was animated.** The dock built a different widget for a selected tab than for the others, so Flutter made a new button on every tap, and the pill jumped. The page jumped with it, in two frames.
- **One animation now moves every tab's pill** (`_DockTabs`). `AnimatedSize` on each tab isn't enough: it gives up and jumps when the room it has changes from frame to frame, as it does while the pill beside it closes. With one animation the pills together never need more room than one open one.
- **The new tab slides in a little from its button's side and fades in**, in 300 ms (`Tokens.tabEnter`). With Android's *Remove animations* on, nothing moves.
- **The + turns into the ✕ (`MainButton.turned`) and the New PDF menu rises out of it**, the nearest choice first (`_Rising`, `Tokens.menuOpen`). It only faded in. The menu's dock is there from the start, exactly over the library's own, so it seems to be the same one.
- **The three tabs are made once** (`_HomeScreenState._tabs`). Home and All PDFs were built again on every switch, for nothing: the slowest frame took 17 to 20 ms to build, over the 16.7 there is at 60 fps.

## 2026-12-25 — The reader comes in quicker than other screens

The first page took longer to appear than in v1.7.0, and more frames were slow while scrolling (noted in the entry after reviewing the Expressive upgrade). Both were looked into on the user's phone, in profile mode, with a build where each suspect could be switched off.

- **The first page was slow because of the screen change.** Desk blotter had one of its own, 280 ms long. With it gone, every screen uses Flutter's standard one, 450 ms long, and pdfrx has the page fully drawn only near the end. From the reader appearing to the page being ready took about 410 ms with that, 225 ms with the old one.
- **`ReaderRoute` brings the reader in with the standard movement in 200 ms** (`Tokens.readerEnter`). The first page then took 1.64 to 1.73 s, against 1.79 to 1.81 s without it and 1.62 to 1.79 s in v1.7.0 (3 runs each). Leaving the reader, Android's back preview and every other screen are as they were.
- **The slow frames come from having bars over the page at all.** 8 to 10% of frames were over budget in hard flings, against 3 to 5% in v1.7.0; 2 to 4% with the bars off. The top bar, the dock and the rail each add a little. Switching off the shadows or the fade under the status bar made no clear difference, and neither did a `RepaintBoundary` round the bars. Left as it is: only hiding the bars during a fling would help, and that changes the design.

## 2026-12-25 — Moves and saves that are interrupted or overlap

Two points from an outside audit, both checked against the code first.

- **The library follows each PDF as soon as it's moved** (`PdfMover._follow`), not after the last one. Android closing the app in a long move to an SD card left every PDF already moved at its old path in the library. Opening one repaired that, by its hash, but another PDF turning up at the old path first would have taken over its bookmarks and notes.
- **A library update that fails is tried once more, and the file stays moved.** The audit proposed moving it back; that can fail as well, and is a second whole copy on an SD card. Earlier versions follow even when the library doesn't.
- **A save checks that the PDF is still the one that was opened**, by its hash, just before replacing it (`SaveFailure.changed`). The page order it saves is about that file. This covers another app's change as well as two saves at once. Restoring an earlier version checks that the file is still the one it just backed up. It costs one more read of the file for each save.
- **Each save has a temporary file of its own**, still next to the PDF, as a rename needs. What an interrupted save leaves there is deleted by a later save in the same folder once it's a day old: the start-up clean-up doesn't know which folders to look in. The PDF's name isn't in the temporary one, which could have got longer than Android allows.

## 2026-12-25 — Fixes from an audit of the Expressive layout

A list of contrast and layout problems was checked by measuring every colour combination and drawing the parts at 320 to 1280 dp and up to 200% text. Most were real, though small.

- **Continue reading's card has colours of its own** (`PageWickDecor.hero`). In Material's *Monochrome*, and *Fidelity* with some colours, the dark mode's primary container is as pale as the honey marks on it (1.1 to 1.9 to 1). Those two schemes use the secondary container there. The theme test asks for 3 to 1 in every look.
- **A sheet that doesn't dim the screen has an outline**, since in light mode it's the colour of what's behind it.
- **The selected text's dock is as wide as its tools** and stands over the middle of the text. It took the whole width, so on a tablet it was always mid-screen.
- **Page colours measure their names** to choose between one row and two, instead of going by the text size alone. The chosen one has an outline, as honey is faint on a pale sheet.
- **Typing with the phone on its side** has the buttons beside the field, and the panel is drawn over the top bar's fade.
- **The search box doesn't grow past 1.2 times.** Its bar has one height. In a scanned PDF it says "No text yet" beside *Recognise text*; the longer sentence was cut off even on a screen 411 dp wide.
- **`readableInsets` keeps clear of the system's things at the sides** (a cutout, the three buttons). A list that uses it shouldn't be in a `SafeArea` with sides as well.
- **The text recognition card hides while signing, filling in and drawing.** Recognising goes on.
- **Not real:** the reading dock and the selection bar at 200% (they fit), the letters at the edge of All PDFs (4.5 to 1 or more), and the text tools' dock touching the text (8 dp clear).
- **Left as they are:** switched-off choices at 38%, which is Material's own rule, and Material's cards on sheets of nearly the same colour, whose words are easy to read. A chosen tool that's off is readable now, though no screen has one yet.
- **Checked by tests** that fail on the code as it was, and by looking at drawn pictures; not on a phone.

## 2026-12-25 — Fixes from a third outside audit

An outside audit listed problems in Sign, forms, annotations, the library and saving. Each was checked against the code, and the doubtful ones tried out. Most were real, though small; CHANGELOG lists what users can notice.

- **A drawn value keeps its field's frame on turned pages** (`_setLook` in `form_filler.dart`). PDFium's own frame is turned by the field's `/MK /R`, which its calls don't tell, so `_boxTurns` works it out from the rectangles PDFium drew. For a page turned by 180 it can't tell, and takes the field as turned with its page.
- **A limit on the field above its box is found up to 1024 characters, not 256.** Finding it means typing into the field: 100 such fields take about 0.23 s on this PC, against 0.14 s before. 4096 would take 0.5 s.
- **Undo skips steps that change nothing** instead of not recording them: a step also marks where typing in a field began.
- **Every save has a work file of its own.** `copy.pdf` and `new.pdf` were shared by saves running at once.
- **A restored version takes the place of what was at its path** in Recent and Favourites, also when the file was gone, and is called what its file is called now.
- **The page rail's tab has a light outline on Night and Black pages only.** On white pages it's as designed.
- **Not real:** a crash when a photo is already loaded (tried; it draws at once), pages without width or height (PDFium makes them Letter), and lists without a controller that can't be pulled to refresh (Flutter lets them).
- **Left as they are, on purpose:** starring a copy moves the document to that copy (`addFavourite`); search, chips and folders work while selecting, so PDFs can be picked from several places; and the search box doesn't take the focus when text recognition ends, as the keyboard would come up by itself.
- **Still open:** in a PDF that forbids printing, selected text has no menu (docs/gotchas.md). pdfrx decides that.
- **Checked on an emulator** (Android 11): links while adding a note, Ctrl+C with copying allowed and not, the rail on Night, a signature field where changes are off, and signing with the view turned. The rest by tests, which fail on the code as it was.

## 2026-12-25 — Fixes after reviewing the Expressive upgrade

A review of the whole app after the switch-over found four bugs, all older than the new look, and some smaller things.

- **A file PageWick knows to be gone leaves its path** (`LibraryRepository.leavePath`). A different PDF at a known path normally counts as a newer version and takes over the old one's bookmarks, annotations and place, because other apps edit files that way. After Delete in PageWick it's simply another PDF, so the deleted one's row gets "gone:" before its path: it keeps its data and is found by its hash when the file is put back. The same goes for rows left at a path where PageWick puts a file itself (Move, a saved copy, Combine, a restored version), which it only does where there is none.
- **Not covered:** a PDF deleted in another app and replaced by one with the same name still looks like an edit, and so do PDFs deleted before this version.
- **Dialogs with typing use `TypingDialog`** (`lib/app/parts/typing_dialog.dart`). It scrolls, and brings the typed line back into sight when its room changes. On a phone on its side the number keys leave about 90 dp, so there the buttons go beside the field, not under it.
- **First pages are saved 360 pixels wide, not 160** (`thumbnailWidth`), for the larger cards. Older pictures are drawn again: in All PDFs because the width is part of their key, for opened PDFs when they're next opened (`ThumbnailCache.isSharp`).
- **A move shows its progress only after 0.3 seconds**, as within one storage it's over at once.
- **The first page is about 0.2 seconds slower than in v1.7.0, and more frames are slow to draw.** Measured on the user's phone in profile mode, versions taken in turns: the first page took 1.84 to 2.07 s now (5 runs), 1.59 to 1.71 s in v1.7.0 (5 runs) and 1.75 to 1.77 s in v1.0.0 (3 runs). While scrolling, 5 to 14% of frames were over budget now, against 4 to 5% in v1.7.0. The time goes into drawing, not into building widgets. Found since: see "The reader comes in quicker than other screens".
- **The 0.7 s noted for v1.0.0 can't be compared with these numbers:** v1.0.0 itself takes about 1.8 s on that phone now, so the phone or the conditions changed. Compare versions only when they're measured on the same day.
- **Checked on the user's phone:** a new PDF at a deleted one's path opens without its bookmarks, and the old PDF, put back, has them; *Go to page*, a note and the password dialog with the phone on its side; Contents opening at the section being read; first pages saved 360 pixels wide. Only covered by tests: the progress of a move to an SD card, and Back while deleting.

## 2026-12-24 — A third style, Expressive, built in steps

The user liked the Material Expressive designs (floating bars, three colours) and chose the three-colour version. It's built in eight steps, each checked before the next: the style itself, shared parts, library, reader, Sign and Fill in form, page tools and Settings, its other colours, then the switch-over. No release until the last one.

- **It should replace Desk blotter in the last step, not before.** Three styles would mean checking every screen three times for good. Until then Desk blotter stays the default and unchanged; Material stays for good. Each leather will move to its nearest colour.
- **Step 1 is colours, lettering and corners only** (`ExpressivePalette` in `tokens.dart`, `_expressive` in `app_theme.dart`). The layout is the same as in the other styles, so the bars don't float yet.
- **Three colours with one job each:** green for most things, honey for the main button and marks on the bars, lilac for a third group. Lilac has no place until the new layouts.
- **Green only at first;** the other colours came in step 7.
- **Atkinson Hyperlegible Bold for headings,** which the app has already. The designs used the heavier Atkinson Hyperlegible Next; adding it can wait until the big titles are built.
- **Step 2 is the shared parts** (`lib/app/parts/`): `FloatingDock` with `DockTool` and `MainButton`, `JoinedButtons`, `GroupedRow`, `ShapeBadge` and `Wick`. They take every colour from the theme, so Material can use the same ones. The new colours are in `PageWickDecor`: `barChosen` for a chosen tool, `badge` for the third kind of icon badge.
- **Names on a dock grow with the text size up to 1.3 times,** and one that still doesn't fit is drawn smaller, never cut off. Holding a tool shows its name at full size. A bar that grew to 200% would cover the page.
- **Pressing pulls a button's corners in,** through the button's own shape animation, so nothing is animated by hand; it's instant when the phone asks for less motion.
- **The parts can be seen on one screen** outside the app: `flutter run -t test/app/parts_gallery.dart`. The tests use the same screen.
- **Card corners are part of the theme** (`PageWickDecor.cardRadius`): 10 as before in the other two styles, 24 here. New cards use it, not `Tokens.blotterRadius`.
- **Step 3 is the library's layout** (Home, All PDFs, Folders, inside a folder, selecting). One switch in the theme turns it on, `PageWickDecor.floatingBars`, not a check of the style, so Material can have the same layout in the last step by setting it. The old layouts are untouched beside it until then.
- **The dock floats over the end of each list** (`extendBody`), so every list leaves room under itself with `dockInset`. On a phone on its side the large title goes smaller, and All PDFs drops it: the search field takes its place.
- **New PDF is on every tab,** as a menu over the faded screen (`new_pdf_menu.dart`). So Home's Tools lose Scan with camera and Photos to PDF, and gain Sign and Fill in form (`ReaderStart.sign` and `fillIn`). Settings isn't on All PDFs, as drawn; Home and Folders have it.
- **Pinning moved inside the folder.** Rows under All folders are too plain for a pin each; a pinned folder's card has the pin that lets it go.
- **Select all is new,** and only in this layout: the chosen design had it. It takes what the list shows, so a search or a chip narrows it.
- **Grouped rows count their gaps:** a row's height in All PDFs includes the 3 above it (`PdfListMetrics.row`), or the letters at the edge would jump to the wrong place.
- **Step 4 is the reader** (`floating_bars.dart`, and a floating version inside the existing bars, sheets and menu): pills at the top, a dock at the bottom with every tool's name, as the user asked. Contents, Pages, the page number over the wick, Note and Colour, with Draw as the main button. The page rail stays.
- **One dock at a time:** reading, drawing, a tapped mark or the matches of a search. The matches moved down from the search box, so Previous and Next are by the thumb and stay above the keyboard.
- **The pen's colours and widths fold away when the page is touched,** and tapping Pen brings them back. Left open, they'd cover the bottom corner of a last page, which then couldn't be drawn on.
- **Selected text gets a dock too,** next to the text, with Highlight standing out. Share and Select all are behind More. When a PDF forbids copying, Copy and Share go, and Select all is on the dock.
- **Page colours open over the dock without darkening the page,** so each colour is seen on the page itself.
- **Contents marks the section being read,** or the closed one it's in, and doesn't open sections by itself.
- **The menu's commands are tiles, in the same shapes as Home's tools,** with a star for Favourites at the top. Long names are shortened there ("Page as image").
- **Matches keep pdfrx's own colours,** which have to work on every page colour.
- **Large text was measured wrongly on Home** since its redesign: at 200% the cards and tools kept their normal layout and broke names inside words, because Android hardly enlarges big text and the check used size 100. Fixed for every style, as they share it.
- **Step 5 is Sign and Fill in form**, on the same switch. Signature, Initials and Date are tools on the dock with Save beside them, a hint above it says what to tap, and "2 added" is at the top right. The first list with every saved signature still opens by itself.
- **Fill in form goes from field to field on the dock**, round "4 of 9 filled" over a wick, and a list's choices open over the dock instead of in a menu.
- **Marks on the page are green here, blue in the other two styles** (`pageMark` in `page_mark.dart`). They follow the page's colour, not light or dark mode, as they're drawn on the page. The pale blue on empty fields is PDFium's own.
- **Different from the drawings:** Remove stays at the top left of a stamp, or it would meet Resize on a low one; a tool is lit only while it's held; and a typed value is shown in the dark ink it's saved in.
- **A main button that's off is solid grey**, not see-through honey: its name was too faint to read over a page.
- **Every tool sheet floats already** (`showToolSheet`), so the page tools' sheets do too, before step 6.
- **Step 6 is the page tools and Settings**, on the same switch. The four tools share their pieces (`floating_tool.dart`: `floatingToolTop`, `ToolHeader`, `ToolNameCard`, `dockTools`, `SliverDockSpace`), and any new page tool should use them. `ToolBarProgress` becomes a floating one by itself.
- **Organise pages always has its tools on the dock,** off until a page is selected, so nothing moves under the finger. There's one Save button: it asks whether to save over the PDF or as a copy, and says what changed.
- **Extract or split has its three ways side by side** instead of Split hiding two more, and the button says what it will do ("Split into 12"). The name of an extracted PDF is under the page field, as there's no bar to show it on.
- **Each page is on a card** (`PageTile`), so a selected one shows by its colour, rounder corners and a tick. Pages are wider for that: two in a row in New PDF, three in the other tools.
- **Settings' rows have their value under the name,** and each group's icons their own shape (`SettingsGroup.badge`, `SettingsIcon`). Its sheets don't darken the screen, so a style, theme or page colour is seen on it.
- **Step 7 is the other six colours** (2026-12-25): Oxblood, Navy, Walnut, Teal, Dusk and Black (`ExpressiveColour` in `tokens.dart`, the `expressiveColour` setting), each with its own main button and third colour. They're in the Style sheet, and Settings says "Expressive, navy".
- **Only their light sets were drawn.** The dark sets, and the few light shades the drawings leave out, have green's lightness step by step with the colour's own hue, so what can be read in green can be read in all of them. The theme test checks each in light, dark and black.
- **Black backgrounds keep the colour here:** the screen and the bars are black, and cards and sheets are one step darker than in ordinary dark mode. The greys Desk blotter and Material use (`Blacks`) left a sheet's buttons almost invisible.
- **Marks on the page follow the colour** (`pageMark` and `darkPageMark` in `PageWickDecor`); still blue in the other two styles.
- **Different from the drawings:** a saved part turns green in Split, not the first one; Combine PDFs, Crop photo and Settings' own screens weren't drawn and follow the others.
- The page grid, Go to page, Document info, *See all* and *Move to* only have the new colours so far.
- **Step 8 is the switch-over** (2026-12-25): Expressive is the default, Desk blotter is gone, and Material has the floating bars. A phone still set to Desk blotter opens in Expressive, in the colour named like its leather (green, oxblood, navy, walnut, black); nothing is asked or lost.
- **Both styles share everything but their colours** (`_build` in `app_theme.dart`): lettering, corners, layout. So the switch (`floatingBars`) and every old bar, sheet and card are deleted, about 5,000 lines, and a screen is checked once instead of three times.
- **Material's bars are dark in both modes too,** from its own scheme (`inverseSurface` in light, `surfaceContainerHighest` in dark), with the scheme's third colour for the main button.
- **Material's cards are one step stronger than its usual ones,** or they hardly show on a sheet. Its marks on the page take the scheme's colour instead of blue, which was too faint on the Night page. The theme test found both, and checks all 36 looks in light, dark and black.
- **Literata stays for one thing,** the "Aa" on the page colours, which stand for a page of a book.
- **Gone with the old Home:** the count of PDFs under the title, folding Favourites away (Recent and Favourites are now two sides of one row) and Continue reading shrinking as the row slides.
- **The start-up screen has Expressive green's background** in light and dark. It can't follow another colour or Material: Android draws it before the app runs.
- **What the floating bars cost, measured on the phone** (`perf_test.dart`, hard flings through the 1000-page book with the bars showing): about 7–9% of frames took longer than 16.7 ms to draw, against 4% in v1.7.0; the average is 7.3 ms against 6.3. Building frames is as fast as before. The round pills aren't clipped, which saves a little; the rest is simply having bars over the page (without them, about 2%). Runs differ a lot, so compare several of each in mixed order.
- **The first page of that book takes 1.8–1.9 s** in the same test. v1.7.0 took 1.7 s and v1.0.0 0.7 s, so most of it came in between those two. Not looked into yet.

## 2026-12-23 — A ✕ to cancel drawing and changing a mark

The user missed a cancel button there: the pen's bar and the bar for a tapped mark had only a ✓.

- **The ✕ is at the top left, as in Sign and Fill in form**, with the same bar (`SigningTopBar`) in place of the reader's. The reader's own bar is only hidden, so an open search is still there afterwards.
- **It takes back everything since the pen came out or the mark was tapped** (`AnnotationHistory.startEdit` and `undoEdit`), after asking. With nothing changed it just closes. Redo in the ⋮ menu can still bring the changes back.
- **✓ and Back keep the changes.** They're saved as they're made, so Back never loses any.

## 2026-12-22 — Filling in forms, after trying it on real taps

A review and a run on the emulator found 14 bugs in *Fill in form*, and checking the fixes found two more (a low field stayed behind the keyboard; Hindi in a field was saved but drawn blank). What was decided while fixing them:

- **The reader finds the tapped field itself** (`fieldAt` in `form_overlays.dart`), from its own page tap: the box under the finger, else the nearest within 44 dp. The boxes over the fields take no taps, because pdfrx's link area takes them first (docs/gotchas.md). Small boxes side by side no longer steal each other's taps.
- **Letters Helvetica doesn't have are saved as a picture** when typing on the page (Hindi, ₹, emoji; `PdfPictureStamp`), drawn as the phone shows them, at 300 dpi. Before, they were left out without a word. Everything else stays text. Fonts aren't embedded: that means shaping text for every script ourselves. Such text can't be searched or copied in the saved PDF.
- **A field's value in such letters is drawn by PageWick too** (`fieldLooks` in `field_looks.dart`, `PdfFieldLook`). PDFium saves the value but leaves out letters its fonts lack, so other apps showed an empty field. The box's appearance becomes the text drawn with the phone's fonts, as a one-bit inline image at 400 dpi, inside the frame PDFium drew; the value is still text and can be changed. Checked with PDFium and Windows' own PDF engine. Not done for a list that stays open, whose choices in other scripts PDFium still draws blank after a choice.
- **Tick boxes sharing a name are one answer**, as PDFium saves them: ticking *No* unticks *Yes*.
- **Typing stops at the field's own limit**, with a count under the box, instead of PDFium cutting the text off when it's saved.
- **Choosing in a list that takes several replaces the choice.** Choosing several at once isn't offered.
- **A certificate signature is warned about** before filling in or typing on the page too, as Sign does. A signature box that's signed already isn't offered to sign.
- Sample: `test_assets/tricky-form.pdf`.

## 2026-12-21 — Fill in a form

Not in PLAN.md; the user chose it after Sign and approved the drawn screens first.

- **The reader is split into part files first** (`reader_navigation.dart`, `reader_annotating.dart`, `reader_signing.dart`, `reader_file_commands.dart`, `reader_forms.dart`), each an extension on the reader's state, so `reader_screen.dart` keeps only its fields, start-up and `build`. No behaviour changed. A new reader feature goes into a part of its own.
- **PDFium fills the fields, on a fresh open of the file** (`lib/core/pdf/form_filler.dart`, on pdfrx's worker). pdfrx keeps its own form handle private and draws fields only as they are, so the reader reads the fields once (`readForm`, 20 pages at a time) and draws its own boxes over them while filling in; values live in memory (`formFillingProvider`) until the copy is saved. PDFium then types into each field and writes its appearance, so every viewer shows the values.
- **Always a copy, "Form (filled).pdf"**, like signed copies, through `DocumentSaver.saveCopy`. The values stay editable in other apps; nothing is flattened.
- **Signature fields take a drawn signature**, drawn into the page with Sign's stamps in the same save. A PDF that allows filling but not changes can be filled, but not signed that way.
- **XFA:** a PDF with XFA and ordinary fields is filled through the fields, as Chrome does. One with only XFA (no fields) can't be filled; PageWick says so and offers *Type on the page*.
- **Type on the page,** for a form with no fields (a scan or a printed form): text and ticks placed with a tap, built on Sign's stamps (`TextStamp`, `TickStamp`), saved as "(filled)" too.
- **PDFs that forbid filling in are refused** before any field is touched (`FillingNotAllowed`).
- Samples: `test_assets/fillable-form.pdf` (every kind of field), `xfa-form.pdf` and `form-no-filling.pdf`.

## 2026-12-20 — Opening a PDF always ends on that PDF, and what Android may back up

- **After a kill, the PDF just chosen wins.** When Android has closed PageWick and another app opens a PDF, Android starts PageWick again without a start-up file and sends the PDF afterwards, as if PageWick were running. `_reopenAfterKill` then opened the last PDF over it. It now leaves it alone once any file has arrived.
- **A screen replaces or closes itself, never whatever is on top** (`lib/app/own_screen.dart`). `pushReplacement` and `pop` act on the top screen, which after a wait may be another one: Back had closed this one (it's still `mounted` while it slides away), so the reader replaced Home; or a PDF from another app had opened over it. Opening, Combine, New PDF, Organise, Extract, Earlier versions, the reader's own reopening and the backup's "working" message all use it.
- **Android's own backup keeps the library, and nothing made from the PDFs.** It's on by default for every app, and would have sent imported copies, earlier versions, page pictures and logs to the user's Google account, though the first screen says "Your files stay on your phone". Those folders are now left out. The database and settings stay in, so a lost phone doesn't mean a lost library, and PRIVACY.md says so. Turning it off altogether was the other choice.
- **Moving straight to a new phone** still takes everything except signatures on Android 12 and later. Android 11 has one list for both, so it leaves the same folders out.

## 2026-12-20 — Sign a PDF

Not in PLAN.md; the user chose it after v1.6.1 and approved the drawn screens first.

- **A picture of handwriting, not a certificate.** It does what signing a printed form does. A certificate signature needs keys, trust lists and a signing library, and few forms people get on a phone ask for one. The README and the changelog say which kind it is.
- **Part of the page, not an annotation** (`writeStampedPdf` in `lib/core/pdf/stamp_writer.dart`: PDFium page objects, on pdfrx's worker). Every app and printer shows it, and none offers to drag it off. The strokes stay lines, so they're sharp at any size.
- **Always a copy:** "Form (signed).pdf" in Documents/PageWick, through `DocumentSaver.saveCopy`, with the bookmarks, annotations and recognised text. There's no *Save* over the original: an unsigned form is worth keeping, and a signature can't be taken off again.
- **Placed with a tap, then moved.** The tapped spot is the line, and the signature sits on it the way it sat on the pad's line. Placed stamps are painted with the page; only the selected one has a frame (`SigningLayer`), so scrolling and zooming stay the viewer's. With TalkBack the signature goes in the middle of the page and is moved with actions, since tapping an exact spot isn't possible.
- **Saved signatures are one file** in the app's own storage (`signatures/signatures.json`), not in the database, so library backups can't contain them. Android's own backup is on by default for every app and would have copied the file to the user's Google account, so `data_extraction_rules.xml` and `backup_rules.xml` leave that folder out. Moving to a new phone means drawing it again.
- **A PDF already signed with a certificate** gets a warning: the changed copy breaks that signature. An empty signature field doesn't count.
- **PDFs that forbid changes are refused,** as for searchable copies. A PDF that allows filling forms but not changes is refused too, since this writes on the page.
- **The date** is text in Helvetica with the month in words ("20 December 2026"), so day and month can't be mixed up.
- Samples: `test_assets/form.pdf` and `test_assets/signed-digitally.pdf`. Copies signed on the emulator were drawn with pdf.js too: everything is in the same place on the upright, sideways and cropped pages.

## 2026-12-20 — Recognise text in PDFs that are part typed, part scanned

- **Offered on a page that has no text** (`pageNeedsReadingProvider` in `ocr_job.dart`). Opening a PDF only checks a few of its pages for text, and checking all of them would slow down every long book, so the ⋮ menu looks at the page in view. The job itself already skipped typed pages.
- **The job remembers how many pages are left** (`OcrIdle.left`), so after Cancel it's offered on every page until the rest are read, and goes away when there are none. Once the reader is closed, it's the page in view again.
- **Recognised text now loads for every PDF,** not only those with no text at all, so search, selection and marks work on the scanned pages of a typed document.
- ***Save a searchable copy* follows the pages where text was found,** not the pages read: a typed book with blank pages would otherwise have been offered a copy with nothing added.
- **Known limits:** a scanned page with a little text of its own (a stamp or page number added by software) counts as typed, and *Recognise text* on Home still lists only PDFs with no text at all.
- **No *Recognise again* with a finer scan.** Measured on the emulator with the real recogniser: 20 scans, Times and Arial from 5 to 10 pt, scanned at 200 and 300 dpi. Drawing the page at 200, 300 or 400 dpi read between 95% and 100% of the words, with no size better. 200 dpi stays. What small print loses, it has lost in the scan.
- Sample: `test_assets/part-scanned.pdf`.

## 2026-12-20 — Extra frames when the screen settles

- **The problem, on the user's phone only** (Redmi K20 Pro, a custom Android 17 build that draws with Mesa): PageWick was black after leaving the scanner and reopening it, and after unlocking, and *Scan with camera* was missing from Home. Nothing had crashed, and Home was complete underneath: the screen measured 100% black until something made PageWick draw again, then it was right. The phone holds back the last frames until others are drawn, and Flutter draws only when something changes.
- **The fix:** `SettledFrame` (`lib/app/settled_frame.dart`, started in `main.dart` on Android) draws the same frame three more times, 50 ms apart, once the screen comes to rest. Scrolling and animations get none.
- **Why three:** measured on that phone. One extra frame cured the black screen, but after a fresh start *Scan with camera* stayed hidden with none or one, and showed with two or three. Three leaves one to spare.
- **None in the background,** where no frame would come; the first frame after coming back gets all three.
- **On every Android phone, not only with Mesa:** the cost is tiny, and finding out the driver would be more code than the fix.
- **Not reproduced on the emulator,** so only that phone can show whether it works.

## 2026-12-20 — The text selection menu keeps clear of the reader's bars

- **PageWick builds the menu itself** (`buildContextMenu`, `lib/features/reader/selection_menu.dart`) instead of adding to pdfrx's. pdfrx only knows about the status bar, so for text near the top the menu was half under the reader's top bar, and after *Select all* further into a PDF it was off the screen.
- **Where it goes:** above the selection, or below it, or just under the top bar when neither has room. It follows the bars when they hide. With the selection scrolled out of sight there's no menu.
- **What it offers is unchanged** (`selectionMenuItems`), and Copy still follows the PDF's real permission; `fixCopyItem`, which swapped pdfrx's Copy, is gone.

## 2026-12-20 — Lines follow text that's stored turned, and four small fixes

- **A marked line knows which way its text reads** (`TextLine` in `annotation_geometry.dart`). A PDF can store a page's text sideways or upside down and add a `/Rotate` that shows it upright. Positions are kept on the unturned page, so an underline at the bottom of the box came out as a short stroke at the start of the words, or above them. The direction is worked out when text is marked, from its first letter to its last (`textLinesOf`), not from the page's rotation: a page turned in Organise has ordinary text and a rotation too. Words are also joined into lines in that direction. Recognised text goes the same way.
- **Saved as a fifth number** in each box of `geometry`, only for turned text, so there's no migration and ordinary marks are stored as before. An older PageWick restoring a newer backup doesn't show the turned ones.
- **Marks made before this stay as they were drawn.** Nothing saved says which way their text read. Hebrew and Arabic across the page are always taken as upright, because some PDFs keep their letters backwards.
- **In an annotated copy** the drawn line is right; the box an app would redraw it from (QuadPoints) still lists its corners as the page is stored, so an app that redraws the annotation may move the line.
- **Restoring an earlier version makes its folder again** if it was deleted. When that's refused (an SD card that was taken out), the message suggests *Save as copy*.
- **`DocumentSaver.deleteBackup` throws** when the version can't be deleted. It used to fail silently, and the screen said "Version deleted".
- **The letter rail counts whole letters that fit** before choosing how many to skip; rounding the two separately could make it a few pixels too tall.
- **The first screen and About** no longer claim there's no internet access (the update check, if it's turned on).
- Sample: `test_assets/turned-text.pdf`.

## 2026-12-19 — Notes have no colour chip

- **The colour filter in the Annotations list leaves notes out.** Every note has the same yellow (`defaultNoteColor`), which isn't one of the named colours, so any PDF with a note had an "Other colour" chip that only repeated *Notes*. Choosing a colour now shows marks and drawings only.

## 2026-12-17 — Messages with a button close by themselves

"Underline deleted / Undo" used to stay until swiped away (Flutter's new default) and covered the reader's whole bottom bar. `showActionMessage` (`lib/app/action_message.dart`) now shows every message with a button for 6 seconds: longer than a plain message's 4, so there's time to reach Undo. With TalkBack on it stays, as Android's guidelines ask. After it closes, the reader's ⋮ menu still has Undo; a move, a removal from Recent and photos removed from a new PDF don't, which matches other apps.

## 2026-12-17 — Fixes from a second outside audit

The audit listed about 40 items; each was checked against the code first. Eleven were worth fixing before the next release, and are. Some didn't hold up: the Add photos tile doesn't overflow with the app's real fonts, and Android shortens a file name that's too long by itself.

- **A copy of a PDF takes over its library entry when it's starred** (`addFavourite`), as it already did when opened. Identical files are one document (the key is the file's fingerprint), so two copies can't each have a star. Giving them one each would need a table of paths; not worth it now.
- **Recent's limit of 50 doesn't count favourites** (`watchRecent`), which used to take the places first.
- **Lines drawn on text go through the page colour** (`paintTextMarks`), as pen strokes do. Highlights still don't.
- **The selection outline's second line is black when the outline is light** (`outlineHalo`), so it shows on every page colour in every theme; the theme test checks them all.
- **Leftover working files** (`leftovers.dart`) are deleted at start-up only when a day old, because "Open with" can start a second PageWick beside one that's still saving. A folder in `backups/` goes only if it has no `backup.json`: that's written before the PDF is replaced, so without it the PDF was never changed. Not covered: a `.pagewick-tmp` or `.pagewick-move` file beside the user's own PDF, which the next save or move there overwrites.

## 2026-12-16 — New screens for Organise, Extract or split, Combine and New PDF

Drawn first as interactive phones; the user approved all four as drawn.

- **Shared parts** (`lib/features/tools/`): `ToolTitle` (the tool, and what it works on), `ToolBar` (what you'll get beside the button that makes it, in the style's bar colours), `ToolBarProgress`, `SelectionActionsBar` (All PDFs' selection bar uses it too), `PageTile`, `PageSheet` and `PageGridDelegate`, `DashedPage`, the Move and Name sheets (`tool_sheets.dart`), and moving several pages at once (`page_order.dart`). A new page tool should start from these.
- **Organise pages** selects several pages; a drag takes the selected ones along. Undo and Redo keep whole page lists, and one drag is one step.
- **Extract** has the typed pages and a grid that follow each other. A tapped page goes in page order, unless what's typed is in another order, then it goes last. A half-typed entry doesn't lose the pages chosen so far.
- **Split** lists the PDFs it will make, and ticks each one once it's saved.
- **Combine** adds PDFs from a sheet of every PDF on the phone, read where they are. *Browse folders* there is the Android file picker it used before, kept because cloud drives are only in that one.
- **New PDF** shows page size and quality as one row that opens a sheet. *Add photos* and *Scan more* are a dashed page after the last one, or under the pages with large text. The progress is in the bar, not a dialog.
- **Names**: Combine and New PDF suggest one, and tapping it changes it. `pdfFileName` takes out what Android or Windows refuse in a file name.
- **Large text**: the bars put their buttons on a line of their own when the words wouldn't have room beside them.
- Checked on the emulator: Organise, Extract, Split, Combine (with a locked PDF) and photos to PDF; each saved a real file. Both styles in light, the blotter in dark, and 200% text and sideways in dark. Scan more wasn't opened.

## 2026-12-16 — Five leathers, black backgrounds, three more page colours, and tools as rounded squares

Drawn first and approved by the user, who also asked for the tools as rounded squares, from their design system's Material style page.

- **Leathers** (`Leather` in `tokens.dart`; green, oxblood, navy, walnut, black): Desk blotter's counterpart to the Material style's colours, shown in the Style sheet once Desk blotter is chosen and saved as `leather`. Each has a metal (brass for green and oxblood, then silver, copper, pewter) and its own light and dark `BlotterPalette`. Green and brass stays the default and looks as it did.
- **Black backgrounds** (`blackBackgrounds`, a switch in the Theme sheet, off by default): dark mode in either style gets black screens, bars and reader backdrop (`Blacks` in `tokens.dart`); cards and sheets stay a little lighter. Light mode ignores it, so Settings says "Dark, black" or "System, black", and plain "Light". With nothing but black on both sides, edges need a line: `PageWickDecor.barLine` draws one along the tab bar, the selection bar and the reader's bars, and round dark pages in the reader; dialogs and menus get an outline. Material's accent tint is off there: with a vivid scheme it turned a scrolled top bar green, and now it's dark grey.
- **Page colours** Grey, Green and Black join Normal, Sepia and Night (`page_colour.dart`), in two rows of three. `PageColour.isDark` (Night, Black) replaces the checks for Night.
- **Tools on Home** are 56 dp rounded squares with the name underneath, without the panel around them, in both styles; the design system shows them only for Material.
- The theme test checks contrast in every leather and every Material mix in light, dark and black, and the accessibility test opens every screen on black too.
- **Not built:** a page colour that follows dark mode, and colours from the wallpaper (suggested, not asked for).

## 2026-12-16 — The Material style in six colours and six schemes

The user asked for more Material themes, from the mixer in their design system's Material style page.

- **Colour** (`MaterialColour`, its seed) and **Scheme** (`MaterialScheme`, Flutter's `DynamicSchemeVariant`) in `tokens.dart`, passed to `buildTheme` and saved as `materialColour` and `materialScheme`. Brown and Tonal spot stay the defaults, so nobody's app changes by itself.
- They're in the Style sheet, shown once Material is chosen. Any colour goes with any scheme except Monochrome, which is greys only, so its colours are greyed out and the choice is kept for later.
- The theme test checks contrast in all 36 combinations, light and dark. It found one problem: Monochrome's dark primary container is nearly white, so the page rail's tab uses the secondary container there.
- **Corners**, the mixer's third row (standard, rounder, sharper), isn't built: it changes shapes, not colours, and needs every component's theme.

## 2026-12-16 — Settings is a short list, with each choice in a sheet

Two layouts were drawn: everything on the page under headings, or a short list whose rows show the current value and open a sheet. The user chose the second.

- **Groups** (`settings_group.dart`: `SettingsGroup`, `SettingsRow`): Appearance, Reading, Library, Backup, Updates and about, each on a bordered panel like Home's Tools. A row's value is at its end, or under its name with large text.
- **Sheets** (`settings_sheets.dart`): Style, Theme and *PDFs open with*; Page colour reuses the reader's sheet. They don't dim the screen, so the change shows behind them, and they stay open to compare. The Desk blotter style's sheets now have an outline, since an undimmed one disappeared into a panel of the same colour.
- ***PDFs open with*, not "New PDFs open with"** as drawn: each PDF remembers Scroll or One page, but the fit isn't saved per PDF, so this setting applies every time any PDF opens. The sheet's note says which part a PDF keeps. The fit can't be chosen with One page, as in the reader.
- **Imported copies and Earlier versions show their total size**, or *None*.
- *Check for updates* says when it last checked, plus anything there is to report; the installed version is beside *What's new*. Builds without the updater show only What's new and About there.
- Checked on the emulator: every sheet, both styles in light and dark, sideways, 200% text, and a failed update check.

## 2026-12-16 — The reader's ⋮ menu is a sheet

The menu had grown to about 20 rows and ran off the bottom of a phone. Three layouts were drawn (a grouped list, view controls over lists, view controls over tiles); the user chose the second.

- **`reader_menu.dart`**: `showReaderMenu` opens `ReaderMenuSheet`. The header has the PDF's name, the page, Undo and Redo (once something has changed, as before) and Document info. **View** has two toggles (Scroll / One page, Fit width / Fit page) and Rotate view, plus Two pages side by side while the screen is sideways. **Pages** and **Share and save** are rows with the names they had, under the same conditions as before. On a phone even every row at once fits without scrolling (there's a test for it).
- **View choices leave the sheet open**, so several can be tried with the page showing above it; the old menu closed after each. Every other command closes the sheet first and then runs, so dialogs, messages and other screens never open over it.
- **Undo and Redo close it too**: what they change is on the page behind.
- The fit can't be changed in One page, which always shows the whole page; the choice comes back with Scroll.
- The reader's commands are passed as one `ReaderMenuActions` instead of a dozen callbacks through the top bar.
- Checked on the emulator: every command, the toggles, sideways, a scanned PDF, dark, and the Material style.

## 2026-12-15 — Fixes from an outside code audit (v1.5.1)

The user had another AI tool (Antigravity) audit the code at v1.5.0. Its claims were checked against the code and pdfrx's source before any fix; most held, some were overstated, and these were decided:

- **Fixed for v1.5.1** (each with a test that fails without the fix): printing with the view turned rewrote the reader's open document (pdfrx's `saveTo` assembles first; the print copy now opens the file on its own); Copy and Share text read pdfrx's swapped permission bit (now bit 5, sample `no-copying.pdf`); search said *No matches* after the view changed (the new searcher was handed over during a build, a debug error, and pdfrx dropped the search until the viewer was ready; now swapped after the frame and run once it's ready, showing a new *N found* state with previous and next starting from the current page), and jumped to the first match when recognised text arrived; the search starts at once since the bar already waits for typing; Home kept a reopened favourite out of Recent; a missing favourite on Home couldn't be removed; logs leaked folder names with spaces and `file://` paths; a 20-digit page range threw; the pen's tap area counted the stroke's width twice; Share logged through a disposed `ref`; the OCR job stalled at "0 of 0" if PDFium failed while checking a page for text; a comment on a selection with nothing to mark was lost.
- **Can't be fixed in PageWick:** on a PDF that forbids printing, pdfrx shows no selection menu at all (its copy check reads the print bit and hides the whole menu), so there is no Highlight either. Same in 1.5.0; worth reporting to pdfrx.
- **Not a problem:** "more than 999 recognised pages break the SQLite query". The bundled SQLite allows 32,766 values per statement. Hidden and `Android/data` folders in Folders: Android 11+ doesn't put them in MediaStore, which Folders is built from.
- **Left for later, to check with real samples first:** underline and strikethrough on pages the PDF itself turns 90° or 180° (needs a sample with `/Rotate`); *Recognise text* staying in the menu for PDFs that mix text and scanned pages (pages with their own text aren't recorded in `ocr_pages`).
- **Kept for Phase 13 (Windows):** Win32 error codes in `_failureOf`/`_failureFor`, files Windows locks while the reader holds them, non-ASCII paths in `FPDF_LoadDocument`, and redacting `C:\Users\…` in logs.
- The audit's feature ideas (Undo for Delete, New folder in Move to, Rename, Select all and others) are a backlog for the user to choose from, not planned.

## 2026-12-12 — Folders redesigned, built in steps

The design system's Home page describes Folders too: the folders that hold PDFs with their first pages, pinned folders, a path row inside a folder with All PDFs' rows and grid, selecting there, and a Move action. Built in steps like All PDFs: (1) the list of folders, (2) pinned folders, (3) inside a folder, (4) selecting inside a folder, (5) Move, for Folders and All PDFs, with Undo, (6) accessibility, tests and docs.

- **Step 1, the list of folders** (`folders_tab.dart`): each folder just under the phone's storage that holds PDFs at any depth, with its three newest first pages fanned (34 × 48, each older one 6 dp further along, higher and turned 3° more), its name, and "8 PDFs, newest Dec 5" (the year added when it isn't this one). The folders are worked out from the PDFs All PDFs already has (Android's media index; `FolderOverview` in `folder_overview.dart`), so opening the tab never walks the phone's folders, and the counts always match All PDFs. A PDF Android hasn't indexed yet counts once it has, as in All PDFs. Hidden folders (".name") are left out.
- **Sort** (Name, or Date modified: the folder with the newest PDF first) is remembered (`folderSort`), and the same choice still sorts the screen inside a folder until step 3 replaces it.
- **No Show all folders** (the design's link at the foot, dropped at the user's request, 2026-12-12). In its place the last folder row is **Storage**: the phone's own storage, with its newest first pages and its count, which opens the folder browser on every folder, with or without PDFs. It has no pin.
- **Not in the design, decided here:** an SD card gets its own row after Storage, labelled "SD card", with its PDFs fanned like a folder's or the SD card icon; it opens even without PDFs. PDFs kept in the storage's top folder itself, outside any folder, come last under a **PDFs** heading, in All PDFs' rows without the folder name, so they aren't lost; holding one selects it with the same selection bar as All PDFs (the bar now shows on the Folders tab as well). All PDFs' row, its measurements and headings moved to `pdf_row.dart` (`PdfRow`, `PdfListMetrics`, `PdfGroupHeading`) for this and for step 3.
- **Step 2, pinned folders:** a pin at the end of every folder row that holds PDFs (`push_pin`, outlined in `ink-soft`, filled in `primary`; "Pin Download" / "Unpin Download"), remembered by path (`pinnedFolders`, `pinnedFoldersProvider`). Once one is pinned, the list has two headings: **Pinned**, sorted like the rest, and **All folders** without them. A pinned folder lists every PDF under it (`PdfFolder.within`), so a pinned subfolder works too, saying where it is ("2 PDFs, newest Dec 4, in Download"; "in SD card" just under a card). Its top folder is still listed under All folders with all its PDFs. A pinned folder with no PDFs (emptied, or gone) isn't listed but stays pinned, so it comes back with its next PDF. Storage and SD cards have no pin, and stay at the end of All folders. Subfolders can only be pinned from inside a folder, which comes with step 3.
- **Step 3, inside a folder** (`folder_browser.dart`, `FolderBrowserScreen`): a path row under the top bar ("Storage › Download › Bills"; each earlier part a button that goes back there, the row scrolled to its end) with Show as grid / Show as list at its end, shared with All PDFs (`allPdfsGrid`, `PdfViewSwitch`). Under it, a **Folders** heading with the subfolders as Folders' own rows (fanned first pages, count, newest, and a pin for those holding PDFs, so subfolders are pinned here), then a **PDFs** heading with All PDFs' rows (without the folder name) or its grid. Subfolders are always rows; only PDFs become a grid. The top bar's Sort (Name, Date modified, `folderSort`) sorts both. Going into a folder and back slides sideways and stays on one screen, so **Back goes up a folder until it reaches the one that was opened, then leaves**; the path row still reaches every folder above it. With an SD card, the path's first part is a menu to switch between Storage and the card. The folder's own entries are listed as before (`folderContentsProvider`: hidden folders and `Android/data`/`obb` left out, so empty subfolders still show and open), with the counts and fans from All PDFs' list. A folder with nothing says so. Pull to refresh reads it again.
- **Selecting inside a folder came with step 3**, not step 4: it's All PDFs' selection (hold, tap, the same bar with Combine, Share, Delete in the bottom bar's place, Back clears it first), so there was nothing to build separately. Still to do from step 4: a folder emptied by Delete going back to its parent.
- **Step 4's rest:** after a Move or Delete, a folder with nothing left in it (no PDFs, no folders) closes back to its parent; if it's the folder the screen was opened on, back to Folders, where it's no longer listed. A storage's top folder never closes, and a folder that was empty when opened still says so.
- **Step 5, Move** (All PDFs, Folders and inside a folder; the selection bar now has Combine, Share, **Move**, Delete, each 56 dp at least): **Move to** (`move_to_screen.dart`) shows every folder as a tree, Storage and any SD card open, the others opened with an arrow before each (so the whole phone is never walked at once), and the way down to the PDFs' folder opened, that folder greyed "Already here". A tap moves them at once and says "Moved 2 PDFs to Documents" with **Undo**. `PdfMover` (`pdf_mover.dart`) renames each file, or to or from an SD card copies it under a temporary name, keeps its date and deletes the original; a name already taken gets " (1)" as Android does. Each PDF's library row follows it (`LibraryRepository.movePath`), so it keeps its place in Recent, its star, bookmarks and marks without being hashed again, and so do its earlier versions (`DocumentSaver.followMove`). Android's index is told about both ends and waited for (`scanFiles`), so the lists read next show the new place. Back from Move to keeps the selection. **No New folder** in Move to: the design doesn't have one; it can come later.
- **Step 6, with All PDFs' step 7, the accessibility, tests and docs pass:** the accessibility test now has a folder tree like a phone's (a subfolder holding a PDF, an empty folder with a long name, an SD card) and checks inside a folder as a grid, selecting there, a subfolder's path, an empty folder, the storage menu, Move to with a folder opened, and All PDFs with no favourites, each in both styles, light and dark, and at 200% text on phone and tablet, upright and sideways. The emulator's accessibility tree (what TalkBack reads) was read for the folder screen, selecting and Move to: the path is one group, "Where you are"; a folder row says its name and count, with its pin separate; "Already here" is read as disabled. It showed one fault, now fixed: **each reading-progress bar was a TalkBack stop of its own reading a bare number** ("45") in All PDFs' rows, folders and the full Recent list, after the row had said "Page 446 of 1000"; the bars are left out now, as Home's cards already did (a test guards it). CHANGELOG has a "Not released yet" section for all of this; the README waits for the release, as `docs/releasing.md` says.
- **The Undo message stays until it's swiped away or another replaces it**, as with every message that has an action since material_ui's `persist` (docs/gotchas.md).
- **Locate and Browse folders** (the missing-file picker and Tools' PDF picker) keep the old plain folder screen (`folder_view.dart`), since they pick one file and need neither selecting nor pins.

## 2026-12-11 — All PDFs redesigned, built in steps

The design system's Home page now describes All PDFs too: first pages, filter chips, groups with a letter rail, progress, a grid view and selecting several. It's built in steps, each checked on the emulator.

- **Done first (steps 1 and 2):** each PDF on the phone is matched with its library row by path and size (`libraryRowFor` in `all_pdfs.dart`; a file changed since it was opened is shown as new), which gives opened PDFs a progress line ("Page 48 of 212") and a working star. Starring a PDF that was never opened hashes it and adds a row with no reading state (`LibraryRepository.addFavourite`), so it shows in Favourites but not in Recent until it's opened. Sort and search are remembered (`allPdfsSort`, `allPdfsSearch`).
- **First pages of PDFs never opened** come from a new store, `PdfThumbnails` (`pdf_thumbnails.dart`), separate from the reader's thumbnails, which are kept by hash and only exist for opened PDFs. Its pictures are kept by path, size and modified time in `pdf-thumbs/` in the app's storage, drawn one file at a time at low priority, the rows asked for last first, and only while the list is on screen (rows check Flutter's `TickerMode`, which is off for a hidden tab or a covered screen). Locked and damaged PDFs keep the icon and aren't tried again until they change. Pictures of PDFs that are gone are deleted whenever the list is read.
- **Step 3, filter chips:** All, Favourites, Not opened yet, then a chip for each folder that holds PDFs, the fullest first. The chosen chip is remembered (`allPdfsShow`; a folder that no longer holds PDFs falls back to All), and search works within it. The design's list/grid switch beside the search field waits for the grid view (step 5), so the field has only Sort beside it for now.
- **Step 4, headings and the letter rail:** the list is split under headings that follow the sort (`groupPdfs` in `pdf_groups.dart`): Today, This week (from the language's first day of the week), This month, Earlier this year, then years; a letter per name, `#` first for names starting with a digit or sign (the name sort now keeps each letter together); Over 10 MB, 1 to 10 MB, Under 1 MB. Sorted by name, the letter rail (`letter_rail.dart`) jumps on a touch and follows a sliding finger. To jump exactly without building every row, each row and heading has a height worked out in advance from the text styles and text size (`_ListMetrics`; every line has a forced strut, so a name in another alphabet can't change it), given to the list through `itemExtentBuilder`. So the rows are no longer `ListTile`s but laid out the same way. The rail's letters stay 11 px at any text size and are left out of TalkBack (each is far below 48 dp); the headings are marked as headings, which TalkBack can jump between. When the letters don't fit (landscape), every second or third is shown, but sliding still reaches each. The sort menu's Date is now **Date modified**, as in the design.
- **Step 5, grid view:** **Show as grid** / **Show as list** beside Sort, remembered (`allPdfsGrid`). Cards (`PdfGridCard` in `pdf_grid.dart`) reuse Home's page, name shortening and progress line, with the size under the name and a star badge for favourites. Three across on a phone; on wider screens (tablets, landscape, within the readable width) more, so no card is wider than 160 dp. Every card is as tall as the tallest can be (progress line and two lines of name), unlike Home's rows, which shrink to their names: a grid with one height lets the letter rail jump to a card's row by arithmetic, without building the rows above it. Headings stay for date and size; by name there are none, as the design says. The first pages are still drawn 160 px wide, a little soft on a 120 dp card; drawing them larger can come later if it shows on the phone.
- **Step 6, selecting several:** hold a row or card to start; then a tap adds or removes, and the last one removed (or the bar's ×, or Back) ends it. While selecting, the tab bar's place is taken by a selection bar of the same height and colour ("2 selected", **Combine**, **Share**, **Delete**; `pdf_selection.dart`), rows show a check over the first page and hide their star, and TalkBack says each row is selected or not and offers "Select" / "Unselect". Selecting works on All PDFs only (Home and Folders don't take a hold). **Combine** needs two (it says so if tapped with one) and opens Combine PDFs with them in the order picked (`CombineScreen(paths:)`); **Share** sends the files to Android's share sheet.
- **Delete moves files to Android's trash, not away for good** as the design says: a mistaken tap in a selection bar is easy, these are the user's own files, and PageWick had never deleted one. The plan was `MediaStore.createTrashRequest`, which has Android ask, but it refuses PDFs ("All requested items must be Media items": it takes only pictures, video and sound; docs/gotchas.md). So PageWick asks itself ("Delete 2 PDFs?", saying they go to the trash for 30 days) and then marks each file trashed in MediaStore (`IS_TRASHED`, which All files access allows; `trashFiles` in `FileBridge.kt`). Android renames the file to `.trashed-<expiry>-name` and deletes it after 30 days; Files by Google can restore it. Trashed PDFs leave Recent and Favourites (`LibraryRepository.putAway`) but keep their reading place, bookmarks and annotations, so a restored file comes back with them. The design's wording still says "can't be undone" and should be changed to match.
- **Scrolling measured on the phone** (profile build, its 10 PDFs; `integration_test/all_pdfs_perf_test.dart`, numbers only): drags and flings had no slow frames (build 1.4 ms, raster 5.4 ms on average), whether first pages were being drawn or already kept; the lag felt in the debug build was the debug build. The only slow frames (two of 20 to 37 ms, once 161 ms) come with pull to refresh at the top, which reads the phone's PDFs again and rebuilds all three tabs. The line under the top bar no longer rebuilds the tabs when a list reaches or leaves its top (a `ValueNotifier` per tab in `home_screen.dart`).

## 2026-12-11 — A new Home, and the library's tabs at the bottom

- **The library's first tab is now Home, not Recent** (PLAN.md, Phase 5, had Recent | All PDFs | Folders). Home has three blocks, one under another: **Recent** as first pages side by side, **Favourites** (left out until a PDF is starred) and **Tools**. It follows the design system's Home page (claude.ai artifact, revised the same day), which took its idea from Acrobat Reader's home: get back to what you were reading, and start something new. The full Recent list (with its star and swipe to remove) is still there behind **See all**, for Recent and for Favourites (`RecentListScreen`).
- **Continue reading:** the first Recent card, for the newest PDF whose file is still there, starts 224 dp wide with "Page 48 of 212" beside the page, and narrows to an ordinary 88 dp card as the row slides (a horizontal `SliverPersistentHeader`, `_ContinueHeader` in `home_tab.dart`), tied to the finger, with no animation of its own. Rows settle on a card when let go (`_SnapPhysics`). From 150% text it's an ordinary card that says which page, and cards grow with the text up to 1.5 times.
- **Tools** puts the tools that were spread over the New PDF menu and the reader's ⋮ menu in one panel: Scan with camera (only with Play services), Photos to PDF, Combine PDFs, Extract or split, Organise pages, Recognise text, Print, Share PDF. The last five ask for a PDF first (recent PDFs, then Browse folders); Recognise text lists only PDFs with pages that have no text. Opening a PDF straight into a tool is `ReaderStart`, passed through `OpenDocumentScreen` to `ReaderScreen`, which opens the tool after its first frame; Share needs no reader.
- **The tabs moved to a bar at the bottom, and it is the frame now** (`LibraryTabBar`): 52 dp, each tab an icon over its name, the selected one with a filled icon and a flat `on-frame` pill (16%) behind it that glides between tabs. The brass underline in the green top bar is gone; brass marks positions only (progress, the star, the rail). Top bars everywhere except the reader are paper now, like the screens under them (`appBarTheme`), with a line along the bottom once a list has scrolled under it on the library's tabs. The reasons: the thumb reaches the bottom, the green frame still holds the paper (bottom here, both bars in the reader), and the green top bar on every settings screen was heavy.
- **Home's top bar** says how many PDFs All PDFs finds ("8 PDFs on this phone"), or "Welcome to your PDF library" before the first PDF, and has Search (to All PDFs, search box focused) and Settings. New PDF is on All PDFs and Folders only, since Tools has the same choices. Each tab keeps its place (`IndexedStack`).
- **Favourites can be folded to its heading** with an arrow beside See all (Hide favourites / Show favourites), remembered in the settings (`homeFavouritesFolded`). Recent and Tools can't be folded: Recent is what Home is for, and Tools is the only place on Home with Scan, Photos to PDF and Combine.
- **Not on Home:** bookmarks (they're per document, in the reader's Contents) and the tools that need an open document to decide whether they apply (Draw, notes, Search, Page colour, the two copies, Earlier versions).

## 2026-12-09 — Android's scrolling in the reader

- **Scroll continuously now uses Android's own list physics** (`scrollPhysics: ClampingScrollPhysics()`, `readerScrollPhysics` in `reader_viewer.dart`), reversing the 2026-12-06 choice of a low friction (0.1). pdfrx's glide without scroll physics travels in step with the release speed, so the friction that made long flicks go far also made small moves drift: zoomed in, a 60×80 px nudge moved the page about 207 px and glided for about a second, which felt bouncy. Android's flings grow much faster than the speed (a slow release barely glides, a hard flick goes far) and stop at the ends without bouncing.
- **A touch stops a glide.** pdfrx stops its animation at a touch only when scroll physics are set, and even then a still tap doesn't count until it moves past the drag slop; so a tap 0.07 s into a fling left it running over a second, and toggled the bars. The reader now stops the animation itself on the first finger down if the view moved in the last 50 ms (`_onPointerDown`), and that tap neither toggles the bars nor follows a link.
- **One page at a time keeps pdfrx's own glide** with its default friction (0.0000135): its page turns were fine and it's not what felt wrong, so it's left as it was; a touch stops its glide too.
- Checked on the phone (profile build), field guide: zoomed in, the same nudge moved about 52×75 px and stopped within 0.2 s; a fling then a tap stopped at once without toggling the bars; at normal zoom a medium flick goes about 1,100 px and the hardest about 10 pages; page 1 and page 120 rest clear of the bars with no bounce. One page at a time: each sideways fling turns exactly one page, a small nudge snaps back, zoomed in a tap cuts a fling's glide from about 1,080 px to about 270 px (adb's tap lands about 0.3 s late), and double-tap zooms in and back out. The perf test before the change: first page 701–767 ms, 3.0–3.6 % of frames over the build budget, memory flat.

## 2026-12-08 — Phase 12, stage 2: a searchable copy

- **The recognised text is written into a copy, never into the scan itself.** *Save a searchable copy* (reader ⋮ menu, for a scanned PDF once a page is recognised and while nothing is being recognised) saves "Book (searchable).pdf" in Documents/PageWick through `DocumentSaver.saveCopy`, like the annotated copy. The original stays as it was, so nothing is risked on a file the user may not want changed, and Earlier versions aren't needed.
- **PDFium writes it, as invisible text** (`writeTextLayerPdf` in `lib/core/pdf/text_layer_writer.dart`, on pdfrx's worker like `arrangePdfPages`): each recognised word becomes a text object in Helvetica (one of the 14 fonts every reader has, so nothing is embedded) with render mode 3 (invisible), stretched to fill its box and running the way its line reads on screen, also on pages stored sideways. This is how scanners make "searchable PDFs". The pages look exactly the same (checked pixel for pixel in the test).
- **A space is written after every word.** PDFium and pdf.js work out spaces from the gaps between words, but pypdf (and some copy-and-paste) don't, and read "Thislineispartof…" without them.
- **Latin text only, as PLAN.md says:** Helvetica writes Windows-1252, so other characters are left out of the words. Embedding a font for other scripts is not worth it until the recogniser reads them (it's the bundled Latin model).
- **The copy takes the bookmarks, annotations and reading position along, but not the recognised text** (`saveCopy(withRecognisedText: false)`, `carryOver`): the copy has text of its own, so the reader treats it as an ordinary PDF (no Recognise text, search through its own text).
- **A PDF whose author forbids changes is refused** (permission bit 4, "modify"), with its own message; a locked PDF keeps its password. Sample: `test_assets/no-changes.pdf`.
- **Checked on the emulator** with `scanned-2.pdf`: the copy was saved and offered to open; pypdf reads its text with spaces and line breaks; opened in PageWick it has no Recognise or searchable-copy items, and search found "not text (1.12" once, highlighted exactly over those words.

## 2026-12-08 — Phase 12, step 4: select and copy on recognised pages

- **Recognised pages become proxy pages with their own text.** pdfrx reads a page's text through `loadText()` for selection, copying, search and its accessibility text alike, and lets a page be swapped for a `PdfPageProxy` of it (the reader's view rotation already does). `RecognisedTextPage` (`lib/features/ocr/recognised_text_page.dart`) is the page, drawn and sized by the original, whose `loadText()` gives the recognised words (`ocrRawText`: a box per letter, as in step 3). The reader puts one in for each recognised page of a scanned PDF when it opens and as the job reads each page (`recognisedPageCountProvider`, `OcrRepository.pagesExcept`), and only the pages that changed are swapped, so the others aren't redrawn. Nothing is written to the file.
- **So everything pdfrx does with text now works on scanned pages,** not only select and copy: long-press a word, drag the handles, Copy, Share, Select all, and the marks in the same menu (Highlight was checked; Underline, Strikethrough and Comment use the same selection). The viewer's accessibility text now holds the recognised words too (seen in the accessibility tree; not yet tried with TalkBack itself).
- **This replaces step 3's `OcrTextSearcher`:** the ordinary `PdfTextSearcher` finds recognised text through the proxies, so there's one way in for every feature. When a page is recognised while a search is open, pdfrx itself searches again (the page changed), which can move back to the first match; the reader no longer reruns the search when the job finishes.
- **`pdfrx_engine` is now a direct dependency, pinned to 0.10.0** (MIT, already used by pdfrx): `PdfPageProxy` isn't exported, but the `pages` setter refuses pages that don't unwrap through it, so `recognised_text_page.dart` imports it from pdfrx_engine's `src` folder. Any pdfrx upgrade has to check that file.
- **Blocks are separated by one line break, not a blank line,** in the text pdfrx gets: its formatter mishandles blank lines (docs/gotchas.md). Copied text from two blocks therefore has no empty line between them; `ocr_pages.content` keeps the blank lines for later use.
- **Checked on the emulator** with `scanned-text.pdf` and `scanned-2.pdf`: a long-press selects just the word, the handles extend across lines letter by letter, Share showed exactly the selected text ("river survey began at the old stone bridge." and the next line), a highlight was drawn exactly over it, the sideways-stored page selects its words too (its handles are drawn turned, as pdfrx does for any vertical text), a PDF recognised while open could be searched straight away, and search still matched with the view turned a quarter.
- **Checked on the phone too** (debug build beside the release app, removed afterwards): *Recognise text* from the search bar read the sample on the phone's own ML Kit, "1,234" was found on both pages with only those characters highlighted, and a long-press selected a word on the sideways page. Dragging a handle there was imprecise, and a real text page stored the same way does the same, so that's pdfrx (docs/gotchas.md).

## 2026-12-08 — Phase 12, step 3: searching recognised text

- **pdfrx's own searcher, fed the recognised text.** `PdfTextSearcher.loadText` can be overridden, so `OcrTextSearcher` (`lib/features/ocr/ocr_searcher.dart`) returns, for a page that has been read, a page text built from its `ocr_pages` row (`ocrPageText` in `ocr_text.dart`), and the PDF's own text for any other page. Matching, the yellow and orange highlights, previous and next, the counter, the result cap and starting from the current page all stay pdfrx's, so a scanned PDF searches exactly like any other. The reader uses it only for documents opened without a text layer (`hasTextLayer` false), so ordinary PDFs don't look up the database for every page.
- **Letters share their word's box evenly.** ML Kit gives a box per word, not per letter, so a match inside a word ("1,234" in "1,234.50") is highlighted over its share of the word, measured along the line as it reads on screen (on a page stored sideways that runs up or down the stored page). Spaces cover the gap between words; line breaks have no width. The text is laid out like the stored `content`: a line break between lines and a blank line between blocks, so a phrase broken over two lines isn't found, as with PDF text.
- **The search box knows about recognition.** It's enabled as soon as one page of the document has been read (`recognisedPageCountProvider`), so a search can start while the rest is being read; when the job finishes, an open search runs again, without moving, to take in the pages read since. With nothing read yet it says "This scanned PDF has no text yet. Recognise it to search." beside a *Recognise text* button (the ⋮ menu is hidden while searching), or that search waits for the first page while the job runs; without a recogniser it keeps the old message.
- **Previous and next bring a match clear of the bars, for every PDF.** pdfrx scrolls only until a match touches the viewer's edge, which is under the bottom bar (or just above the keyboard), so going back a page left the match out of sight. Both searchers now get `onNavigateToMatch: _showMatch`: a match already in the part of the screen no bar covers stays put, and any other is brought to the middle at the current zoom (the same `_showArea` the Annotations list uses).
- **Checked on the emulator** with `scanned-text.pdf`: Search first offered *Recognise text*, which read the pages and enabled the box; "survey" was highlighted exactly over the word on the sideways-stored page, "234" over its share of "1,234.50" on both pages, and previous and next moved between pages with the match in clear view. The field guide still searches as before ("sample": 1 / 1000+), and a match on page 5 came to the middle of the screen.

## 2026-12-08 — Phase 12, step 2: storing recognised text, and the job

- **`ocr_pages` (database v5)**, keyed by (hash, page) like bookmarks: the page's text (`content`, for search and copying), its lines and words with their boxes as JSON (`lines`, `ocr_geometry.dart`, a tenth of a point is enough), which recogniser read it (`engine`, "mlkit-latin", so a better one can read pages again) and when. A page where nothing was found gets a row with empty text, so it isn't read again.
- **It follows the document like the rest of the library data:** `carryOver` moves it with its pages (a duplicated page's text goes to both copies; a save that matches a document already in the library keeps that document's own text), earlier versions keep it in their snapshot (`ocrPages` in `backup.json`; older backups have none), and library backups include it (the database copy has it; restore adds pages this phone hasn't read). **Unlike annotations, it is dropped when another app changes the file** (`recordOpened` with a stale row): the new content may not match, and it can always be read again.
- **The job (`OcrJob`, `ocr_job.dart`)** reads only the pages that have no text of their own (`PdfService.pageHasText`) and haven't been read, one at a time, each kept as soon as it's read. Cancel stops after the page being read; starting again carries on from there. Three pages failing in a row means the recogniser itself is broken, so it stops. It lives while the reader is open (a family provider of the open document, kept alive by the reader's listener): leaving the reader, *Organise pages* and *Earlier versions* stop it, the last two because saving gives the file a new hash and a page read afterwards would be kept under the old one.
- **Where it's offered:** *Recognise text* in the reader's ⋮ menu, for a document where no text was found when it was opened (`hasTextLayer` false), while pages are left to read and a recogniser is there. A document with some text pages and some scanned ones isn't offered it yet. Progress is a card above the bottom bar (page n of m, a bar, Cancel); the result is a message ("Text recognised on 2 of 3 pages. The other looks blank.").
- **Checked on the emulator** with the new `test_assets/scanned-text.pdf` (readable text, a page stored sideways with /Rotate 90, a blank page): all three read in about a second, the right words in the right places on both pages, an empty row for the blank one, the menu entry gone afterwards and never shown for the field guide; *Organise pages* moved the text with its pages to the saved file's new hash.

## 2026-12-08 — Phase 12, step 1: the text recognition engine

- **ML Kit's bundled Latin model** (`com.google.mlkit:text-recognition:16.0.1`), as PLAN.md says: it runs on the phone, offline, without Google Play services, and the first use needs no download. It costs **5.9 MB** (the release APK went from 15.3 to 21.2 MB). The other choice, the Play services model (`play-services-mlkit-text-recognition`), adds almost nothing to the APK, but needs Play services and downloads the model the first time, like the scanner. Devanagari isn't included yet; each extra script adds a few MB.
- **Kotlin, not a Flutter plugin**, like the scanner: `OcrEngine.kt` on the "pagewick/ocr" channel, behind `OcrService` (`lib/core/platform/ocr_service.dart`, `NoOcr` for a build without it, PLAN.md rule 10). It returns lines (with their block, so paragraphs can be told apart) and words, each with its box in the picture's pixels. The image is decoded off the main thread.
- **Pages are drawn as PNG, not JPEG** (PLAN.md said JPEG): `PdfService.renderPagePng` already existed (Save page as image), PNG is lossless, so letters keep sharp edges, and the file is deleted as soon as the page is recognised. 200 dpi, at low priority (`background: true`) so recognition never holds up the page being read.
- **Word boxes are kept in PDF page coordinates** (`recognisedPageOf` in `lib/features/ocr/recognised_page.dart`, through pdfrx's `Rect.toPdfRect`): on the unturned page, y up, like a real text layer and PageWick's annotations, so search highlights and selection can be drawn the same way.
- **Checked on the emulator** with the real recogniser (`integration_test/ocr_device_test.dart`, not in `all_tests.dart` because it needs a device): a drawn page of text, upright and scanned sideways with a /Rotate of 90, recognised word for word in about a second a page, every word within a few pixels of where it was drawn. **Also checked with R8** (the release build's shrinker, which broke the scanner in v1.3.0): `flutter drive` refuses release builds, so the profile build was given the release R8 settings for that one run. ML Kit's usage logging tried to send and found no transport ("Transport backend 'cct' is not registered"), so the manifest removal from 2026-12-07 covers OCR too. The release APK still has exactly the four permissions.

## 2026-12-07 — Phase 11, step 6: Save a copy with annotations

- **One action, two ways in:** *Save a copy with annotations* in the reader's ⋮ menu (only when the document has annotations, like *Earlier versions*) and in the Annotations list's Export menu, beside Markdown and text. From the list it writes **all** the annotations, drawings included, whatever chips are chosen: the list leaves drawings out, and a PDF with half its marks would be a surprise.
- **Always a copy**, "Book (annotated).pdf" in Documents/PageWick, through `DocumentSaver.saveCopy` (checked before it's kept), never over the file: once in the PDF, PageWick's own annotations can't be edited there (that needs the optional import, not done), so the original keeps the editable ones.
- **The copy takes the bookmarks and reading position, not the annotations.** The reader draws a PDF's own annotations (pdfrx renders them), so copying the rows too would draw every mark twice. `saveCopy` and `carryOver` gained `withAnnotations`.
- **Marks are written as the reader draws them:** the same line boxes, underline and strikethrough thickness (`underlineOf`, `strikeoutOf`), colours and pen widths; highlights at 40% (step 5). Each gets `/NM` "pagewick-<row id>" and its last change as `/M`, for a future import. Rows whose shape can't be read are skipped (`pdfMarksOf` in `lib/features/annotations/annotated_copy.dart`).
- **Progress and failures as messages:** "Saving a copy with annotations…" while it works, then the usual "Saved as … in Documents/PageWick" with Open (the copy opens with the same password). A PDF that forbids annotating gets "The author of this PDF doesn't allow annotations to be added to it…", pointing to Markdown; nothing is saved.
- **Fixed on the way: other apps' annotations looked like links.** pdfrx 0.10.0 lists every annotation that has a comment, author or date as a `PdfLink` with no target, so the reader painted a blue link box over them and swallowed taps on them (a note couldn't be placed there, the bars didn't toggle). The reader now paints only links with a page or web address (`customPainter`), and passes a tap on a target-less one on as a page tap (`reader_viewer.dart`). This affected any PDF annotated in Acrobat, not only PageWick's copies.
- **A save whose bytes are already in the library no longer clobbers or doubles anything** (found in review). `carryOver` used to overwrite that document's row (path, Recent, favourite) and insert every annotation a second time. Now a copy leaves the existing document as it is, like `saveBackupCopy`; a file saved over takes the document over, stays a favourite if it was one, and skips annotations it already has (same page, kind, creation time and shape, the test restoring a backup uses). In practice PDFium writes different bytes each time (two identical extracts hashed differently), so this was latent, but the library shouldn't depend on that.
- Checked on the emulator: the field guide with a highlight, underline, note and stroke → the copy (88 KB) opens in PageWick with the marks drawn from the file and no blue boxes; taps on them toggle the bars; its links still work; pdf.js draws the pulled file the same; the locked sample's copy keeps its password and note; `no-annotating.pdf` shows the message and saves nothing.

## 2026-12-07 — Phase 11, step 5: annotation export spike

- **PDFium is the writer** (PLAN.md option A), called directly through `pdfium_dart` on pdfrx's own PDFium worker (`PdfrxEntryFunctions.instance.compute`), like the page tools. It's MIT/BSD, already in the app, and will work on Windows too. `syncfusion_flutter_pdf` (option B) wasn't needed, so its proprietary licence never had to be accepted by people building PageWick from source.
- **`lib/core/pdf/annotation_writer.dart`, `writeAnnotatedPdf`,** copies a PDF with a list of `PdfMark`s added as real annotations: Highlight, Underline and StrikeOut with QuadPoints over the marked text, Text (a sticky note) and Ink (a pen stroke, with its InkList and width). Comments go in `/Contents` (any Unicode), and each mark can carry a name (`/NM`) and a modified date (`/M`), so a later import can recognise PageWick's own annotations. Annotations already in the PDF stay. It saves like Organise (`FPDF_SaveAsCopy`, not incremental), so a protected PDF keeps its password.
- **Every annotation gets its own appearance stream** (`FPDFAnnot_SetAP`), written by PageWick: filled bands for highlights and lines for underline and strikethrough, the stroke for ink, and a small note icon (a sheet with a folded corner). PLAN.md's question was whether other viewers show the highlights; without an appearance each viewer makes one up, or shows nothing. PDFium's own generator only runs when PDFium draws the page, so it can't be relied on for the file.
- **Highlights are see-through, not multiplied.** In the app they're drawn with multiply, so the text stays black. `FPDFAnnot_SetAP` can't set a blend mode: it adds the opacity as an `/ExtGState` with `/BM /Normal`. The export uses 40% opacity, which keeps the text readable in every viewer, at the cost of a slightly paler yellow than in the app.
- **Positions are shifted back to the page's own coordinates.** pdfrx measures from the corner of the page's visible box (its crop box), and PageWick stores annotations that way. A PDF annotation is placed in the page's full coordinate space, so the writer adds the box's corner back (`FPDF_GetPageBoundingBox`). Turned pages need nothing: pdfrx's text boxes and PDF annotations are both on the unturned page.
- **A PDF whose author forbids annotating is refused** (`AnnotatingNotAllowed`, from the permission bit 0x20), as printing is. The export screen will say so.
- **Checked three ways** (`test/core/annotation_writer_test.dart`, on the field guide, `cropped-box.pdf`, a page turned with Organise, the locked sample and `no-annotating.pdf`):
  1. PDFium reads back each annotation's kind, quads, text and appearance, and renders the highlight over its words (pixel test).
  2. pypdf shows the expected `/Rect`, `/QuadPoints`, `/C`, `/CA`, `/AP` and UTF-16 `/Contents`.
  3. **pdf.js** (Firefox's viewer, which shares no code with PDFium) draws every mark in the right place, on the cropped and the turned page too, and lists the comments. Chrome uses PDFium, so it isn't an independent check.
  Adobe Acrobat hasn't been tried on this PC yet; sample exports were handed to the user to open in it.
- **Next (step 6):** *Export annotated copy* maps the database annotations to `PdfMark`s (using the app's own underline and strikeout shapes) and saves through `DocumentSaver.saveCopy`.

## 2026-12-07 — Phase 11, step 4: earlier versions

- **Called "Earlier versions", not backups**: Settings already has "Back up library" and "Restore library" for the library zip, and two kinds of backup in one Settings list would be confusing. The files are still the step 1 backups in `filesDir/backups/`.
- **Two ways in:** Settings → *Earlier versions of PDFs* lists them all, newest first, with each file's name, when it was replaced, its size and its folder ("Download", "Documents/Taxes", "Internal storage", "Imported copies"); the reader's ⋮ menu has *Earlier versions* below Combine, **only when the open file has some**, listing just that file's. A header gives the count and space used, and the limit (20 newest, 512 MB). Tapping a version offers *Restore this version*, *Save as copy* and *Delete this version*; *Delete all* is in the top bar.
- **Restore goes through the saver** (`DocumentSaver.restore`): the version is copied next to the file as the usual temp file and its size checked, **the current file is backed up first** (with its library data), then the temp file is renamed over it and Android's media index told. So a restore can itself be undone from the same list. The version restored is then removed from the list, being the file again. If the file is gone, it's put back where it was. If the folder can't be written to, the message suggests Save as copy, as with Save.
- **The library data comes back with the file:** the version's `backup.json` snapshot (reading position, bookmarks, annotations) replaces what the replaced file had, which went into its own backup. Checked on the emulator: page 1 deleted and saved (its bookmark went with it), then restored: 120 pages, the original bytes, the bookmark back.
- **From the reader, the reader reopens the restored file** in its place, like after Save. From Settings, a message says "Restored the earlier version of “Guide.pdf”" with an Open button.
- **Save as copy** puts "Guide (earlier version).pdf" in Documents/PageWick with the version's library data, out of Recent until opened, like other copies. It leaves the version in the list.
- **The reader refreshes its list after Save.** The list is an auto-disposed Riverpod provider. After Save, the new reader started watching it before the old reader let go of it, so it kept the old, empty answer and the menu item didn't appear. The reader now invalidates the list after Save.
- **The accessibility test now covers Organise pages (with a page selected), Extract pages, Split, Combine PDFs, Earlier versions and its actions sheet.** They had been checked by hand only. It found that the actions sheet overflowed at 200% text in phone landscape; it now scrolls. `pumpApp` now fakes the PDF service and the page thumbnails too, since tests have no PDFium.

## 2026-12-07 — Phase 11, step 3: extract, split and combine

- **Extract and split are one screen**, "Extract or split pages" in the reader's ⋮ menu, with two modes. *Extract pages* takes page ranges as people write them ("1-3, 7, 10-12"; commas or semicolons; any dash; "10-8" counts down; repeats allowed) and saves one PDF with those pages in that order. *Split* saves all the pages as several PDFs, either *Every few pages* (10 each to start with for a document over 10 pages, else 1) or *By ranges*, one PDF per range. Typing is checked as it goes ("Pages go from 1 to 120."), and the screen says what it will make ("Makes 12 PDFs.") before anything is saved. Ranges are typed rather than ticked on thumbnails: it's quicker for long documents, and Organise pages already covers picking by sight.
- **Every new PDF goes to Documents/PageWick through the saver's Save as copy**, so each is checked before it's kept and takes its pages' bookmarks and annotations along (the `PageMap` of its pages). The document itself is never changed. Names say what's in them: "Book (pages 1-3, 7).pdf", "Book (page 4).pdf", or "Book (selected pages).pdf" when the list would make a long name. Android adds a number if the name is taken.
- **Splitting shows its progress and can be cancelled**; the PDFs already saved are kept, and the reader says how many ("Saved 9 PDFs in Documents/PageWick"). One new PDF gets the usual message with an Open button. If one fails, the message says how many were saved before it.
- **Extracting uses the step 2 arranger** (`writeArranged` with the chosen pages), so outlines and links of the kept pages still work, and a protected file's copy keeps its password.
- **Combine is reachable from two places:** "Combine with other PDFs" in the reader's ⋮ menu starts the list with the open document, and **New PDF in the home top bar is now always a menu**, with *Combine PDFs* below *Scan with camera* (when there is a scanner) and *Choose photos*. PDFs are added one at a time with the system file picker and ordered by dragging their handles; the same file can be added twice. Protected files ask for their password when added.
- **PageWick copies each picked file into its own folder (`combine/`) first**, because the picker hands back a copy that the next pick replaces. The copies are deleted when the screen closes.
- **The combined PDF has no password** and no table of contents: PDFium's `FPDF_ImportPagesByIndex` into a new document copies pages, not outlines or security. The screen says "The combined PDF won't have a password." when any input had one. Merging the outlines can come later if people ask; carrying one input's password onto the whole would be a surprise either way.
- **The combined PDF opens straight away**, replacing the Combine screen, like New PDF. It's named "Combined 2026-12-07 11.30.pdf" and isn't linked to the library data of its inputs.
- **The saver gained `saveNew`** for files that come from nothing in the library (New PDF still has its own path through `PhotoPdfMaker`; it can move over later).
- Checked on the emulator: extract "1-3, 7, 1000-999" from the 1000-page sample (6 pages in that order, 6.7 KB, checked with pypdf); split it every 10 (100 PDFs at about three a second, spot-checked with pypdf), and again with Cancel after 9; combine from the reader with the locked sample added (wrong password refused, right one accepted, dragged to the top: 1005 pages in that order, no password); combine from home with the 120-page sample twice; Back asking first; the copies folder empty afterwards.

## 2026-12-07 — Phase 11, step 2: Organise pages

- **Organise pages is in the reader's ⋮ menu**, below Rotate view. It shows the document's pages as a grid of thumbnails, like New PDF: tap a page for its tools (Rotate, Move earlier, Move later, Duplicate, Delete with Undo), or hold it to drag it. A duplicate goes right after its page. The last page can't be deleted. Nothing changes until the user taps **Save** or **Save as copy**, which are greyed out until the pages differ from the file's; Back asks before throwing changes away.
- **Save** replaces the file through the step 1 saver (temp file, check, backup, rename), then the reader makes way for the saved file, opened afresh at the same page, which has moved with its bookmarks and annotations. **Save as copy** puts "Book (edited).pdf" in Documents/PageWick and offers to open it; the document stays as it was. A failure says why and keeps the changes on screen: a folder PageWick can't write to suggests Save as copy.
- **The screen opens its own copy of the file** for its thumbnails: the reader's may be turned for viewing, and nothing on this screen should change what the reader shows.
- **pdfrx can't do this, so PageWick calls PDFium itself.** pdfrx_engine 0.10.0 loses moves, deletions and duplicates when a document's own pages are rearranged (docs/pdfrx-notes.md); only turns survive. `page_arranger.dart` uses PDFium's own page functions through `pdfium_dart` (MIT, already in the app through pdfrx; now a direct dependency, with `ffi`), on pdfrx's own PDFium worker via `PdfrxEntryFunctions.instance.compute`, so it never runs alongside pdfrx's rendering. Pages that stay keep their page objects, so the table of contents and links still point to them, and the file keeps its password. That this works is also good news for the annotation export spike (step 5).
- **Password-protected files stay protected** after saving (checked with the sample: no password, no opening). **The password is kept in memory while the document is open** (`OpenedDocument.password`), never stored, so the organiser and the saver can open the file again, and the reader reopens the saved file without asking.
- Checked on the emulator: on the 120-page sample, moving, turning, duplicating and deleting, then Save as copy (its pages and contents checked with pypdf), then Save (the file replaced, its backup and `backup.json` in place, Android's media index showing the new size, the reader back on the moved page with its bookmark); the locked sample saved and reopened without a second password prompt; dragging a page; Back asking before discarding.

## 2026-12-07 — Phase 11, step 1: how a PDF is saved

- **One saver for every change PageWick makes to a PDF** (`DocumentSaver` in `lib/core/saving/`), following PLAN.md rule 9: the new version is written next to the original as `name.pdf.pagewick-tmp`, opened again and its page count checked, the original is copied into the backups, and only then is the new file renamed over it. Any failure before the rename deletes the temp file (and the backup just made), so the original is never touched. A temp file left by a killed app is deleted by the next save of that file and never opened.
- **Encrypted files are checked with the password they were opened with**; the saver asks for it once, so a file that comes out wanting a different one fails the check. Whether page tools keep the encryption is for step 2 to find out on a real file.
- **Each backup is a folder** in the app's `backups/`, named by the time it was made, with the old file under its own name and `backup.json`: where it was, when, its fingerprint, and **a copy of its library data** (reading position, bookmarks, annotations). Restoring it (step 4) can then put the annotations back exactly as they were, which re-mapping pages backwards couldn't do after a deletion.
- **At most 20 backups and 512 MB of them**, oldest deleted first, but the newest is always kept whatever its size, so the last save can always be undone. Not a setting for now.
- **The library data follows its pages** through a `PageMap` (for each new page, the old page it was, or none): the reading position goes to the first copy of its page, or the nearest page kept before it; a bookmark goes to the first copy; an annotation is moved to the first copy and copied onto the others; those on deleted pages are deleted. Turning a page needs nothing, since annotations are kept in the unturned page's coordinates. `ocr_pages` (Phase 12) will have to join `carryOver`.
- **Save as copy** writes and checks the file in the app's own folder, then hands it to Documents/PageWick like New PDF does, so it works without All files access; the copy gets its own copy of the library data and isn't in Recent until opened.
- **After a save, Android's media index is told** (`MediaScannerConnection.scanFile`), so other apps and All PDFs see the new size and date. If that fails it's logged, not reported: the file is saved.
- No screen uses it yet; it's covered by unit tests (`test/core/saving_test.dart`) with the fake PDF service.

## 2026-12-07 — Phase 10, step 4: the camera scanner, without Google's usage logging

- **The scanner is Google's ML Kit Document Scanner**, as planned: it finds the page's edges, straightens it, offers filters and clean-up, takes several pages, and can also find the page in a photo from the gallery. Its screens and models are part of Google Play services, so it adds little to PageWick (the release APK went from about 15.0 to 15.2 MB). The first time, Play services downloads it and shows its own progress screen.
- **The problem:** ML Kit brings Google's usage logging (`com.google.android.datatransport` with its `cct` backend) into the app, which would send device, app and performance details to Google from PageWick itself, over its INTERNET permission (Google's "ML Kit Android data disclosure"). That breaks PRIVACY.md ("It collects nothing") and the rule that nothing but the opt-in update check goes online. PLAN.md's "ML Kit must use bundled models" can't apply: the Document Scanner only exists through Play services. **Decided with the user: keep the scanner and take the logging out.** The other choices were disclosing the logging, or our own camera flow without automatic edge detection.
- **How:** `AndroidManifest.xml` removes the logging's `TransportBackendDiscovery` service, which is how it finds the backend that uploads. With no backend, the logging drops every event before storing or scheduling it ("Transport backend 'cct' is not registered" in logcat). It also removes `ACCESS_NETWORK_STATE`, which only the upload job used, so the permissions are the same four as before. The logging's job service and receiver stay declared: nothing schedules them, and if something ever did while they were missing, Android would throw.
- **Checked on the emulator:** a two-page scan and a PDF made from it, with PageWick's network counters (`dumpsys netstats`, `mAppUidStatsMap`) at zero bytes throughout, while logcat showed PageWick's process trying to log three times and dropping each event. The scan screen runs in Google Play services, whose own traffic is Google's (PRIVACY.md says so).
- **Our own Kotlin (`DocumentScanner.kt`), not the `google_mlkit_document_scanner` plugin**, as with the photo picker: one call and one result. Everything Google-only is in that file, its Gradle dependency and the two manifest removals, so a build without Google's parts (F-Droid) drops those and uses `NoScanner` (rule 10).
- **Scanned pages go to the New PDF screen as JPEGs**, not the scanner's own PDF: they can be mixed with photos, reordered, turned, cropped, and saved at the chosen page size and quality, and the PDF is saved and opened the same way. A PDF started from the scanner is called "Scan 2026-12-07 08.54.pdf".
- **Where:** with Google Play services, New PDF in the home top bar opens a small menu (Scan with camera, Choose photos), and the New PDF screen gets "Scan more pages" beside "Add photos". Without Play services, New PDF goes straight to the photos, as before. If the scanner can't start, it says so: "The scanner couldn't start. It needs Google Play services, and the first time, a moment to download."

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

*Replaced for Scroll continuously on 2026-12-09 (Android's scrolling in the reader): small moves drifted.*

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
