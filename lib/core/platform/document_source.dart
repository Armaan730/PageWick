import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../storage/app_storage.dart';
import '../storage/settings_store.dart';
import 'android_document_source.dart';
import 'on_windows.dart';
import 'print_job.dart';
import 'windows_document_source.dart';

/// Everything the app needs from the operating system to find and open
/// documents, implemented once for Android and once for Windows.
/// Screens use this interface and never call platform code directly.
abstract interface class DocumentSource {
  /// Whether the app may read any file on shared storage
  /// (Android's "All files access"). On Windows, which has no such rule,
  /// whether there is a folder to look for PDFs in.
  Future<bool> hasAllFilesAccess();

  /// Opens the system screen where the user grants All files access.
  /// Completes when they come back, with the new state. On Windows, asks
  /// for a folder and adds it to the library's.
  Future<bool> requestAllFilesAccess();

  /// Top-level places to browse: internal storage first, then SD cards. On
  /// Windows, the folders the user chose.
  Future<List<StorageRoot>> storageRoots();

  /// The file the app was started with ("Open with" or Share while PageWick
  /// wasn't running). Returns it only once, so it never opens twice.
  Future<IncomingFile?> takeInitialFile();

  /// Files that arrive while the app is running.
  Stream<IncomingFile> get incomingFiles;

  /// The real path behind [file], or null when there isn't one the app can
  /// read. Null means the file has to be imported with [importCopy].
  Future<String?> resolvePath(IncomingFile file);

  /// Copies [file] into the app's own storage and returns the copy's path.
  /// Progress is reported on [importProgress].
  /// Throws [DocumentAccessException] on failure.
  Future<String> importCopy(IncomingFile file);

  Stream<ImportProgress> get importProgress;

  /// Every PDF on the device's storage, from the system's media index.
  /// Needs All files access to see files other apps created.
  Future<List<PdfFileInfo>> allPdfs();

  /// Copies the file at [path] into the device's Downloads folder as [name]
  /// and returns the name it was saved under (Android adds " (1)" when the
  /// name is taken). Works without All files access.
  /// Throws [DocumentAccessException] on failure.
  Future<String> saveToDownloads(
    String path,
    String name, {
    required String mimeType,
  });

  /// Copies the PDF at [path] into Documents/PageWick as [name] and returns
  /// the new file's real path (Android adds " (1)" when the name is taken).
  /// Works without All files access. Throws [DocumentAccessException].
  Future<String> saveToDocuments(String path, String name);

  /// Tells the system's media index that the file at [path] changed, so
  /// other apps (and [allPdfs]) see its new size and date.
  Future<void> scanFile(String path);

  /// Has the system's media index look at [paths] again after files were
  /// moved (the old paths leave it, the new ones join), and completes once
  /// it has, so [allPdfs] lists them where they are now.
  Future<void> scanFiles(List<String> paths);

  /// Lets the user choose photos with Android's photo picker (or the file
  /// picker on phones without it) and returns the paths of copies in the
  /// app's cache, in the order they were chosen. Empty when they cancel.
  /// With [fresh], copies from earlier picks are deleted first.
  /// Throws [DocumentAccessException] if a photo can't be read.
  Future<List<String>> pickImages({bool fresh = false});

  /// Lets the user choose a file with the system's file picker (Downloads,
  /// Drive, SD card …) and returns the path of a readable copy in the app's
  /// cache, or null when they cancel.
  Future<String?> pickFile({required List<String> mimeTypes});

  /// Lets the user choose a PDF with Windows' own dialog and returns where
  /// it is (not a copy, unlike [pickFile]), or null when they cancel. Not
  /// on Android, where PageWick has a folder browser of its own (`pickPdf`).
  Future<String?> choosePdf();

  /// Opens the system's print dialog for the PDF at [path], named [jobName].
  /// With [deleteAfter], the file is deleted when the print job is done with
  /// it. Throws [DocumentAccessException] if the dialog can't be shown.
  ///
  /// On Android it returns null once the dialog is up, and printing goes on
  /// without the app. Windows leaves the printing to the app: it returns the
  /// job, or null if the user changed their mind. Its dialog can print the
  /// [currentPage] alone.
  Future<PrintJob?> printPdf(
    String path, {
    required String jobName,
    required int pageCount,
    required int currentPage,
    bool deleteAfter = false,
  });

  /// Moves the files at [paths] to Android's trash: they leave every list
  /// and Android deletes them for good after 30 days. On Windows, to the
  /// Recycle Bin. Doesn't ask; the
  /// caller does. Returns the paths that went (a file Android's media index
  /// doesn't know yet can't go). Throws [DocumentAccessException] if
  /// Android refuses.
  Future<List<String>> trashFiles(List<String> paths);
}

/// A PDF somewhere on the device, as listed by [DocumentSource.allPdfs].
class PdfFileInfo {
  const PdfFileInfo({
    required this.path,
    required this.name,
    required this.sizeBytes,
    required this.modified,
    this.onlineOnly = false,
  });

  final String path;
  final String name;
  final int sizeBytes;
  final DateTime modified;

  /// Kept in the cloud and not on this PC (OneDrive on Windows). Reading any
  /// of it downloads it, so its first page isn't drawn for the lists.
  final bool onlineOnly;

  /// The same file in the same version: what a row's first page is kept by.
  @override
  bool operator ==(Object other) =>
      other is PdfFileInfo &&
      other.path == path &&
      other.sizeBytes == sizeBytes &&
      other.modified == modified;

  @override
  int get hashCode => Object.hash(path, sizeBytes, modified);
}

enum StorageKind {
  internal,
  sdCard,

  /// A folder the user chose, on Windows.
  folder,
}

class StorageRoot {
  const StorageRoot(this.path, this.kind);

  final String path;
  final StorageKind kind;
}

/// A file handed to PageWick by another app.
class IncomingFile {
  const IncomingFile({
    required this.uri,
    this.mimeType,
    this.displayName,
    this.sizeBytes,
  });

  /// A `content://` or `file://` URI, as a string.
  final String uri;
  final String? mimeType;
  final String? displayName;
  final int? sizeBytes;
}

class ImportProgress {
  const ImportProgress(this.uri, this.copiedBytes, this.totalBytes);

  final String uri;
  final int copiedBytes;

  /// -1 when the sending app didn't say how big the file is.
  final int totalBytes;

  double? get fraction => totalBytes > 0 ? copiedBytes / totalBytes : null;
}

enum DocumentAccessFailure { noSpace, notFound, permission, io }

class DocumentAccessException implements Exception {
  const DocumentAccessException(this.failure, [this.detail]);

  final DocumentAccessFailure failure;
  final String? detail;

  @override
  String toString() => 'DocumentAccessException(${failure.name}: $detail)';
}

final documentSourceProvider = Provider<DocumentSource>(
  (ref) => onWindows
      ? WindowsDocumentSource(
          settings: ref.watch(settingsStoreProvider),
          appStorage: ref.watch(appStorageDirProvider),
        )
      : AndroidDocumentSource(),
);
