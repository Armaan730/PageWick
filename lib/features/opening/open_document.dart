import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:pdfrx/pdfrx.dart';

import '../../core/pdf/pdf_service.dart';
import '../../core/platform/document_source.dart';
import '../../core/storage/tables.dart';
import '../../core/util/file_hash.dart';
import '../library/library_repository.dart';
import 'obtain_path.dart';

/// What to open: a file from the folder browser, or one from another app.
sealed class OpenRequest {
  const OpenRequest();
}

final class OpenPath extends OpenRequest {
  const OpenPath(this.path);
  final String path;
}

final class OpenIncoming extends OpenRequest {
  const OpenIncoming(this.file);
  final IncomingFile file;
}

/// Why a file couldn't be opened. Each has its own message on screen.
enum OpenFailure { notPdf, damaged, notFound, permission, noSpace, io }

class OpenDocumentException implements Exception {
  const OpenDocumentException(this.failure, [this.detail]);

  final OpenFailure failure;
  final Object? detail;

  @override
  String toString() => 'OpenDocumentException(${failure.name}: $detail)';
}

/// A document ready for the reader.
class OpenedDocument {
  const OpenedDocument({
    required this.hash,
    required this.path,
    required this.displayName,
    required this.pdf,
  });

  final String hash;
  final String path;
  final String displayName;
  final OpenedPdf pdf;
}

/// The opening pipeline (PLAN.md, Phase 2):
/// 1. get a path (direct or imported),
/// 2. hash it, or reuse the stored hash,
/// 3. open it with PDFium (asking for a password if needed) and check for a
///    text layer,
/// 4. upsert the database row.
/// The caller then shows the reader.
///
/// Throws [OpenDocumentException], or [PasswordCancelled] when the user
/// backs out of the password dialog.
class OpenDocumentUseCase {
  OpenDocumentUseCase({
    required this.source,
    required this.pdf,
    required this.library,
    this.hashFile = sha256OfFile,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final DocumentSource source;
  final PdfService pdf;
  final LibraryRepository library;
  final Future<String> Function(String path) hashFile;
  final DateTime Function() _now;

  Future<OpenedDocument> call(
    OpenRequest request, {
    required PdfPasswordProvider askPassword,
  }) async {
    final obtained = await _obtain(request);
    final path = obtained.path;
    final displayName = switch (request) {
      OpenIncoming(:final file) => file.displayName ?? p.basename(path),
      OpenPath() => p.basename(path),
    };

    final FileStat stat;
    try {
      stat = await File(path).stat();
      if (stat.type == FileSystemEntityType.notFound) {
        throw const OpenDocumentException(OpenFailure.notFound);
      }
      if (!await looksLikePdf(path)) {
        throw const OpenDocumentException(OpenFailure.notPdf);
      }
    } on FileSystemException catch (e) {
      throw OpenDocumentException(_failureFor(e), e);
    }

    final hash = await _hashFor(path, stat);

    final OpenedPdf opened;
    try {
      opened = await pdf.open(path, askPassword);
    } on PdfDamaged catch (e) {
      throw OpenDocumentException(OpenFailure.damaged, e);
    }

    await library.recordOpened(
      hash: hash,
      path: path,
      sourceKind: obtained.sourceKind,
      displayName: displayName,
      sizeBytes: stat.size,
      mtime: stat.modified,
      pageCount: opened.pageCount,
      hasTextLayer: opened.hasTextLayer,
      isEncrypted: opened.isEncrypted,
      openedAt: _now(),
    );
    return OpenedDocument(
      hash: hash,
      path: path,
      displayName: displayName,
      pdf: opened,
    );
  }

  Future<ObtainedFile> _obtain(OpenRequest request) async {
    switch (request) {
      case OpenPath(:final path):
        return ObtainedFile(path, SourceKind.path);
      case OpenIncoming(:final file):
        try {
          return await obtainPath(file, source);
        } on DocumentAccessException catch (e) {
          throw OpenDocumentException(switch (e.failure) {
            DocumentAccessFailure.noSpace => OpenFailure.noSpace,
            DocumentAccessFailure.notFound => OpenFailure.notFound,
            DocumentAccessFailure.permission => OpenFailure.permission,
            DocumentAccessFailure.io => OpenFailure.io,
          }, e);
        }
    }
  }

  /// Hashing a big file takes a while, so reuse the stored hash when the
  /// file at this path still has the same size and modified time.
  Future<String> _hashFor(String path, FileStat stat) async {
    final known = await library.findByPath(path);
    // drift stores DateTimes in whole seconds, so compare at that precision.
    int seconds(DateTime t) => t.millisecondsSinceEpoch ~/ 1000;
    if (known != null &&
        known.sizeBytes == stat.size &&
        seconds(known.mtime) == seconds(stat.modified)) {
      return known.hash;
    }
    return hashFile(path);
  }

  static OpenFailure _failureFor(FileSystemException e) =>
      switch (e.osError?.errorCode) {
        2 => OpenFailure.notFound, // ENOENT
        13 => OpenFailure.permission, // EACCES
        _ => OpenFailure.io,
      };
}

final openDocumentProvider = Provider<OpenDocumentUseCase>(
  (ref) => OpenDocumentUseCase(
    source: ref.watch(documentSourceProvider),
    pdf: ref.watch(pdfServiceProvider),
    library: ref.watch(libraryRepositoryProvider),
  ),
);
