# Privacy

This page is about the Android app. The Windows app differs in a few ways: see *PageWick for Windows* below.

PageWick is a PDF reader that works entirely on your phone. It collects nothing. The only time it goes online is to check for updates, and only if you agree. Android itself may keep a copy of your library in your Google account, if its backup is on: see *Android's own backup* below.

## Update checks

The first time you open PageWick, it asks whether to check for updates. Until you say yes, it never connects to the internet.

If you say yes, about once a day PageWick asks GitHub (`api.github.com`) for the latest release of PageWick. If you tap *Check for updates* in Settings, it asks once, whether automatic checks are on or not. Each check is one request. It carries PageWick's version number (for example `PageWick/1.0.0`) and nothing else: no identifier, no list of your files, nothing about your reading. Like any website, GitHub sees your IP address. GitHub's own privacy statement applies to that: <https://docs.github.com/site-policy/privacy-policies/github-general-privacy-statement>.

When you choose to install an update, PageWick downloads the APK from the same GitHub release, checks it against the checksum GitHub publishes, and hands it to Android, which asks you to confirm. Nothing is installed without that confirmation.

You can turn automatic checks off at any time in Settings → Updates.

There are no ads, no analytics, no crash reporting services and no accounts.

## Scanning documents

*New PDF → Scan with camera* uses Google's document scanner, which is part of Google Play services on your phone. While you scan, you're in Google's scanner, not in PageWick: it uses the camera on Google Play services' behalf (PageWick has no camera permission), and the first time, Google Play services downloads the scanner. PageWick only receives the pages you keep. What Google Play services itself sends to Google is covered by Google's privacy policy: <https://policies.google.com/privacy>.

The scanner comes with a usage-reporting component that would send details about your phone and the app to Google from inside PageWick. PageWick removes it, so PageWick itself still sends nothing. Without Google Play services, New PDF only offers your photos.

When you tap a web link inside a PDF or on the About screen, PageWick asks first and then hands the link to your browser. From then on, what happens is up to that browser.

## What stays on your phone

PageWick keeps the following in its private app storage. Other apps can't read it.

- **Your library:** which PDFs you opened and when, and the page and zoom you left them at. Each PDF is identified by a fingerprint (SHA-256) of its contents.
- **Bookmarks and annotations:** the pages you bookmarked, and your highlights, underlines, strikethroughs, notes, comments and drawings. A mark keeps the words it covers (only when the PDF allows copying), so they can be listed and exported. None of this is written into your PDFs unless you save a copy with annotations (see below).
- **Recognised text:** when you use *Recognise text* on scanned pages, the words found on each page and where they are. The pages are read on your phone by Google's ML Kit, which is built into PageWick: nothing is sent anywhere, and the pictures of the pages it reads are deleted straight away. The text is not written into your PDF; *Save a searchable copy* writes it into a new copy in Documents/PageWick, where anyone you give the file to, and any app that opens it, can read it.
- **Signatures:** the signatures and initials you draw under *Sign*, when you choose to keep them for next time. They are left out of library backups and of Android's own backup. Hold one in the list to delete it. The signed copy you save in Documents/PageWick contains your signature, so anyone you give that file to can see it and copy it.
- **Thumbnails:** small pictures of the first page, used in the Recent list.
- **Photos and scans for a new PDF:** while you arrange them on the New PDF screen, PageWick works on copies, which it deletes when you leave that screen. The PDF you create is saved in Documents/PageWick, where other apps with access to your files can read it.
- **PDFs being combined:** *Combine PDFs* copies each PDF you pick while you put them in order, and deletes the copies when you leave that screen.
- **Earlier versions of your PDFs:** when PageWick saves changes over a PDF (for example after *Organise pages*), it first keeps a copy of the version it replaces, with its bookmarks, annotations and recognised text, so you can restore it. It keeps the 20 newest, up to 512 MB in all. Settings → Earlier versions of PDFs lists them and deletes them.
- **Imported copies:** when another app shares a PDF that PageWick can't open where it is (for example from Gmail or WhatsApp), PageWick keeps a copy. You can see and delete these in Settings → Imported copies.
- **Settings:** theme, default reading mode and similar preferences, including whether to check for updates and when the last check was.
- **Downloaded updates:** an update's APK, kept until it's installed, then deleted.
- **Logs:** a small log of errors, used to find bugs. File locations in the log are shortened to the file name. The log never contains the text of your documents or any passwords.

Uninstalling PageWick deletes all of this from your phone.

## Android's own backup

Android can back up apps' data to your Google account. That's a setting of your phone, not of PageWick (usually Settings → Google → Backup), and PageWick isn't told when it happens. If it's on, the copy includes:

- your library, bookmarks and annotations (with the words they cover and your notes), and recognised text
- your settings

It leaves out your signatures, your PDFs, the copies and earlier versions PageWick keeps of them, the pictures of their pages, and the logs. Google's privacy policy covers the copy in your account: <https://policies.google.com/privacy>. To keep your library out of it too, turn backup off in Android's settings.

When you set up a new phone directly from the old one, Android can move PageWick's data across. Signatures aren't moved.

## Library backups

Settings → Back up library saves your library, bookmarks, annotations, recognised text and thumbnails as a .zip file (not your signatures, settings, logs, imported copies or the PDFs themselves) in your Downloads folder. It's an ordinary file: other apps with access to Downloads can read it, it stays when PageWick is uninstalled, and you decide where it goes from there.

## Exported annotations

In a document's Annotations tab, *Save as Markdown* writes your highlights and notes to a file in Downloads, where other apps with access to Downloads can read it. *Share as text* hands them to the app you choose. *Save a copy with annotations* (also in the reader's ⋮ menu) writes them into a new copy of the PDF in Documents/PageWick, where anyone you give the file to, and any app that opens it, can see them, including the text of your notes and comments. Nothing is exported unless you ask.

## Permissions

- **All files access** (optional): lets PageWick list and open the PDFs on your phone where they are, without copying them. You can say no and still open PDFs shared from other apps.
- **Internet:** used only for the update checks and downloads described above.
- **Install unknown apps** (asked for the first time you install an update): lets PageWick hand a downloaded update to Android's installer. Android still asks you to confirm every update.

## PageWick for Windows

The Windows app, which is a beta, does the same as above with these differences:

- **It never goes online.** It has no update check and no scanner. A web link in a PDF opens in your browser, after PageWick asks. A PDF that OneDrive keeps online only is downloaded by OneDrive when you open it.
- **Where your library is:** `%APPDATA%\com.armaan730\PageWick`, in your Windows account. That holds the library, bookmarks, annotations, signatures, settings, earlier versions and logs. Windows doesn't keep a folder like this private to one app: other programs you run can read it.
- **Uninstalling leaves it there,** so that installing PageWick again brings your library back. To remove everything, delete that folder after uninstalling.
- **It lists PDFs only in the folders you choose.** You can open any other PDF yourself.
- **Files you save** go to Documents\PageWick or Downloads, and printing goes through Windows to the printer you choose.
- **Android's own backup** and the permissions above don't apply.

## Sharing logs

The log only leaves your phone if you choose to send it: Settings → About → Share logs shows you its full contents first, then lets you pick an app to send it with.

## Changes

If this ever changes, this file will change with it. Its history is public in the repository.

## Contact

Questions or concerns: open an issue at <https://github.com/Armaan730/PageWick/issues>.
