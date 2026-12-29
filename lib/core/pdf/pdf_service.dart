import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdfrx/pdfrx.dart';

import 'annotation_writer.dart';
import 'form_filler.dart';
import 'image_shrinker.dart';
import 'page_arranger.dart';
import 'stamp_writer.dart';
import 'text_layer_writer.dart';

export 'annotation_writer.dart' show AnnotatingNotAllowed, PdfMark, PdfMarkKind;
export 'form_filler.dart'
    show
        FillingNotAllowed,
        PdfCheckEntry,
        PdfChoiceEntry,
        PdfFieldEntry,
        PdfFieldKind,
        PdfFieldLook,
        PdfForm,
        PdfFormKind,
        PdfFormWidget,
        PdfTextEntry;
export 'image_shrinker.dart'
    show PdfShrinker, ShrinkCancelled, ShrinkLevel, ShrinkSample;
export 'stamp_writer.dart'
    show PdfInkStamp, PdfPictureStamp, PdfStamp, PdfTextStamp;
export 'text_layer_writer.dart'
    show ChangingNotAllowed, TextLayerPage, TextLayerWord, latinText;

/// How wide the small pictures of first pages are, in pixels: sharp on the
/// largest cards that show them, on a phone with three pixels to a dp.
const thumbnailWidth = 360;

/// A PDF opened by [PdfService], plus what was learned while opening it.
class OpenedPdf {
  const OpenedPdf(
    this.document, {
    required this.pageCount,
    required this.isEncrypted,
    required this.hasTextLayer,
    this.allowsPrinting = true,
    this.allowsCopying = true,
    this.allowsChanging = true,
  });

  /// The one shared document for this file (PLAN.md, design rule 3).
  /// Whoever ends up holding it must call `dispose()`.
  final PdfDocument document;
  final int pageCount;
  final bool isEncrypted;

  /// False for scanned PDFs with no text to search or copy (OCR, Phase 12).
  final bool hasTextLayer;

  /// False when the PDF's author turned printing off (its permission flags).
  final bool allowsPrinting;

  /// False when the PDF's author turned copying text off. Copy, Share text
  /// and the text kept with a highlight all follow it.
  final bool allowsCopying;

  /// The PDF's author lets its pages be changed (always, without a
  /// password).
  final bool allowsChanging;
}

/// The user closed the password dialog without opening the file.
class PasswordCancelled implements Exception {
  const PasswordCancelled();
}

/// The file starts like a PDF but PDFium can't read it (damaged, truncated).
class PdfDamaged implements Exception {
  const PdfDamaged(this.detail);
  final String detail;

  @override
  String toString() => 'PdfDamaged($detail)';
}

/// One page of a PDF made from pictures: a JPEG that fills the whole page.
class JpegPage {
  const JpegPage(this.jpeg, {required this.width, required this.height});

  final Uint8List jpeg;

  /// The page's size in points, 72 to the inch.
  final double width;
  final double height;
}

/// One page of a rearranged PDF: page [source] (1-based) of the original,
/// turned [quarterTurns] more quarter turns clockwise.
@immutable
class ArrangedPage {
  const ArrangedPage(this.source, {this.quarterTurns = 0});

  final int source;
  final int quarterTurns;

  @override
  bool operator ==(Object other) =>
      other is ArrangedPage &&
      other.source == source &&
      other.quarterTurns == quarterTurns;

  @override
  int get hashCode => Object.hash(source, quarterTurns);

  @override
  String toString() => 'ArrangedPage($source, turns: $quarterTurns)';
}

/// Wraps pdfrx for everything except the viewer widget
/// (PLAN.md, design rule 4). Screens use this, not pdfrx directly.
abstract interface class PdfService {
  /// Opens [path]. [askPassword] is called for encrypted files, again after
  /// each wrong password, until it returns null.
  /// Throws [PasswordCancelled] or [PdfDamaged].
  Future<OpenedPdf> open(String path, PdfPasswordProvider askPassword);

  /// A small PNG of page 1, [width] pixels wide, rendered at low priority so
  /// it never delays the page being read (PLAN.md, rule 3). Null when the
  /// page can't be rendered.
  Future<Uint8List?> renderThumbnailPng(PdfDocument document, {int width});

  /// Page [pageNumber] (1-based) as a PNG at [dpi], on white, its longest
  /// side capped at [maxSide] pixels so a poster-sized page can't run out of
  /// memory. Null when the page can't be rendered. [background] work (text
  /// recognition) waits for the pages being read (PLAN.md, rule 3).
  Future<Uint8List?> renderPagePng(
    PdfDocument document,
    int pageNumber, {
    double dpi,
    int maxSide,
    bool background,
  });

  /// Whether page [pageNumber] (1-based) has text of its own: false for a
  /// page that is only a picture, like a scan.
  Future<bool> pageHasText(PdfDocument document, int pageNumber);

  /// Writes the PDF at [source] to [path] without its password, every page
  /// turned [quarterTurns] clockwise, for printing. Opens a document of its
  /// own: saving through pdfrx rewrites the document it saves, so the
  /// reader's must never be used (docs/gotchas.md). Streams, so a large
  /// file isn't held in memory.
  Future<void> writeUnlockedCopy(
    String source,
    String path, {
    String? password,
    int quarterTurns = 0,
  });

  /// Writes a new PDF to [path] with [pageCount] pages, asking [pageAt] for
  /// each one in turn (0-based), so only one page's picture is in memory at
  /// a time. Throws whatever [pageAt] throws, or [PdfException].
  Future<void> writeJpegPdf(
    String path, {
    required int pageCount,
    required Future<JpegPage> Function(int index) pageAt,
  });

  /// Writes the PDF at [sourcePath] to [path] with its pages as [pages]
  /// says: reordered, left out, repeated or turned. Opens its own copy of
  /// the file, with [password] when it has one, so a document open in the
  /// reader isn't changed. A password-protected file stays protected.
  /// Throws [PasswordCancelled], [PdfDamaged], [FileSystemException] or
  /// [PdfException].
  Future<void> writeArranged(
    String sourcePath,
    String path,
    List<ArrangedPage> pages, {
    String? password,
  });

  /// Writes one PDF to [path] with all the pages of each of [sources], in
  /// order. The result has no password. Throws as [writeArranged] does.
  Future<void> writeCombined(String path, List<PdfSource> sources);

  /// Writes the PDF at [sourcePath] to [path] with [marks] added as PDF
  /// annotations, which other apps show too. A password-protected file
  /// stays protected. Throws [AnnotatingNotAllowed] when the PDF's author
  /// turned annotating off, and otherwise as [writeArranged] does.
  Future<void> writeAnnotated(
    String sourcePath,
    String path,
    List<PdfMark> marks, {
    String? password,
  });

  /// Writes the PDF at [sourcePath] to [path] with [pages]' words laid over
  /// them as invisible text, so other apps can search and copy them. A
  /// password-protected file stays protected. Throws [ChangingNotAllowed]
  /// when the PDF's author turned changes off, and otherwise as
  /// [writeArranged] does.
  Future<void> writeTextLayer(
    String sourcePath,
    String path,
    List<TextLayerPage> pages, {
    String? password,
  });

  /// Writes the PDF at [sourcePath] to [path] with [stamps] (signatures,
  /// dates) drawn on its pages, as part of them. A password-protected file
  /// stays protected. Throws [ChangingNotAllowed] when the PDF's author
  /// turned changes off, and otherwise as [writeArranged] does.
  Future<void> writeStamped(
    String sourcePath,
    String path,
    List<PdfStamp> stamps, {
    String? password,
  });

  /// Starts making the PDF at [path] smaller, with working files called
  /// [workPath] and something after it. Whoever gets it must dispose it. What
  /// it writes has no password. Throws [ChangingNotAllowed] when the PDF's
  /// author turned anything off, and otherwise as [writeArranged] does.
  Future<PdfShrinker> openShrinker(
    String path, {
    required String workPath,
    String? password,
  });

  /// Whether the PDF at [path] has been signed with a certificate: a changed
  /// copy loses that. Throws as [writeArranged] does.
  Future<bool> hasDigitalSignature(String path, {String? password});

  /// The form of the PDF at [path], looking only at pages [first] to [last]
  /// (all by default), so a long document can be read a few pages at a
  /// time. Throws as [writeArranged] does.
  Future<PdfForm> readForm(
    String path, {
    String? password,
    int first = 1,
    int? last,
  });

  /// Writes the PDF at [sourcePath] to [path] with [entries] filled into its
  /// form, [looks] given to its boxes and [stamps] drawn on its pages. The fields stay fields. A
  /// password-protected file stays protected. Throws [FillingNotAllowed]
  /// when the PDF's author turned filling in off, and otherwise as
  /// [writeArranged] does.
  Future<void> writeFilled(
    String sourcePath,
    String path,
    List<PdfFieldEntry> entries, {
    List<PdfFieldLook> looks = const [],
    List<PdfStamp> stamps = const [],
    String? password,
  });
}

/// A PDF to read pages from, with its password when it has one.
@immutable
class PdfSource {
  const PdfSource(this.path, {this.password});

  final String path;
  final String? password;

  @override
  bool operator ==(Object other) =>
      other is PdfSource && other.path == path && other.password == password;

  @override
  int get hashCode => Object.hash(path, password);
}

class PdfrxPdfService implements PdfService {
  /// The pages (0-based) checked for text: the first three, then six more
  /// spread through the document, so a book that opens with a scanned cover
  /// and title pages still counts as searchable. At most nine pages; the
  /// check stops at the first one with text, which for most PDFs is page 1.
  static List<int> textSamplePages(int pageCount) {
    final pages = <int>{
      for (var i = 0; i < math.min(3, pageCount); i++) i,
      for (var k = 1; k <= 6 && pageCount > 0; k++)
        ((pageCount - 1) * k / 6).round(),
    };
    return pages.toList()..sort();
  }

  @override
  Future<OpenedPdf> open(String path, PdfPasswordProvider askPassword) async {
    final PdfDocument document;
    try {
      document = Platform.isWindows
          // Windows doesn't let a file that PDFium has open be saved over,
          // moved or deleted, so there it reads the whole file first.
          ? await PdfDocument.openData(
              await File(path).readAsBytes(),
              // As openFile names it.
              sourceName: 'file%$path',
              passwordProvider: askPassword,
              firstAttemptByEmptyPassword: true,
            )
          : await PdfDocument.openFile(
              path,
              passwordProvider: askPassword,
              firstAttemptByEmptyPassword: true,
            );
    } on PdfPasswordException {
      throw const PasswordCancelled();
    } on PdfException catch (e) {
      throw PdfDamaged(e.message);
    }
    final bool hasTextLayer;
    try {
      if (document.pages.isEmpty) throw const PdfDamaged('It has no pages');
      hasTextLayer = await _hasTextLayer(document);
    } catch (_) {
      await document.dispose(); // nobody will show it
      rethrow;
    }
    return OpenedPdf(
      document,
      pageCount: document.pages.length,
      isEncrypted: document.isEncrypted,
      hasTextLayer: hasTextLayer,
      allowsPrinting: allowsPrinting(document.permissions),
      allowsCopying: allowsCopying(document.permissions),
      allowsChanging: allowsChanging(document.permissions),
    );
  }

  /// Bit 3 of the permission flags (PDF 32000-1, table 22). pdfrx's own
  /// `allowsPrinting` reads bit 5, which is the copy bit (docs/gotchas.md).
  /// Unencrypted files have no flags, and opening with the owner password
  /// sets them all.
  static bool allowsPrinting(PdfPermissions? permissions) =>
      permissions == null || permissions.permissions & 4 != 0;

  /// Bit 5 of the permission flags (PDF 32000-1, table 22): copying text.
  /// pdfrx's own `allowsCopying` reads bit 3, the printing bit
  /// (docs/gotchas.md), and its text selection uses it.
  static bool allowsCopying(PdfPermissions? permissions) =>
      permissions == null || permissions.permissions & 16 != 0;

  /// Bit 4 of the permission flags (PDF 32000-1, table 22): changing the
  /// pages themselves.
  static bool allowsChanging(PdfPermissions? permissions) =>
      permissions == null || permissions.permissions & 8 != 0;

  @override
  Future<void> writeUnlockedCopy(
    String source,
    String path, {
    String? password,
    int quarterTurns = 0,
  }) async {
    final PdfDocument document;
    // pdfrx asks again after a wrong password until it gets null.
    var offered = false;
    try {
      document = await PdfDocument.openFile(
        source,
        passwordProvider: () {
          if (offered) return null;
          offered = true;
          return password;
        },
        firstAttemptByEmptyPassword: password == null,
      );
    } on PdfPasswordException {
      throw const PasswordCancelled();
    }
    try {
      final turns = quarterTurns % 4;
      if (turns != 0) {
        final turn = PdfPageRotation.values[turns];
        document.pages = [
          for (final page in document.pages) page.rotatedBy(turn),
        ];
      }
      await _saveTo(document, path, removeSecurity: true);
    } finally {
      await document.dispose();
    }
  }

  @override
  Future<void> writeJpegPdf(
    String path, {
    required int pageCount,
    required Future<JpegPage> Function(int index) pageAt,
  }) async {
    // Source names only need to be unique while the documents are open.
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final document = await PdfDocument.createNew(sourceName: 'new-$stamp');
    try {
      for (var i = 0; i < pageCount; i++) {
        final page = await pageAt(i);
        final single = await PdfDocument.createFromJpegData(
          page.jpeg,
          width: page.width,
          height: page.height,
          sourceName: 'new-$stamp-$i',
        );
        try {
          document.pages = [...document.pages, single.pages.first];
          // Copies the page in, so the one-page document can go.
          await document.assemble();
        } finally {
          await single.dispose();
        }
      }
      await _saveTo(document, path);
    } finally {
      await document.dispose();
    }
  }

  @override
  Future<void> writeArranged(
    String sourcePath,
    String path,
    List<ArrangedPage> pages, {
    String? password,
  }) => arrangePdfPages(
    sourcePath: sourcePath,
    outPath: path,
    sources: [for (final page in pages) page.source],
    turns: [for (final page in pages) page.quarterTurns],
    password: password,
  );

  @override
  Future<void> writeAnnotated(
    String sourcePath,
    String path,
    List<PdfMark> marks, {
    String? password,
  }) => writeAnnotatedPdf(
    sourcePath: sourcePath,
    outPath: path,
    marks: marks,
    password: password,
  );

  @override
  Future<void> writeTextLayer(
    String sourcePath,
    String path,
    List<TextLayerPage> pages, {
    String? password,
  }) => writeTextLayerPdf(
    sourcePath: sourcePath,
    outPath: path,
    pages: pages,
    password: password,
  );

  @override
  Future<void> writeStamped(
    String sourcePath,
    String path,
    List<PdfStamp> stamps, {
    String? password,
  }) => writeStampedPdf(
    sourcePath: sourcePath,
    outPath: path,
    stamps: stamps,
    password: password,
  );

  @override
  Future<PdfShrinker> openShrinker(
    String path, {
    required String workPath,
    String? password,
  }) => openPdfShrinker(path, workPath: workPath, password: password);

  @override
  Future<bool> hasDigitalSignature(String path, {String? password}) =>
      pdfHasDigitalSignature(path, password: password);

  @override
  Future<PdfForm> readForm(
    String path, {
    String? password,
    int first = 1,
    int? last,
  }) => readPdfForm(path, password: password, first: first, last: last);

  @override
  Future<void> writeFilled(
    String sourcePath,
    String path,
    List<PdfFieldEntry> entries, {
    List<PdfFieldLook> looks = const [],
    List<PdfStamp> stamps = const [],
    String? password,
  }) => writeFilledPdf(
    sourcePath: sourcePath,
    outPath: path,
    entries: entries,
    looks: looks,
    stamps: stamps,
    password: password,
  );

  @override
  Future<void> writeCombined(String path, List<PdfSource> sources) =>
      combinePdfs(
        outPath: path,
        sources: [
          for (final source in sources)
            (path: source.path, password: source.password),
        ],
      );

  static Future<void> _saveTo(
    PdfDocument document,
    String path, {
    bool removeSecurity = false,
  }) async {
    final file = await File(path).open(mode: FileMode.write);
    try {
      await document.saveTo((buffer, position) async {
        await file.setPosition(position);
        await file.writeFrom(buffer);
        return buffer.length;
      }, removeSecurity: removeSecurity);
    } finally {
      await file.close();
    }
  }

  @override
  Future<Uint8List?> renderThumbnailPng(
    PdfDocument document, {
    int width = thumbnailWidth,
  }) async {
    if (document.pages.isEmpty) return null;
    final page = document.pages.first;
    final height = (width * page.height / page.width).round();
    return _renderPng(
      page,
      width.toDouble(),
      height.toDouble(),
      PdfPageRenderPriority.low,
    );
  }

  @override
  Future<Uint8List?> renderPagePng(
    PdfDocument document,
    int pageNumber, {
    double dpi = 200,
    int maxSide = 4000,
    bool background = false,
  }) async {
    if (pageNumber < 1 || pageNumber > document.pages.length) return null;
    final page = document.pages[pageNumber - 1];
    // Page sizes are in points, 72 to the inch.
    var scale = dpi / 72;
    final longest = math.max(page.width, page.height) * scale;
    if (longest > maxSide) scale *= maxSide / longest;
    return _renderPng(
      page,
      (page.width * scale).roundToDouble(),
      (page.height * scale).roundToDouble(),
      // Else someone tapped and is waiting for it.
      background ? PdfPageRenderPriority.low : PdfPageRenderPriority.high,
    );
  }

  Future<Uint8List?> _renderPng(
    PdfPage page,
    double width,
    double height,
    PdfPageRenderPriority priority,
  ) async {
    final rendered = await page.render(
      fullWidth: width,
      fullHeight: height,
      backgroundColor: 0xffffffff,
      priority: priority,
    );
    if (rendered == null) return null;
    try {
      final image = await rendered.createImage();
      try {
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        return png?.buffer.asUint8List();
      } finally {
        image.dispose();
      }
    } finally {
      rendered.dispose();
    }
  }

  @override
  Future<bool> pageHasText(PdfDocument document, int pageNumber) async {
    final text = await document.pages[pageNumber - 1].loadSearchText(
      ensureLoaded: true,
    );
    return text != null && text.trim().isNotEmpty;
  }

  Future<bool> _hasTextLayer(PdfDocument document) async {
    for (final i in textSamplePages(document.pages.length)) {
      if (await pageHasText(document, i + 1)) return true;
    }
    return false;
  }
}

final pdfServiceProvider = Provider<PdfService>((ref) => PdfrxPdfService());
