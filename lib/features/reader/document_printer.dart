import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../core/pdf/pdf_service.dart';
import '../../core/platform/document_source.dart';
import '../../core/storage/app_storage.dart';
import '../opening/open_document.dart';

/// Prints a document as it's shown in the reader (PLAN.md, Phase 8).
///
/// Android's print system reads the file itself. A file with a password
/// can't be read that way, and a rotated view isn't in the file, so those
/// print from a copy PDFium writes, which is deleted when printing is done.
class DocumentPrinter {
  DocumentPrinter({
    required this.pdf,
    required this.source,
    required this.workDir,
  });

  final PdfService pdf;
  final DocumentSource source;

  /// Holds the copy while it's printed. Emptied before each copy, so one
  /// left by a print the app didn't see finish doesn't stay.
  final Directory workDir;

  /// Opens the print dialog. [rotated] is true when the view is rotated.
  Future<void> print(OpenedDocument document, {required bool rotated}) async {
    final opened = document.pdf;
    if (!opened.isEncrypted && !rotated) {
      return source.printPdf(
        document.path,
        jobName: document.displayName,
        pageCount: opened.pageCount,
      );
    }
    if (await workDir.exists()) await workDir.delete(recursive: true);
    await workDir.create(recursive: true);
    final copy = File(p.join(workDir.path, 'print.pdf'));
    try {
      await pdf.writeUnlockedCopy(opened.document, copy.path);
      await source.printPdf(
        copy.path,
        jobName: document.displayName,
        pageCount: opened.pageCount,
        deleteAfter: true,
      );
    } catch (_) {
      if (await copy.exists()) await copy.delete();
      rethrow;
    }
  }
}

final documentPrinterProvider = Provider<DocumentPrinter>(
  (ref) => DocumentPrinter(
    pdf: ref.watch(pdfServiceProvider),
    source: ref.watch(documentSourceProvider),
    workDir: Directory(p.join(ref.watch(appStorageDirProvider).path, 'print')),
  ),
);
