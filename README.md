<div align="center">

<img src="docs/images/icon.png" width="96" alt="">

# PageWick

**A calm, private PDF reader for Android.**<br>
Open source, private by design, built with Flutter and PDFium.

[![Latest release](https://img.shields.io/github/v/release/Armaan730/PageWick)](https://github.com/Armaan730/PageWick/releases/latest)
[![License: MIT](https://img.shields.io/github/license/Armaan730/PageWick?color=blue)](LICENSE)
![Android 11+](https://img.shields.io/badge/Android-11%2B-3DDC84?logo=android&logoColor=white)
[![CI](https://github.com/Armaan730/PageWick/actions/workflows/ci.yml/badge.svg)](https://github.com/Armaan730/PageWick/actions/workflows/ci.yml)

[Install](#install) · [Features](#features) · [Privacy](#privacy) · [Known limitations](#known-limitations) · [Building](#building-from-source) · [Roadmap](#roadmap)

<img src="docs/images/recent.png" width="30%" alt="The Recent list: a starred document under Favourites, then two recently opened documents, each with how far it has been read">&nbsp;
<img src="docs/images/reader.png" width="30%" alt="A page open in the reader, bookmarked, with the top and bottom bars">&nbsp;
<img src="docs/images/night.png" width="30%" alt="The same page in the Night page colour, with the dark theme">

</div>

## Install

PageWick isn't on Google Play: Play limits the *All files access* permission it uses to browse your PDFs. Signed APKs are published on GitHub instead.

1. Download `PageWick-<version>.apk` from the [latest release](https://github.com/Armaan730/PageWick/releases/latest).
2. Open it on your phone. Android asks you to allow installs from your browser or file manager the first time.
3. Open PageWick and choose whether to allow *All files access*. Without it you can still open PDFs from other apps with "Open with" or Share.

### Updates

The first time you open PageWick, it asks whether to check for updates. If you say yes, it asks GitHub about once a day whether there's a newer release, and shows a bar when there is one. One tap downloads it, checks it against the checksum GitHub publishes, and hands it to Android, which asks you to confirm the update. You can turn this off, or check by hand, in Settings → Updates.

If you'd rather PageWick never goes online, say no and download new versions yourself from the [releases page](https://github.com/Armaan730/PageWick/releases).

<details>
<summary><b>Check that the APK is genuine</b></summary>

Every release is signed with the same key. Its certificate's SHA-256 fingerprint is:

```
08:3B:9C:32:AF:13:73:2F:26:DC:89:E5:89:31:3E:8B:72:EB:39:7F:A5:00:19:18:05:D9:38:66:44:21:EB:5B
```

Check a download with `apksigner verify --print-certs PageWick-<version>.apk` (from the Android SDK build tools), or on the phone with [AppVerifier](https://github.com/soupslurpr/AppVerifier). Each release also lists the APK's SHA-256 checksum.

</details>

## Features

| | |
|---|---|
| **Make a PDF** | Scan pages with the camera (on phones with Google Play services) or pick photos, then crop, turn and order the pages before saving |
| **Open from anywhere** | Browse folders, see every PDF on the phone, or open files from "Open with" and Share |
| **Comfortable reading** | Scroll continuously or one page at a time, pinch and double-tap zoom, fit to width or to page, rotate the view |
| **Search** | Find text anywhere in the document, with every match highlighted |
| **Select and copy** | Long-press to select text, then copy or share it |
| **Find your way** | Table of contents, a page grid, go to page, a page scrubber, and working links |
| **Highlights and notes** | Highlight, underline or strike through text, add sticky notes and comments, change colours, and undo any change |
| **Draw on the page** | A pen in five colours and three widths, and an eraser. Two fingers still scroll and zoom |
| **All your annotations in one list** | Page by page, filtered by kind or colour. Tap one to go to it, or export them as Markdown or text |
| **Annotations other apps can see** | Save a copy of the PDF with your highlights, notes and drawings written into it |
| **Page tools** | Reorder, turn, duplicate and delete pages; extract pages, split a PDF or combine several. Bookmarks and annotations move with their pages |
| **Earlier versions** | Saving over a PDF keeps the version it replaced, so you can restore it |
| **Bookmarks and favourites** | Bookmark pages to come back to, and star documents to keep them at the top of Recent |
| **Two pages side by side** | Turn the phone or tablet sideways to read pages in pairs, like an open book |
| **Print, share and save** | Print through Android's print dialog, send the PDF to another app, or save a page as an image |
| **Resume** | Reopens every document where you left off, even after you move or rename the file |
| **Easy on the eyes** | Light and dark themes, Normal, Sepia and Night page colours, and two styles to choose from |
| **Password PDFs** | Opens encrypted files. Passwords are never saved. |
| **Your library, backed up** | Save Recent, your favourites, bookmarks, annotations and reading positions to a .zip, and restore it on a new phone |

PageWick is checked with TalkBack and at 200% text size, and lays out for tablets and landscape.

## Privacy

- **Online only for updates, and only if you agree.** PageWick's one connection is the update check: a request to GitHub for the latest release, at most once a day, and only if you turned it on or tapped *Check for updates*. It sends nothing about you or your files. Links in a PDF open in your browser, and only after you confirm.
- **The camera scanner is Google's.** *Scan with camera* opens the document scanner in Google Play services, which uses the camera on its own behalf; PageWick has no camera permission and strips the scanner's usage reporting.
- **No ads, no tracking, no accounts.** No analytics or crash-reporting services. Logs stay on your phone unless you choose to share them.
- **Your files stay where they are.** PageWick reads PDFs in place. Only files shared from apps like Gmail or WhatsApp are copied in, and you can delete those copies in Settings.

The details are in [PRIVACY.md](PRIVACY.md).

## Known limitations

- **Android 11 or newer only.** Windows is planned.
- **Scanned PDFs can't be searched or copied from**, because they're pictures of text. OCR is planned.
- **Arabic text sometimes copies wrongly:** some words come out with their letters reversed, and words with vowel marks can lose letters ([pdfrx #431](https://github.com/espresso3389/pdfrx/issues/431)). Both come from the PDF engine's text extraction; the pages themselves display correctly. Hindi copies correctly.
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

`flutter build apk --release` also works without the signing key: it's signed with your debug key, so it can't update the official app.

[CONTRIBUTING.md](CONTRIBUTING.md) explains how to run the tests and what to know before sending a change.

## Roadmap

| Release | What's in it | Status |
|---|---|---|
| **v1.0** | The reader: opening, reading, search, copy, resume, page colours and library backup | ✅ Released |
| **v1.1** | Bookmarks, favourites, two-page view, print, share, save a page as an image | ✅ Released |
| **v1.2** | Highlights, underlines, notes and freehand drawing, with undo, a list of them all, and export | ✅ Released |
| **v1.3** | Document scanner and photos → PDF; page tools: reorder, turn, delete, extract, split and combine; earlier versions; annotations saved into the PDF | ✅ Released |
| **Next** | OCR, to search and copy text in scanned PDFs | Planned |
| **Later** | A Windows version | Planned |

The full plan, phase by phase, is in [PLAN.md](PLAN.md). What changed in each release is in [CHANGELOG.md](CHANGELOG.md).

## License

PageWick is released under the [MIT License](LICENSE).

It's built on [pdfrx](https://pub.dev/packages/pdfrx), which uses [PDFium](https://pdfium.googlesource.com/pdfium/), the PDF engine in Google Chrome. The licences of everything bundled in the app are listed in Settings → About → Open-source licences.

---

<div align="center">
<sub><i>PageWick</i>: page + wick, for reading by candlelight.</sub>
</div>
