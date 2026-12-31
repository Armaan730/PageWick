import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../core/pdf/pdf_service.dart';
import '../../core/platform/document_source.dart';
import '../../core/platform/print_job.dart';
import '../../core/storage/app_storage.dart';
import '../opening/open_document.dart';

/// Prints a document as it's shown in the reader (PLAN.md, Phase 8).
///
/// Android's print system reads the file itself, and on Windows PageWick
/// draws its pages for the printer. A file with a password can't be read that
/// way, and a rotated view isn't in the file, so those print from a copy
/// PDFium writes, which is deleted when printing is done.
class DocumentPrinter {
  DocumentPrinter({
    required this.pdf,
    required this.source,
    required this.workDir,
  });

  final PdfService pdf;
  final DocumentSource source;

  /// Holds the copies while they're printed. Each print job gets its own
  /// file, which is deleted when the job is done with it, so a second job
  /// can't overwrite or delete a first one still being read.
  final Directory workDir;

  /// A copy older than this was left by a print the app never saw finish
  /// (the app was killed), and is deleted.
  static const staleAfter = Duration(hours: 1);

  /// Opens the print dialog. [quarterTurns] is how far the view is turned
  /// clockwise, so the pages print as they're shown. Returns the job if
  /// PageWick prints it itself ([DocumentSource.printPdf]).
  Future<PrintJob?> print(
    OpenedDocument document, {
    required int quarterTurns,
    int currentPage = 1,
  }) async {
    final opened = document.pdf;
    if (!opened.isEncrypted && quarterTurns % 4 == 0) {
      return source.printPdf(
        document.path,
        jobName: document.displayName,
        pageCount: opened.pageCount,
        currentPage: currentPage,
      );
    }
    await workDir.create(recursive: true);
    await _deleteStaleCopies();
    final copy = File(
      p.join(
        workDir.path,
        'print-${DateTime.now().microsecondsSinceEpoch}.pdf',
      ),
    );
    try {
      await pdf.writeUnlockedCopy(
        document.path,
        copy.path,
        password: document.password,
        quarterTurns: quarterTurns,
      );
      return await source.printPdf(
        copy.path,
        jobName: document.displayName,
        pageCount: opened.pageCount,
        currentPage: currentPage,
        deleteAfter: true,
      );
    } catch (_) {
      if (await copy.exists()) await copy.delete();
      rethrow;
    }
  }

  Future<void> _deleteStaleCopies() async {
    final now = DateTime.now();
    await for (final entry in workDir.list()) {
      if (entry is! File) continue;
      final modified = (await entry.stat()).modified;
      if (now.difference(modified) > staleAfter) {
        try {
          await entry.delete();
        } on FileSystemException {
          // Already gone.
        }
      }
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
