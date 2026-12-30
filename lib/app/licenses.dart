import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// PDFium is native code, so Flutter's licences page doesn't list it (or the
/// libraries built into it) by itself. Their licence files ship as assets
/// (assets/licenses/pdfium/, from the pdfium-binaries release pdfrx uses)
/// and are registered here (PLAN.md, Phase 5), along with the bundled
/// fonts' licences (assets/licenses/fonts/).
void registerBundledLicenses() {
  LicenseRegistry.addLicense(() async* {
    final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
    final files = manifest.listAssets().where(
      (path) => path.startsWith('assets/licenses/'),
    );
    for (final path in files) {
      final file = path.split('/').last;
      final stem = file.substring(0, file.lastIndexOf('.'));
      final isFont = path.startsWith('assets/licenses/fonts/');
      // Decoded leniently: one stray non-UTF-8 byte in an upstream file
      // must not break the whole licences page.
      final bytes = await rootBundle.load(path);
      final text = utf8.decode(
        bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
        allowMalformed: true,
      );
      yield LicenseEntryWithLineBreaks([
        isFont ? (_fontNames[stem] ?? stem) : (_names[stem] ?? 'PDFium: $stem'),
      ], text);
    }
  });
}

const _names = {
  'pdfium': 'PDFium',
  'pdfium-binaries': 'PDFium builds (pdfium-binaries)',
  'freetype': 'PDFium: FreeType',
  'harfbuzz': 'PDFium: HarfBuzz',
  'icu': 'PDFium: ICU',
  'libjpeg_turbo': 'PDFium: libjpeg-turbo',
  'libopenjpeg': 'PDFium: OpenJPEG',
  'libpng': 'PDFium: libpng',
  'lcms': 'PDFium: Little CMS',
  'zlib': 'PDFium: zlib',
};

const _fontNames = {
  'literata': 'Literata (font)',
  'atkinson-hyperlegible': 'Atkinson Hyperlegible (font)',
  'fluent-icons': 'Fluent UI System Icons',
};
