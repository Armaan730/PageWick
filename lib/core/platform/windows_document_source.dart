import 'dart:async';
import 'dart:io';

import 'package:file_selector_platform_interface/file_selector_platform_interface.dart';
import 'package:file_selector_windows/file_selector_windows.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../storage/settings_store.dart';
import '../util/file_problem.dart';
import 'document_source.dart';
import 'print_job.dart';
import 'windows_files.dart';
import 'windows_printer.dart';

/// Windows: plain paths, no permission to ask for. PDFs are looked for in
/// the folders the user chose, and in Documents\PageWick, where new PDFs go.
class WindowsDocumentSource implements DocumentSource {
  WindowsDocumentSource({
    required this.settings,
    required Directory appStorage,
    FileSelectorPlatform? dialogs,
    Future<Directory> Function()? documents,
    Future<Directory?> Function()? downloads,
  }) : _picked = Directory(p.join(appStorage.path, 'picked')),
       _dialogs = dialogs ?? FileSelectorWindows(),
       _documents = documents ?? getApplicationDocumentsDirectory,
       _downloads = downloads ?? getDownloadsDirectory;

  final SettingsStore settings;

  /// Copies of the files chosen with [pickFile] and [pickImages], which are
  /// deleted after use (`leftovers.dart` clears what's left).
  final Directory _picked;
  final FileSelectorPlatform _dialogs;
  final Future<Directory> Function() _documents;
  final Future<Directory?> Function() _downloads;

  /// The files PageWick was started with, set by `main()`.
  static List<String> startFiles = const [];

  // Tests have no window to answer.
  static const _files = OptionalMethodChannel('pagewick/files');

  /// Whether there is a folder to look for PDFs in.
  @override
  Future<bool> hasAllFilesAccess() async => (await storageRoots()).isNotEmpty;

  /// Asks for a folder and adds it to the library's.
  @override
  Future<bool> requestAllFilesAccess() async {
    final chosen = await _dialogs.getDirectoryPathWithOptions(
      const FileDialogOptions(),
    );
    if (chosen != null) {
      final folder = await _realPath(chosen);
      await settings.setLibraryFolders(
        withLibraryFolder(settings.libraryFolders, folder),
      );
    }
    return hasAllFilesAccess();
  }

  @override
  Future<List<StorageRoot>> storageRoots() async {
    final chosen = settings.libraryFolders;
    final own = await _ownFolder();
    return [
      for (final folder in chosen)
        if (await Directory(folder).exists())
          StorageRoot(folder, StorageKind.folder),
      if (!chosen.any((c) => p.equals(c, own.path) || p.isWithin(c, own.path)))
        if (await own.exists()) StorageRoot(own.path, StorageKind.folder),
    ];
  }

  Future<Directory> _ownFolder() async =>
      Directory(p.join((await _documents()).path, 'PageWick'));

  @override
  Future<IncomingFile?> takeInitialFile() async {
    if (startFiles.isEmpty) return null;
    final path = startFiles.first;
    startFiles = startFiles.sublist(1);
    return _fileAt(path);
  }

  static IncomingFile _fileAt(String path) => IncomingFile(
    uri: Uri.file(p.absolute(path)).toString(),
    displayName: p.basename(path),
  );

  /// Windows starts PageWick again for each PDF opened with it, and that one
  /// hands its PDF to the window that's already there (`single_instance.cpp`).
  @override
  Stream<IncomingFile> get incomingFiles => _incoming.stream;
  late final _incoming = StreamController<IncomingFile>(onListen: _listen);

  Future<void> _listen() async {
    void add(List<Object?>? paths) =>
        paths?.cast<String>().map(_fileAt).forEach(_incoming.add);
    _files.setMethodCallHandler((call) async => add(call.arguments as List));
    // Any others PageWick was started with, then those that came since.
    add(startFiles);
    startFiles = const [];
    add(await _files.invokeListMethod<Object?>('ready'));
  }

  @override
  Future<String?> resolvePath(IncomingFile file) async =>
      Uri.parse(file.uri).toFilePath();

  /// Never needed: every file has a path.
  @override
  Future<String> importCopy(IncomingFile file) =>
      throw const DocumentAccessException(DocumentAccessFailure.io);

  @override
  Stream<ImportProgress> get importProgress => const Stream.empty();

  @override
  Future<List<PdfFileInfo>> allPdfs() async =>
      findPdfs([for (final root in await storageRoots()) root.path]);

  @override
  Future<String> saveToDownloads(
    String path,
    String name, {
    required String mimeType,
  }) async {
    final folder = await _downloads() ?? await _documents();
    return p.basename(await _copyInto(folder, path, name));
  }

  @override
  Future<String> saveToDocuments(String path, String name) async =>
      _copyInto(await _ownFolder(), path, name);

  /// Copies the file at [path] into [folder] as [name], or "name (1)" when
  /// that's taken.
  Future<String> _copyInto(Directory folder, String path, String name) async {
    // A name from a title can have letters Windows doesn't allow; after a
    // ":" it would even write into a hidden part of another file.
    final safe = name.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1F]'), ' ').trim();
    try {
      await folder.create(recursive: true);
      final stem = p.basenameWithoutExtension(safe);
      final ending = p.extension(safe);
      var target = File(p.join(folder.path, safe));
      // Made first, and only if there is none, so that two saves at once
      // can't take the same name.
      for (var n = 1; ; n++) {
        try {
          await target.create(exclusive: true);
          break;
        } on PathExistsException {
          target = File(p.join(folder.path, '$stem ($n)$ending'));
        }
      }
      try {
        await File(path).copy(target.path);
      } catch (_) {
        await target.delete();
        rethrow;
      }
      return await _realPath(target.path);
    } on FileSystemException catch (e) {
      throw DocumentAccessException(_failureOf(e), '$e');
    }
  }

  /// Windows has no list of its own to keep up to date.
  @override
  Future<void> scanFile(String path) async {}

  @override
  Future<void> scanFiles(List<String> paths) async {}

  @override
  Future<List<String>> pickImages({bool fresh = false}) async {
    final chosen = await _dialogs.openFiles(
      acceptedTypeGroups: const [
        XTypeGroup(extensions: ['jpg', 'jpeg', 'png', 'webp', 'bmp', 'gif']),
      ],
    );
    return _copies([for (final file in chosen) file.path]);
  }

  @override
  Future<String?> pickFile({required List<String> mimeTypes}) async {
    final chosen = await _dialogs.openFile(
      acceptedTypeGroups: [
        XTypeGroup(
          extensions: [mimeTypes.contains('application/pdf') ? 'pdf' : 'zip'],
        ),
      ],
    );
    return chosen == null ? null : (await _copies([chosen.path])).single;
  }

  @override
  Future<String?> choosePdf() async {
    final chosen = await _dialogs.openFile(
      acceptedTypeGroups: const [
        XTypeGroup(extensions: ['pdf']),
      ],
    );
    return chosen == null ? null : _realPath(chosen.path);
  }

  static int _picks = 0;

  /// Copies of [paths]: whoever asked for them deletes them after use.
  Future<List<String>> _copies(List<String> paths) async {
    if (paths.isEmpty) return const [];
    // A folder of its own for each pick, so the names stay as they are.
    final folder = Directory(
      p.join(
        _picked.path,
        '${DateTime.now().microsecondsSinceEpoch}-${_picks++}',
      ),
    );
    try {
      await folder.create(recursive: true);
      return [
        for (final (i, path) in paths.indexed)
          (await File(path).copy(
            // Pictures chosen from a search can share a name.
            p.join(
              folder.path,
              paths.length == 1 ? p.basename(path) : '$i-${p.basename(path)}',
            ),
          )).path,
      ];
    } on FileSystemException catch (e) {
      throw DocumentAccessException(_failureOf(e), '$e');
    }
  }

  @override
  Future<PrintJob?> printPdf(
    String path, {
    required String jobName,
    required int pageCount,
    required int currentPage,
    bool deleteAfter = false,
  }) async {
    final PrintJob? job;
    try {
      job = await startWindowsPrint(
        path,
        jobName: jobName,
        currentPage: currentPage,
      );
    } on PlatformException catch (e) {
      throw DocumentAccessException(DocumentAccessFailure.io, '$e');
    }
    if (deleteAfter) {
      Future<void> delete() async {
        try {
          await File(path).delete();
        } on FileSystemException {
          // `DocumentPrinter` clears what's left.
        }
      }

      if (job == null) {
        await delete();
      } else {
        unawaited(job.done.then((_) => delete(), onError: (_) => delete()));
      }
    }
    return job;
  }

  /// To the Recycle Bin.
  @override
  Future<List<String>> trashFiles(List<String> paths) async => [
    for (final path in paths)
      if (await moveToRecycleBin(path)) path,
  ];

  /// [path] with its links followed and written as Windows has it, as the
  /// library keeps it (`OpenDocumentUseCase`).
  static Future<String> _realPath(String path) async {
    try {
      return plainWindowsPath(await Directory(path).resolveSymbolicLinks());
    } on FileSystemException {
      return path;
    }
  }

  static DocumentAccessFailure _failureOf(FileSystemException e) =>
      switch (FileProblem.of(e)) {
        FileProblem.notFound => DocumentAccessFailure.notFound,
        FileProblem.noAccess => DocumentAccessFailure.permission,
        FileProblem.noSpace => DocumentAccessFailure.noSpace,
        FileProblem.other => DocumentAccessFailure.io,
      };
}

/// [folders] with [added]. One inside another would list its PDFs twice, so
/// only the outer one is kept.
List<String> withLibraryFolder(List<String> folders, String added) {
  if (folders.any((f) => p.equals(f, added) || p.isWithin(f, added))) {
    return folders;
  }
  return [
    for (final folder in folders)
      if (!p.isWithin(added, folder)) folder,
    added,
  ];
}
