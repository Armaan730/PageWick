<div align="center">

# Pagewick

**A calm, offline PDF reader for Android.**<br>
Open source, private by design, built with Flutter and PDFium.

[![License: MIT](https://img.shields.io/github/license/Armaan730/PageWick?color=blue)](LICENSE)
![Android 11+](https://img.shields.io/badge/Android-11%2B-3DDC84?logo=android&logoColor=white)
![Flutter 3.50](https://img.shields.io/badge/Flutter-3.50-02569B?logo=flutter&logoColor=white)
![Status: early development](https://img.shields.io/badge/status-early%20development-orange)

[Features](#features) · [Roadmap](#roadmap) · [Privacy](#privacy) · [Building](#building-from-source) · [License](#license)

</div>

---

> [!NOTE]
> **Pagewick is in early development.** There's no release to download yet, and the app can't open PDFs yet.
> To hear when v1.0 is out, click **Watch → Custom → Releases** at the top of this page.
>
> The code still uses the working name `xpdf`. It's renamed to Pagewick before v1.0.

## Features

Planned for **v1.0**:

| | |
|---|---|
| 📂 **Open from anywhere** | Browse folders, see every PDF on your phone, or open files from "Open with" and shares |
| 📖 **Comfortable reading** | Smooth scrolling or page by page, pinch and double-tap zoom, fit to width or to page |
| 🔎 **Search** | Find text anywhere in the document, with every match highlighted |
| ✂️ **Select & copy** | Long-press to select text, then copy or share it |
| 🧭 **Find your way** | Table of contents, page thumbnails, go to page, and working links |
| 🔖 **Resume** | Reopens every document where you left off, even after you move or rename the file |
| 🌙 **Easy on the eyes** | Light and dark themes, plus night and sepia page modes |
| 🔒 **Password PDFs** | Opens encrypted files. Passwords are never saved. |

## Roadmap

| Release | What's in it | Status |
|---|---|---|
| **Setup** | Project, tools and a test of the PDF engine | ✅ Done |
| **v1.0** | The reader: everything under [Features](#features) | 🚧 Next |
| **v1.1** | Bookmarks, favourites, two-page view, print, share, save a page as an image | Planned |
| **Later** | Highlights, underlines, notes and freehand drawing | Planned |
| | Document scanner, and photos → PDF | Planned |
| | Page tools: reorder, rotate, delete, merge and split; export highlights into the PDF | Planned |
| | OCR, to search and copy text in scanned PDFs | Planned |
| | A Windows version | Planned |

The full plan, phase by phase, is in [PLAN.md](PLAN.md).

## Privacy

- **No internet.** Release builds ship without Android's internet permission, so Pagewick can't send anything anywhere. Links in a PDF open in your browser, and only after you confirm.
- **No ads, no tracking, no accounts.** No analytics or crash-reporting services. Logs stay on your phone unless you choose to share them.
- **Your files stay where they are.** Pagewick asks for *All files access* so it can list and open PDFs anywhere on your phone. You can say no and still open files with "Open with" or share.

## Requirements

- Android 11 or newer
- Windows support is planned for later

## Building from source

You'll need [Flutter](https://docs.flutter.dev/get-started/install) 3.50 or newer and the Android SDK.

```bash
git clone https://github.com/Armaan730/PageWick.git
cd PageWick
flutter pub get
flutter run          # with a phone or emulator connected
```

To build an installable debug APK, run `flutter build apk --debug`.

<details>
<summary><b>Project docs</b></summary>

| File | What's in it |
|---|---|
| [PLAN.md](PLAN.md) | The build plan: stack, architecture, design rules and phases |
| [docs/decisions.md](docs/decisions.md) | Decisions made along the way, and why |
| [docs/gotchas.md](docs/gotchas.md) | Pitfalls found while building |
| [docs/pdfrx-notes.md](docs/pdfrx-notes.md) | Notes on the PDF engine's API |
| [test_assets/](test_assets) | Sample PDFs used for testing |

</details>

## Contributing

Pagewick is at an early stage, so the code changes quickly. Bug reports and ideas are welcome in [Issues](https://github.com/Armaan730/PageWick/issues). For a larger change, please open an issue first so we can talk it through.

## License

Pagewick is released under the [MIT License](LICENSE).

It's built on [pdfrx](https://pub.dev/packages/pdfrx), which uses [PDFium](https://pdfium.googlesource.com/pdfium/), the PDF engine in Google Chrome.

---

<div align="center">
<sub><i>Pagewick</i>: page + wick, for reading by candlelight.</sub>
</div>
