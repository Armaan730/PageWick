import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdfrx/pdfrx.dart';

/// A PDF opened by [PdfService], plus what was learned while opening it.
class OpenedPdf {
  const OpenedPdf(
    this.document, {
    required this.pageCount,
    required this.isEncrypted,
    required this.hasTextLayer,
  });

  /// The one shared document for this file (PLAN.md, design rule 3).
  /// Whoever ends up holding it must call `dispose()`.
  final PdfDocument document;
  final int pageCount;
  final bool isEncrypted;

  /// False for scanned PDFs with no text to search or copy (OCR, Phase 12).
  final bool hasTextLayer;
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

/// Wraps pdfrx for everything except the viewer widget
/// (PLAN.md, design rule 4). Screens use this, not pdfrx directly.
abstract interface class PdfService {
  /// Opens [path]. [askPassword] is called for encrypted files, again after
  /// each wrong password, until it returns null.
  /// Throws [PasswordCancelled] or [PdfDamaged].
  Future<OpenedPdf> open(String path, PdfPasswordProvider askPassword);
}

class PdfrxPdfService implements PdfService {
  /// How many leading pages to sample when checking for a text layer.
  static const textSamplePages = 3;

  @override
  Future<OpenedPdf> open(String path, PdfPasswordProvider askPassword) async {
    final PdfDocument document;
    try {
      document = await PdfDocument.openFile(
        path,
        passwordProvider: askPassword,
        firstAttemptByEmptyPassword: true,
      );
    } on PdfPasswordException {
      throw const PasswordCancelled();
    } on PdfException catch (e) {
      throw PdfDamaged(e.message);
    }
    return OpenedPdf(
      document,
      pageCount: document.pages.length,
      isEncrypted: document.isEncrypted,
      hasTextLayer: await _hasTextLayer(document),
    );
  }

  Future<bool> _hasTextLayer(PdfDocument document) async {
    final count = math.min(textSamplePages, document.pages.length);
    for (var i = 0; i < count; i++) {
      final text = await document.pages[i].loadSearchText(ensureLoaded: true);
      if (text != null && text.trim().isNotEmpty) return true;
    }
    return false;
  }
}

final pdfServiceProvider = Provider<PdfService>((ref) => PdfrxPdfService());
