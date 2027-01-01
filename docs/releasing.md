# Releasing

How to publish a new version of PageWick. Releases are built and signed on this PC only; CI never sees the key.

## The signing key

- Keystore: a `.jks` file in a folder outside the repo (alias `pagewick`). Its location is in `android/key.properties` (`storeFile`).
- Its password is in `android/key.properties`, which is git-ignored.
- **Keep two copies of both files away from this PC**, for example on a USB stick and in a password manager. If the key is lost, no one can install an update over their current version without uninstalling it, which loses their library.
- The certificate's SHA-256 fingerprint is in the README. It must never change.

## Steps

1. **Version.** Bump `version:` in `pubspec.yaml`. The part after `+` (the version code) must go up with every release. Move the CHANGELOG's "not released yet" heading to the new version and date, before building: the APK carries CHANGELOG.md, and Settings → What's new shows the section headed `## <version>` (no such section, no row). Update the README: new rows under Features, anything no longer true under Known limitations, and the Roadmap status.
2. **Checks.** `flutter analyze` and `flutter test` pass, CI is green on `main`, and the end-to-end test passes on an emulator (see its header). Release APKs are 64-bit ARM only, so to try one on the x86_64 emulator, build it with `$env:PAGEWICK_X86 = '1'` first (and `Remove-Item env:PAGEWICK_X86` before building the APK you publish).
3. **Build.**
   ```powershell
   flutter build apk --release
   ```
   Gradle warns if `android/key.properties` is missing; never publish a build that shows that warning.
4. **Verify the APK** (build tools 36.0.0):
   ```powershell
   $bt = "$env:LOCALAPPDATA\Android\Sdk\build-tools\36.0.0"
   & "$bt\apksigner.bat" verify --print-certs build\app\outputs\flutter-apk\app-release.apk
   & "$bt\aapt2.exe" dump badging build\app\outputs\flutter-apk\app-release.apk | Select-String "package:|permission|native-code"
   ```
   The certificate SHA-256 matches the README, the package is `com.armaan730.pagewick` with the new version, `native-code` lists only `arm64-v8a` (the APK is about 21 MB since 1.4.0's text recogniser), and the permissions are exactly these four: MANAGE_EXTERNAL_STORAGE, INTERNET (the update check only), REQUEST_INSTALL_PACKAGES and `com.armaan730.pagewick.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION` (added by AndroidX). Anything new came from a dependency: find out why before publishing.
5. **Try it.** Install it over the previous release on the phone: the library and reading positions must still be there. Then use each feature the release adds in this build, not only in a debug build: R8 shrinks only the release build and can break code that libraries reach by reflection (v1.3.0's scanner; docs/gotchas.md). Use it for real reading for a few days before publishing a major version.
6. **Name and checksum.**
   ```powershell
   Copy-Item build\app\outputs\flutter-apk\app-release.apk PageWick-1.0.0.apk
   (Get-FileHash PageWick-1.0.0.apk -Algorithm SHA256).Hash.ToLower()
   ```
7. **Publish.** Commit, then tag and create the release with the APK attached:
   ```powershell
   git tag v1.0.0
   git push origin v1.0.0
   gh release create v1.0.0 PageWick-1.0.0.apk --title "PageWick 1.0.0" --notes-file notes.md
   ```
   `notes.md` holds that version's CHANGELOG section and a line with the APK's SHA-256 checksum. The app shows these notes in its update sheet, with Markdown headings, bullet points, *italic* and **bold** drawn as such.

   **The APK must be named `PageWick-x.y.z.apk` and the tag `vx.y.z`:** the in-app updater looks for exactly that asset on the latest release and compares the tag with its own version. Don't mark the release as a pre-release or draft, or `releases/latest` won't return it (that's also how to publish a test release nobody gets offered).
8. **Check the release page:** download the APK on the phone from GitHub and install it once, as a new user would. On a phone with the previous release and update checks on, Settings → Check for updates should offer the new version and install it over the old one.

## The Windows installer

Needs [Inno Setup](https://jrsoftware.org/isinfo.php) 6.7 or newer (`winget install JRSoftware.InnoSetup --scope user`). Windows has a version number of its own (docs/decisions.md, 2027-01-01), given to the build: `--build-name` is the version, and `--build-number` goes up by one with every release for Windows. `version:` in `pubspec.yaml` is Android's.

1. **Changelog.** Head the new section `## Windows <version> (<date>)`, before building: What's new in Settings looks for exactly that.
2. **Build** the app, then the installer, into `build\windows\PageWick-Setup-<version>.exe`:
   ```powershell
   flutter build windows --release --build-name=0.1.0-beta.1 --build-number=1
   & "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe" windows\installer.iss
   ```
3. **Try it** as "PageWick Debug", which has its own folder and library: `flutter build windows --profile` with the same version, then ISCC with `/DTrial`, which makes `PageWick-Debug-Setup-<version>.exe`. Install it over the last release's, open a PDF from Explorer with *Open with*, install it again over itself, and uninstall it.
4. **Checksum:** `(Get-FileHash build\windows\PageWick-Setup-<version>.exe -Algorithm SHA256).Hash.ToLower()`, for the release notes.
5. **Publish** it from `main`, as a release of its own:
   ```powershell
   gh release create windows-v0.1.0-beta.1 build\windows\PageWick-Setup-0.1.0-beta.1.exe --target main --prerelease --latest=false --title "PageWick for Windows 0.1.0 beta 1" --notes-file notes.md
   ```
   **Never let a release for Windows be GitHub's "Latest",** not even a stable one (then without `--prerelease`, but still with `--latest=false`): phones look for the APK in the latest release, and wouldn't find one.
6. **Check** that `gh release list` still has the Android release as Latest, and download the installer once as a new user would.

Never change `AppId` in `windows/installer.iss`: an update wouldn't find the installed version.

## README pictures

The four showcase pictures in `docs/images/` show the real app, drawn on this PC by `flutter test`, with no phone or emulator. Redo them when a release changes how the screens look (about two minutes):

1. **Sample PDFs.** `python tool/make_readme_books.py assets/fonts <books>` makes seven public-domain books, a part-filled form and some drawn landscapes.
2. **Screens.** `flutter test tool/readme_screens.dart --dart-define=BOOKS=<books> --dart-define=OUT=<screens>` starts the app with those PDFs as its library and saves each screen, 1080 × 2400. The library and the marks on the page are in that file.
3. **Compose.** `python tool/make_showcase.py <screens> assets/fonts docs/images` puts them in phones on a plain card, with a status bar and captions, once for GitHub's light theme and once for its dark one (`-dark.png`).

The logo comes from the icon's script: `python tool/make_icon.py --logo docs/images`.
