<div align="center">

<h1>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/logo-dark.svg">
    <img src="docs/images/logo.svg" height="84" alt="PageWick">
  </picture>
</h1>

**A calm, private PDF reader for Android, with a beta for Windows.**<br>
Read, mark up, sign, scan and shrink your PDFs, all on your phone.

[![Latest release](https://img.shields.io/github/v/release/Armaan730/PageWick?style=flat-square&color=0D696F&labelColor=0A3F43)](https://github.com/Armaan730/PageWick/releases/latest)
[![License: MIT](https://img.shields.io/github/license/Armaan730/PageWick?style=flat-square&color=0D696F&labelColor=0A3F43)](LICENSE)
![Android 11+](https://img.shields.io/badge/Android-11%2B-0D696F?style=flat-square&logo=android&logoColor=FFCF5C&labelColor=0A3F43)
[![Windows beta](https://img.shields.io/badge/Windows-beta-0D696F?style=flat-square&labelColor=0A3F43)](#windows-beta)
[![CI](https://github.com/Armaan730/PageWick/actions/workflows/ci.yml/badge.svg)](https://github.com/Armaan730/PageWick/actions/workflows/ci.yml)

<br>

[Features](#features) · [Architecture & privacy](#architecture--privacy) · [Install](#install) · [Limitations](#known-limitations) · [Build](#building-from-source) · [Roadmap](#roadmap)

<br>

<picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/showcase-dark.png"><img src="docs/images/showcase.png" width="100%" alt="Three phones running PageWick: Home with Continue reading, recent PDFs and the tools; a book page with a highlight, a red underline, a sticky note and a circle drawn with the pen; and the same page at night in the dark theme"></picture>

</div>

## Features

### 📖 Reading & Finding Your Way
- **A library that finds your PDFs** — *Home* opens your last PDF where you left off, like a book, and gathers every tool in one place. *All PDFs* lists every PDF on the phone with its first page, filters, headings and a grid. *Folders* shows where they live, with the ones you use most pinned at the top. Files also open from *Open with* and *Share*.
- **Comfortable reading** — Scroll continuously or one page at a time, pinch and double-tap zoom, fit to width or to page, and rotate the view.
- **Two pages side by side** — Turn the phone or tablet sideways to read pages in pairs, like an open book.
- **Find your way** — A table of contents that opens at the section you're reading and can be searched, a page grid, *Go to page*, a page scrubber, and working links.
- **Search & select** — Find text anywhere in the document with every match highlighted, or long-press to select, copy, and share text.
- **Bookmarks, favourites & resume** — Bookmark pages and see them as small pictures, star documents to keep them in *Favourites* on Home, and reopen every document where you left off — even after moving or renaming the file.
- **Easy on the eyes** — Light, dark, and fully black themes; four page colours, *Normal*, *Sepia*, *Night* and *Black*; and two styles, *Expressive* in seven colours and *Material* in six.

<p align="center"><picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/showcase-styles-dark.png"><img src="docs/images/showcase-styles.png" width="100%" alt="Three phones: Home in the Material style in slate blue; the Style choice in the dark theme, with Expressive's seven colours; and the four page colours, Normal, Sepia, Night and Black"></picture></p>

### ✍️ Highlights, Notes & Drawing
- **Highlights and notes** — Highlight, underline, or strike through text, add sticky notes and comments, change colours, and undo any change, or cancel an edit with ✕.
- **Draw on the page** — A pen in five colours and three widths, and an eraser. Two fingers still scroll and zoom.
- **All your annotations in one list** — Page by page, filtered by kind or colour. Tap one to go to it, or export them as Markdown or text.
- **Annotations other apps can see** — Save a copy of the PDF with your highlights, notes, and drawings written into it.

<p align="center"><picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/showcase-library-dark.png"><img src="docs/images/showcase-library.png" width="100%" alt="Three phones: a book's contents, open at the chapter being read; All PDFs as a grid of first pages with stars and reading progress; and the list of a book's annotations, filtered by kind and colour"></picture></p>

### 🧰 Scanning, Forms & Page Tools
- **Scanned PDFs too** — Recognise the text of scanned pages on your phone, offline, then search, select, and copy it, or save a searchable copy for other apps.
- **Make a PDF** — Scan pages with the camera (on phones with Google Play services) or pick photos, then crop, turn, and order the pages before saving.
- **Fill in a form** — Tap a field to type, tick a box or choose from a list, then save a filled-in copy. On a form without fields, such as a scan, type anywhere on the page.
- **Sign a PDF** — Draw your signature or initials with a finger, place them and the date on the page, and save a signed copy. It's a picture of your handwriting, not a certificate-based digital signature.
- **Page tools** — Reorder, turn, duplicate, and delete pages; extract pages, split a PDF, or combine several. Work on many pages at once, and see what you'll get before you save. Bookmarks and annotations move with their pages.
- **Earlier versions** — Saving over a PDF keeps the version it replaced, so you can restore it.
- **Smaller PDFs** — Make a scan or a PDF full of photos small enough to send: choose how sharp, or the size to stay under, and compare before you save a copy.

<p align="center"><picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/showcase-tools-dark.png"><img src="docs/images/showcase-tools.png" width="100%" alt="Three phones: a rental application being filled in; Organise pages with two turned pages selected; and Compress PDF comparing a photo before and after, 6.3 MB against 292 KB"></picture></p>

### 🔒 Library, Backups & Sharing
- **Password PDFs** — Opens encrypted files. Passwords are never saved.
- **Print, share and save** — Print through Android's print dialog, send the PDF to another app, or save a page as an image.
- **Tidy your files** — Select several PDFs to combine them, share them, move them to another folder (with Undo; they keep their place, stars and annotations), or delete them to the phone's trash for 30 days.
- **Your library, backed up** — Save *Recent*, your favourites, bookmarks, annotations, and reading positions to a `.zip`, and restore it on a new phone.

> [!TIP]
> **Accessibility & layout:** PageWick is checked with TalkBack and at 200% text size, and lays out cleanly for tablets and landscape.

## Architecture & privacy

<p align="center">
  <img src="docs/images/architecture.svg" width="100%" alt="Diagram showing PageWick running PDFium, ML Kit OCR, and library storage offline on the phone with an optional opt-in GitHub release check, and protecting edited PDFs via atomic writes and up to 20 archived earlier versions">
</p>

### Privacy

- **Online only for updates, and only if you agree.** PageWick's one connection is the update check: a request to GitHub for the latest release, at most once a day, and only if you turned it on or tapped *Check for updates*. It sends nothing about you or your files. Links in a PDF open in your browser, and only after you confirm.
- **The camera scanner is Google's.** *Scan with camera* opens the document scanner in Google Play services, which uses the camera on its own behalf; PageWick has no camera permission and strips the scanner's usage reporting.
- **No ads, no tracking, no accounts.** No analytics or crash-reporting services. Logs stay on your phone unless you choose to share them.
- **Your files stay where they are.** PageWick reads PDFs in place. Only files shared from apps like Gmail or WhatsApp are copied in, and you can delete those copies in Settings.

Full details are documented in [PRIVACY.md](PRIVACY.md).

## Install

On a PC? See [Windows (beta)](#windows-beta).

### Android

> [!NOTE]
> PageWick isn't on Google Play: Play limits the *All files access* permission it uses to browse your PDFs. Signed APKs are published on GitHub instead.

1. Download `PageWick-<version>.apk` from the [latest release](https://github.com/Armaan730/PageWick/releases/latest).
2. Open it on your phone. Android asks you to allow installs from your browser or file manager the first time.
3. Open PageWick and choose whether to allow *All files access*. Without it you can still open PDFs from other apps with "Open with" or Share.

#### Updates

The first time you open PageWick, it asks whether to check for updates. If you say yes, it asks GitHub about once a day whether there's a newer release, and shows a bar when there is one. One tap downloads it, checks it against the checksum GitHub publishes, and hands it to Android, which asks you to confirm the update. You can turn this off, or check by hand, in **Settings**.

If you'd rather PageWick never goes online, say no and download new versions yourself from the [releases page](https://github.com/Armaan730/PageWick/releases).

<details>
<summary><b>Verify that the APK is genuine (SHA-256 fingerprint)</b></summary>

Every release is signed with the same key. Its certificate's SHA-256 fingerprint is:

```
08:3B:9C:32:AF:13:73:2F:26:DC:89:E5:89:31:3E:8B:72:EB:39:7F:A5:00:19:18:05:D9:38:66:44:21:EB:5B
```

Check a download with `apksigner verify --print-certs PageWick-<version>.apk` (from the Android SDK build tools), or on the phone with [AppVerifier](https://github.com/soupslurpr/AppVerifier). Each release also lists the APK's SHA-256 checksum.

</details>

### Windows (beta)

PageWick for Windows is new. It has its own layout, with PDFs in tabs, a library beside your folders and a toolbar in the reader, and does most of what the Android app does. Keep copies of PDFs that matter to you, and please [report what goes wrong](https://github.com/Armaan730/PageWick/issues/new/choose).

It needs 64-bit Windows 11, or Windows 10 version 1809 or newer. So far it has been tried on Windows 11 only.

1. Download `PageWick-Setup-<version>.exe` from the newest release [marked for Windows](https://github.com/Armaan730/PageWick/releases?q=windows&expanded=true).
2. Open it. Windows may say that it protected your PC: the installer isn't signed, because a certificate costs money every year. Choose **More info**, then **Run anyway**. To be sure of the file first, see below.
3. Open PageWick and choose the folders that have your PDFs.

It installs for your account only and doesn't need an administrator. If Windows' *Smart App Control* is on, it blocks every unsigned app, and PageWick can't be installed.

**Open PDFs with PageWick by default:** right-click a PDF, choose **Open with → Choose another app**, pick PageWick, then **Always**.

**Updates:** the Windows app never goes online, so it can't tell you about a new version. Download it from the same page and install it over the old one. Your library stays, also when you uninstall PageWick.

**Not on Windows yet:** *Recognise text*, scanning with a camera, and updates inside the app.

<details>
<summary><b>Check the installer (SHA-256)</b></summary>

Each release lists the installer's checksum. In PowerShell, in the folder you downloaded it to, this shows the one you have:

```powershell
(Get-FileHash PageWick-Setup-<version>.exe -Algorithm SHA256).Hash.ToLower()
```

If the two differ, don't open the file.

</details>

## Known limitations

- **Android 11 or newer.** The Windows app is a beta, and [some things aren't in it yet](#windows-beta).
- **Text recognition reads Latin script only** (English, French, Spanish, German and similar languages). A scanned page that has a little text of its own, such as a stamp or page number added by software, counts as typed and isn't read.
- **Arabic text sometimes copies wrongly:** some words come out with their letters reversed, and words with vowel marks can lose letters ([pdfrx #431](https://github.com/espresso3389/pdfrx/issues/431)). Both come from the PDF engine's text extraction; the pages themselves display correctly. Hindi copies correctly.
- **No text menu on PDFs that forbid printing.** When a PDF's author turned printing off, holding a word selects it but shows no menu, so it can't be copied or highlighted. The PDF engine's text selection checks the printing setting where it should check the copying one; the rest of the PDF works normally.
- **XFA-only forms can't be filled field by field.** A few forms, mostly from governments and banks, keep their fields in Adobe's XFA format alone. PageWick says so and lets you type on the page instead.
- **Annotations made in other apps can't be edited in PageWick.** It shows them, but only its own highlights, notes and drawings can be changed. Likewise, once saved into a copy with *Save a copy with annotations*, PageWick's annotations are part of that copy and are edited in the original.
- **64-bit phones only.** The release APK runs on 64-bit ARM, which covers every recent phone. Phones whose Android is 32-bit (some budget Android Go models) and devices with Intel or AMD processors (a few Chromebooks and tablets) can't install it; they can build it from source.

## Building from source

You'll need [Flutter](https://docs.flutter.dev/get-started/install) 3.50 and the Android SDK (with Java 17).

```bash
git clone https://github.com/Armaan730/PageWick.git
cd PageWick
flutter pub get
flutter run                  # with a phone or emulator connected
flutter build apk --debug    # installs as "PageWick debug", beside a release install
```

On Windows, with Visual Studio's *Desktop development with C++*, `flutter run -d windows` starts the Windows app. It calls itself PageWick Debug and keeps a library of its own.

`flutter build apk --release` also works without the signing key: it's signed with your debug key, so it can't update the official app.

[CONTRIBUTING.md](CONTRIBUTING.md) explains how to run the tests and what to know before sending a change.

## Roadmap

| Release | What's in it | Status |
|:---:|---|:---:|
| **v1.0** | The reader: opening, reading, search, copy, resume, page colours and library backup | ✅ Released |
| **v1.1** | Bookmarks, favourites, two-page view, print, share, save a page as an image | ✅ Released |
| **v1.2** | Highlights, underlines, notes and freehand drawing, with undo, a list of them all, and export | ✅ Released |
| **v1.3** | Document scanner and photos → PDF; page tools: reorder, turn, delete, extract, split and combine; earlier versions; annotations saved into the PDF | ✅ Released |
| **v1.4** | Text recognition (OCR): search, select and copy text in scanned PDFs, and save a searchable copy | ✅ Released |
| **v1.5** | A new library: Home with Recent and Tools, All PDFs with first pages, filters and a grid, Folders with pins; select several PDFs to combine, share, move or delete | ✅ Released |
| **v1.6** | New screens for the page tools; five leathers, six Material colours and black backgrounds; more page colours; a simpler Settings and reader menu | ✅ Released |
| **v1.7** | Fill in forms, sign PDFs, and recognise text in PDFs that mix typed and scanned pages | ✅ Released |
| **v1.8** | A new look: the *Expressive* style in seven colours, floating bars in the library and the reader, and new layouts throughout | ✅ Released |
| **v1.9** | Smaller PDFs, a new table of contents with search, a livelier Home and a new icon | ✅ Released |
| **Windows** | PageWick for Windows, with tabs and a layout of its own | 🧪 Beta |

The full plan, phase by phase, is in [PLAN.md](PLAN.md). What changed in each release is in [CHANGELOG.md](CHANGELOG.md).

## License

PageWick is released under the [MIT License](LICENSE).

It's built on [pdfrx](https://pub.dev/packages/pdfrx), which uses [PDFium](https://pdfium.googlesource.com/pdfium/), the PDF engine in Google Chrome. The licences of everything bundled in the app are listed in **Settings → About → Open-source licences**.

<div align="center">
<sub><i>PageWick</i>: page + wick, for reading by candlelight.</sub>
</div>
