# Contributing to PageWick

Thanks for helping. Bug reports, ideas and code are all welcome.

## Before you start

- **Bugs and ideas:** open an [issue](https://github.com/Armaan730/PageWick/issues/new/choose). The templates ask for what's needed.
- **Never attach a private PDF** to an issue. Issues are public. Describe the file instead (pages, where it came from, what tool made it), or attach a sample that shows the same problem.
- **Security problems:** don't open an issue. See [SECURITY.md](SECURITY.md).
- **Bigger changes:** please open an issue first, so we can agree on the approach before you spend time on it. Work follows the phases in [PLAN.md](PLAN.md), so a feature from a later phase may have to wait.

## Setting up

You need [Flutter](https://docs.flutter.dev/get-started/install) 3.50.1, the Android SDK and Java 17.

```bash
flutter pub get
flutter run               # with a phone or emulator connected
flutter run -d windows    # the Windows app, on a Windows PC
```

Debug builds install as **PageWick debug** (`com.armaan730.pagewick.debug`), so they sit beside the released app without touching its library. On Windows they're **PageWick Debug**, also with a library of their own.

`flutter test` compiles a small native library for PDFium first, so it needs a C compiler: Visual Studio Build Tools with "Desktop development with C++" on Windows, or the usual build tools on Linux and macOS.

## Checks to run

These must pass before a pull request is merged. CI runs the first three on every push.

```bash
flutter analyze
flutter test
flutter build apk --debug
```

For changes to the reader or file opening, also run the end-to-end test on a device or emulator. Its header in [integration_test/reading_flow_test.dart](integration_test/reading_flow_test.dart) lists the setup.

## How the code is organised

- `lib/app/`: the app shell, themes and shared widgets.
- `lib/core/`: platform access (`DocumentSource`), storage (drift database, settings) and utilities.
- `lib/features/`: one folder per feature (library, reader, search, settings…).
- `android/app/src/main/kotlin/`: the Kotlin file bridge that hands files from other apps to Flutter.

Screens never call platform code or pdfrx directly: they go through `DocumentSource` and `PdfService`, so they can be tested with fakes. [docs/decisions.md](docs/decisions.md) explains why things are the way they are, and [docs/gotchas.md](docs/gotchas.md) lists pitfalls already found.

## Code style

- Format with `dart format` and keep `flutter analyze` clean.
- Import `package:material_ui/material_ui.dart`, not `package:flutter/material.dart` (Material is a separate package from Flutter 3.50).
- Every string users see goes in `lib/l10n/app_en.arb`. Regenerate with `flutter gen-l10n --no-nullable-getter --format`.
- After changing a database table, run `dart run build_runner build`. After bumping the schema version, also run `dart run drift_dev make-migrations` and add a migration test.
- Add a test for each fix or feature. New test files under `test/` also go in `integration_test/all_tests.dart`.
- Write user-facing text in plain, short sentences.

## Dependencies and privacy

- New dependencies must have an MIT-compatible licence (MIT, BSD, Apache 2.0, zlib and similar).
- PageWick has no internet permission. A dependency that adds it back is removed from the release manifest, so check the merged release manifest after adding one.
- Don't commit personal data: real names, email addresses, private PDFs or keys.

## Commit messages

Use `area(Scope): summary`, for example `reader(Search): keep highlights after rotating`.

By contributing, you agree that your work is released under the [MIT License](LICENSE).
