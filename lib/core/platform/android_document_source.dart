import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';

import 'document_source.dart';
import 'print_job.dart';

/// Talks to `FileBridge.kt` over platform channels. The channel names must
/// match the ones in FileBridge.
class AndroidDocumentSource implements DocumentSource {
  static const _methods = MethodChannel('pagewick/file_bridge');
  static const _incoming = EventChannel('pagewick/incoming_files');
  static const _progress = EventChannel('pagewick/import_progress');

  @override
  Future<bool> hasAllFilesAccess() =>
      Permission.manageExternalStorage.isGranted;

  @override
  Future<bool> requestAllFilesAccess() async =>
      (await Permission.manageExternalStorage.request()).isGranted;

  @override
  Future<List<StorageRoot>> storageRoots() async {
    // Android gives each app a private folder on every storage volume, e.g.
    // /storage/1A2B-3C4D/Android/data/com.armaan730.pagewick/files. Cutting at
    // "/Android/" leaves the volume's root, which is what we browse.
    final appDirs = await getExternalStorageDirectories() ?? const [];
    return [
      for (final dir in appDirs)
        if (dir.path.contains('/Android/'))
          StorageRoot(
            dir.path.substring(0, dir.path.indexOf('/Android/')),
            dir.path.startsWith('/storage/emulated/')
                ? StorageKind.internal
                : StorageKind.sdCard,
          ),
    ];
  }

  @override
  Future<IncomingFile?> takeInitialFile() async {
    final map = await _methods.invokeMapMethod<String, Object?>(
      'takeInitialFile',
    );
    return map == null ? null : _incomingFrom(map);
  }

  @override
  late final Stream<IncomingFile> incomingFiles = _incoming
      .receiveBroadcastStream()
      .map((event) => _incomingFrom((event as Map).cast<String, Object?>()));

  @override
  Future<String?> resolvePath(IncomingFile file) =>
      _call<String?>('resolvePath', {'uri': file.uri});

  @override
  Future<String> importCopy(IncomingFile file) async => (await _call<String>(
    'importCopy',
    {'uri': file.uri, 'displayName': file.displayName},
  ))!;

  @override
  late final Stream<ImportProgress> importProgress = _progress
      .receiveBroadcastStream()
      .map((event) {
        final map = (event as Map).cast<String, Object?>();
        return ImportProgress(
          map['uri']! as String,
          map['copied']! as int,
          map['total']! as int,
        );
      });

  @override
  Future<List<PdfFileInfo>> allPdfs() async {
    final rows = await _call<List<Object?>>('queryAllPdfs', {}) ?? const [];
    return [
      for (final row in rows.cast<Map<Object?, Object?>>())
        PdfFileInfo(
          path: row['path']! as String,
          name: row['name']! as String,
          sizeBytes: row['size']! as int,
          modified: DateTime.fromMillisecondsSinceEpoch(
            row['modified']! as int,
          ),
        ),
    ];
  }

  @override
  Future<String> saveToDownloads(
    String path,
    String name, {
    required String mimeType,
  }) async => (await _call<String>('saveToDownloads', {
    'path': path,
    'name': name,
    'mimeType': mimeType,
  }))!;

  @override
  Future<String> saveToDocuments(String path, String name) async =>
      (await _call<String>('saveToDocuments', {'path': path, 'name': name}))!;

  @override
  Future<void> scanFile(String path) async {
    await _call<Object?>('scanFile', {'path': path});
  }

  @override
  Future<void> scanFiles(List<String> paths) async {
    // Android answers once it has seen every path; if it never does, the
    // lists are read anyway rather than waiting for ever.
    await _call<Object?>('scanFiles', {
      'paths': paths,
    }).timeout(const Duration(seconds: 10), onTimeout: () => null);
  }

  @override
  Future<List<String>> pickImages({bool fresh = false}) async =>
      (await _call<List<Object?>>('pickImages', {
        'fresh': fresh,
      }))!.cast<String>();

  @override
  Future<String?> pickFile({required List<String> mimeTypes}) =>
      _call<String>('pickFile', {'mimeTypes': mimeTypes});

  @override
  Future<String?> choosePdf() =>
      throw UnsupportedError('PageWick browses the folders itself');

  @override
  Future<PrintJob?> printPdf(
    String path, {
    required String jobName,
    required int pageCount,
    required int currentPage,
    bool deleteAfter = false,
  }) async {
    await _call<void>('printPdf', {
      'path': path,
      'jobName': jobName,
      'pageCount': pageCount,
      'deleteAfter': deleteAfter,
    });
    return null;
  }

  @override
  Future<List<String>> trashFiles(List<String> paths) async =>
      (await _call<List<Object?>>('trashFiles', {
        'paths': paths,
      }))?.cast<String>() ??
      const [];

  /// Invokes a FileBridge method, turning its error codes into
  /// [DocumentAccessException].
  Future<T?> _call<T>(String method, Map<String, Object?> args) async {
    try {
      return await _methods.invokeMethod<T>(method, args);
    } on PlatformException catch (e) {
      throw DocumentAccessException(switch (e.code) {
        'no_space' => DocumentAccessFailure.noSpace,
        'not_found' => DocumentAccessFailure.notFound,
        'permission' => DocumentAccessFailure.permission,
        _ => DocumentAccessFailure.io,
      }, e.message);
    }
  }

  static IncomingFile _incomingFrom(Map<String, Object?> map) => IncomingFile(
    uri: map['uri']! as String,
    mimeType: map['mimeType'] as String?,
    displayName: map['displayName'] as String?,
    sizeBytes: map['sizeBytes'] as int?,
  );
}
