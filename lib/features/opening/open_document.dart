import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:pdfrx/pdfrx.dart';

import '../../core/pdf/pdf_service.dart';
import '../../core/storage/database.dart';
import '../../core/platform/document_source.dart';
import '../../core/platform/windows_files.dart' show plainWindowsPath;
import '../../core/storage/tables.dart';
import '../../core/util/file_hash.dart';
import '../../core/util/file_problem.dart';
import '../library/library_repository.dart';
import 'obtain_path.dart';

/// What to open: a file from the folder browser, one from another app, or
/// one opened before (Recent, or reopening after the app was killed).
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

final class OpenRecent extends OpenRequest {
  const OpenRecent(this.document);
  final Document document;
}

/// Where the reader was in a document when it was last closed.
class ReadingPosition {
  const ReadingPosition({this.page = 1, this.zoomRatio, this.mode});

  static const start = ReadingPosition();

  final int page;

  /// Zoom relative to the fit (1.0 = fitted), so it survives rotating the
  /// phone. Null when never saved.
  final double? zoomRatio;
  final ScrollMode? mode;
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
  OpenedDocument({
    required this.hash,
    required this._path,
    required this._displayName,
    required this.pdf,
    this.sourceKind = SourceKind.path,
    this.position = ReadingPosition.start,
    this.password,
  });

  final String hash;
  final OpenedPdf pdf;

  String get path => _path;
  String _path;

  String get displayName => _displayName;
  String _displayName;

  /// Its file was moved while it's open, which only Windows' library can do.
  void movedTo(String path) {
    _path = path;
    _displayName = p.basename(path);
  }

  /// Opened in place, or a copy imported from another app.
  final SourceKind sourceKind;

  /// Where to start reading: the saved position, or page 1.
  final ReadingPosition position;

  /// The password the file was opened with, so saving changes to it can
  /// open it again without asking. Kept only in memory while the document
  /// is open, never saved (PLAN.md, Phase 2). Null when it has none.
  final String? password;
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
    final path = await _realPath(obtained.path);
    final displayName = switch (request) {
      OpenIncoming(:final file) => file.displayName ?? p.basename(path),
      OpenRecent(:final document) => document.displayName,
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
    String? password;
    try {
      // The last answer is the one that worked.
      opened = await pdf.open(path, () async => password = await askPassword());
    } on PdfDamaged catch (e) {
      throw OpenDocumentException(OpenFailure.damaged, e);
    }

    final Document? row;
    try {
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
      row = await library.findByHash(hash);
    } catch (_) {
      await opened.document.dispose(); // nobody will show it
      rethrow;
    }
    return OpenedDocument(
      hash: hash,
      path: path,
      displayName: displayName,
      pdf: opened,
      sourceKind: obtained.sourceKind,
      password: opened.isEncrypted ? password : null,
      position: row == null
          ? ReadingPosition.start
          : ReadingPosition(
              page: row.lastPage.clamp(1, opened.pageCount),
              zoomRatio: row.lastZoom,
              mode: row.scrollMode,
            ),
    );
  }

  Future<ObtainedFile> _obtain(OpenRequest request) async {
    switch (request) {
      case OpenPath(:final path):
        return ObtainedFile(path, SourceKind.path);
      case OpenRecent(:final document):
        return ObtainedFile(document.path, document.sourceKind);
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

  /// The same file can arrive under different paths: "Open with" often says
  /// /sdcard/…, the folder browser /storage/emulated/0/… (/sdcard is a
  /// symlink). Resolving links gives one path per file, so it is recorded
  /// once. A missing file keeps its path; the next step reports it.
  static Future<String> _realPath(String path) async {
    try {
      return plainWindowsPath(await File(path).resolveSymbolicLinks());
    } on FileSystemException {
      return path;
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
      switch (FileProblem.of(e)) {
        FileProblem.notFound => OpenFailure.notFound,
        FileProblem.noAccess => OpenFailure.permission,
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
