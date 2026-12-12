import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:pdfrx/pdfrx.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/pdf/pdf_service.dart';
import '../../core/platform/document_source.dart';
import '../../core/storage/app_storage.dart';

/// "field-guide-120 - page 12.png" for page 12 of "field-guide-120.pdf".
String pageImageName(String displayName, int page) {
  final base = displayName.toLowerCase().endsWith('.pdf')
      ? displayName.substring(0, displayName.length - 4)
      : displayName;
  return '$base - page $page.png';
}

/// Saves a page as a PNG in Downloads (PLAN.md, Phase 8).
class PageImageSaver {
  PageImageSaver({
    required this.pdf,
    required this.source,
    required this.workDir,
  });

  final PdfService pdf;
  final DocumentSource source;

  /// Where the PNG is written before Android copies it into Downloads.
  final Directory workDir;

  /// Renders page [page] and saves it. Returns the name it was saved under
  /// (Android may add a number if the name is taken), or null if the page
  /// couldn't be rendered. Throws if Downloads refuses the file.
  Future<String?> save(
    PdfDocument document, {
    required String displayName,
    required int page,
  }) async {
    final png = await pdf.renderPagePng(document, page);
    if (png == null) return null;
    await workDir.create(recursive: true);
    final file = File(p.join(workDir.path, 'page.png'));
    try {
      await file.writeAsBytes(png, flush: true);
      return await source.saveToDownloads(
        file.path,
        pageImageName(displayName, page),
        mimeType: 'image/png',
      );
    } finally {
      if (await file.exists()) await file.delete();
    }
  }
}

final pageImageSaverProvider = Provider<PageImageSaver>(
  (ref) => PageImageSaver(
    pdf: ref.watch(pdfServiceProvider),
    source: ref.watch(documentSourceProvider),
    workDir: Directory(p.join(ref.watch(appStorageDirProvider).path, 'export')),
  ),
);

/// Hands the PDF itself to Android's share sheet, under its own name.
Future<void> sharePdf({required String path, required String displayName}) =>
    SharePlus.instance.share(
      ShareParams(
        files: [XFile(path, mimeType: 'application/pdf')],
        fileNameOverrides: [displayName],
      ),
    );

/// Hands several PDFs to Android's share sheet at once, each under its own
/// name.
Future<void> sharePdfs(List<({String path, String name})> files) =>
    SharePlus.instance.share(
      ShareParams(
        files: [
          for (final file in files)
            XFile(file.path, mimeType: 'application/pdf'),
        ],
        fileNameOverrides: [for (final file in files) file.name],
      ),
    );
