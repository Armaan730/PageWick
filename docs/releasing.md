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

## README pictures

The three showcase pictures in `docs/images/` are screenshots from the Android emulator, composed by a script. Redo them when a release changes how the screens look.

1. **Sample books.** `python tool/make_readme_books.py assets/fonts <dir>` makes seven public-domain books. Push them to the emulator as `Books/` (Pride and Prejudice, Alice in Wonderland, Frankenstein, The Time Machine), `Documents/Philosophy/` (Meditations, The Art of War) and `Download/` (Moby Dick), with nothing else on it: move the test samples aside and put them back afterwards. Then rescan: `adb shell content call --method scan_volume --uri content://media --arg external_primary`.
2. **App.** `flutter build apk --profile` (no debug banner), install it, `adb shell pm clear com.armaan730.pagewick.debug`, and grant file access with `adb shell appops set com.armaan730.pagewick.debug MANAGE_EXTERNAL_STORAGE allow`.
3. **Clean status bar.** `adb shell settings put global sysui_demo_allowed 1`, then broadcast `com.android.systemui.demo` with `enter`, `clock -e hhmm 0930`, `battery -e level 100`, and `notifications -e visible false`. Finish with `exit`.
4. **Library.** Open each book at a different page, star four, and leave Pride and Prejudice last. On its first chapter page, add a highlight, a red underline with a comment, a sticky note, a pen circle and a bookmark. Back steps back through *Go to page* jumps, so after a jump, leave with the Home key and reopen the app.
5. **Screenshots** (1080 × 2400, `adb exec-out screencap -p`), named as at the bottom of `tool/make_showcase.py`: Desk blotter in green leather, light theme for Home, All PDFs as a grid, the annotated page, its Annotations list and Organise pages with two turned pages selected; dark theme for the same page in Night, the Style sheet and the Page colour sheet; Material in Slate blue, light theme, for Home.
6. **Compose.** `python tool/make_showcase.py <screenshots> assets/fonts docs/images`. Then put the emulator's settings and samples back.
