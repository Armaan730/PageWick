import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../features/library/library_repository.dart';
import '../../features/library/recent_list.dart' show hashFileProvider;
import '../pdf/pdf_service.dart';
import '../platform/document_source.dart';
import '../storage/app_storage.dart';
import '../storage/leftovers.dart' show leftoverAge;
import '../util/file_problem.dart';
import '../util/logger.dart';
import 'page_map.dart';

/// Why a save didn't happen. The original file is untouched in every case.
enum SaveFailure {
  /// The folder can't be written to (no All files access, read-only card),
  /// or on Windows another app has the PDF open.
  noAccess,

  /// The phone is out of space.
  noSpace,

  /// The new file was written but didn't open again as the right PDF.
  verifyFailed,

  /// The PDF isn't the one that was opened any more: another app, or
  /// another save, changed it in the meantime.
  changed,

  /// Anything else that went wrong with the file.
  io,
}

class SaveFailed implements Exception {
  const SaveFailed(this.failure, [this.detail]);

  final SaveFailure failure;
  final Object? detail;

  @override
  String toString() => 'SaveFailed(${failure.name}: $detail)';
}

/// A PDF that was saved, and where its old version was kept.
class SavedFile {
  const SavedFile({required this.path, required this.hash, this.backup});

  final String path;

  /// The new file's fingerprint; null in the rare case the library couldn't
  /// be updated (the file is saved all the same, and hashed when opened).
  final String? hash;

  /// The folder in the backups holding the version that was replaced; null
  /// for a copy, which replaces nothing.
  final String? backup;
}

/// The version of a document that a save replaced, kept so it can be put
/// back (PLAN.md, design rule 9).
class DocumentBackup {
  const DocumentBackup({
    required this.folder,
    required this.file,
    required this.originalPath,
    required this.savedAt,
    required this.hash,
    required this.library,
    this.sizeBytes = 0,
  });

  /// The backup's own folder: the old file plus `backup.json`.
  final String folder;

  /// The old file itself, under its original name.
  final String file;

  /// Where the file was when it was saved over.
  final String originalPath;
  final DateTime savedAt;

  /// The old file's fingerprint.
  final String hash;

  /// Its bookmarks, annotations and reading position at the time.
  final LibrarySnapshot library;

  /// The old file's size.
  final int sizeBytes;

  /// The old file's name.
  String get name => p.basename(file);
}

/// Saves changed PDFs without ever risking the original (PLAN.md, rule 9):
/// the new version is written next to it, opened again to check it, the
/// original is copied into the backups, and only then is the new file
/// renamed over the original. The library data then follows its pages to
/// the new file's fingerprint.
class DocumentSaver {
  DocumentSaver({
    required this.pdf,
    required this.library,
    required this.source,
    required this.hashFile,
    required this.backupsDir,
    required this.workDir,
    this.log,
    DateTime Function()? now,
    this.keepBackups = 20,
    this.maxBackupBytes = 512 * 1024 * 1024,
  }) : _now = now ?? DateTime.now;

  final PdfService pdf;
  final LibraryRepository library;
  final DocumentSource source;
  final Future<String> Function(String path) hashFile;
  final Directory backupsDir;

  /// Where copies are made before they go to Documents.
  final Directory workDir;
  final AppLogger? log;
  final DateTime Function() _now;

  /// At most this many backups are kept, newest first…
  final int keepBackups;

  /// …and no more than this many bytes of them, though the newest one is
  /// always kept whatever its size.
  final int maxBackupBytes;

  /// The ending of the file written next to the original before it replaces
  /// it. A leftover one (the app was killed mid-save) is never opened, and
  /// goes with a later save in its folder ([_deleteOldTemps]).
  static const tempSuffix = '.pagewick-tmp';

  /// Replaces the PDF at [path] (fingerprint [oldHash]) with what [write]
  /// writes to the path it's given. [pages] says where each old page went;
  /// [password] opens the new file to check it when it's encrypted.
  /// Throws [SaveFailed]; the original is then untouched. That includes a
  /// file that isn't [oldHash] any more: [pages] is about the one opened.
  Future<SavedFile> replace({
    required String path,
    required String oldHash,
    required PageMap pages,
    required Future<void> Function(String tempPath) write,
    String? password,
  }) async {
    final temp = _tempBeside(path);
    Directory? backup;
    try {
      await _deleteOldTemps(temp.parent);
      await _writeAndVerify(temp, pages, write, password);
      backup = await _backUp(path, oldHash);
      try {
        // Last, as writing and copying can take a while. Hashing can too,
        // so the file mustn't have changed during it either.
        final before = await File(path).stat();
        if (await hashFile(path) != oldHash) {
          throw const SaveFailed(SaveFailure.changed);
        }
        await _checkSame(path, before);
        await temp.rename(path);
      } on FileSystemException catch (e) {
        throw _failureOf(e);
      }
    } catch (_) {
      await _deleteQuietly(temp);
      if (backup != null) await _deleteQuietly(backup);
      rethrow;
    }
    // From here the new file is in place: nothing below may undo that.
    await _rescan(path);
    String? saved;
    try {
      saved = await _record(
        path: path,
        oldHash: oldHash,
        pages: pages,
        keepOld: false,
      );
    } catch (e, stack) {
      // The file is saved; its library data stays with the backup, which
      // has a copy of it too.
      log?.error(e, stack, context: 'save: library');
    }
    await _trimBackups();
    return SavedFile(path: path, hash: saved, backup: backup.path);
  }

  /// Saves what [write] writes as a new PDF called [name] in
  /// Documents/PageWick, leaving the document of [oldHash] as it is. Its
  /// bookmarks and annotations are copied to the new file along [pages];
  /// without [withAnnotations], only the bookmarks (for a copy that has the
  /// annotations written into it). Recognised text goes too, unless
  /// [withRecognisedText] is false (a copy with it written in as text).
  /// Throws [SaveFailed].
  Future<SavedFile> saveCopy({
    required String name,
    required String oldHash,
    required PageMap pages,
    required Future<void> Function(String tempPath) write,
    String? password,
    bool withAnnotations = true,
    bool withRecognisedText = true,
  }) async {
    await workDir.create(recursive: true);
    final temp = _workFile();
    try {
      await _writeAndVerify(temp, pages, write, password);
      final path = await _toDocuments(temp, name);
      String? hash;
      try {
        hash = await _record(
          path: path,
          oldHash: oldHash,
          pages: pages,
          keepOld: true,
          withAnnotations: withAnnotations,
          withRecognisedText: withRecognisedText,
          // The copy has the same bytes; Documents may not be readable by
          // path on every phone, the work folder always is.
          statOf: temp.path,
        );
      } catch (e, stack) {
        // The copy is saved; it just starts without the annotations.
        log?.error(e, stack, context: 'save copy: library');
      }
      return SavedFile(path: path, hash: hash);
    } finally {
      await _deleteQuietly(temp);
    }
  }

  /// Saves what [write] writes as a new PDF called [name] in
  /// Documents/PageWick, checking first that it opens with [pageCount]
  /// pages. For PDFs made from several others (Combine), which have no one
  /// document's library data to bring along. Returns the new file's path.
  /// Throws [SaveFailed].
  Future<String> saveNew({
    required String name,
    required int pageCount,
    required Future<void> Function(String tempPath) write,
  }) async {
    await workDir.create(recursive: true);
    final temp = _workFile();
    try {
      await _writeAndVerify(
        temp,
        PageMap(List.filled(pageCount, null)),
        write,
        null,
      );
      final path = await _toDocuments(temp, name);
      try {
        await library.leavePath(path);
      } catch (e, stack) {
        log?.error(e, stack, context: 'save new: library');
      }
      return path;
    } finally {
      await _deleteQuietly(temp);
    }
  }

  static int _workFiles = 0;

  /// A name of its own for each save, as two can be running: a copy goes on
  /// being saved after its reader is closed. The clock tells apart those of
  /// a second PageWick (`leftoverAge`).
  static String _ownName() =>
      '${DateTime.now().microsecondsSinceEpoch}-${_workFiles++}';

  File _workFile() => File(p.join(workDir.path, '${_ownName()}.pdf'));

  /// The file that will replace the one at [path]. It's in the same folder,
  /// as a rename only works within a file system. The PDF's name isn't in
  /// its name, which could get too long for Android.
  static File _tempBeside(String path) =>
      File(p.join(p.dirname(path), '${_ownName()}$tempSuffix'));

  /// Deletes what interrupted saves left in [folder]. Newer ones may be of a
  /// save that is still going, in a second PageWick.
  static Future<void> _deleteOldTemps(Directory folder) async {
    final before = DateTime.now().subtract(leftoverAge);
    try {
      await for (final entry in folder.list(followLinks: false)) {
        if (entry is! File || !entry.path.endsWith(tempSuffix)) continue;
        if ((await entry.stat()).modified.isBefore(before)) {
          await _deleteQuietly(entry);
        }
      }
    } on FileSystemException {
      // Only tidying up: the save itself says what's wrong with the folder.
    }
  }

  /// Throws [SaveFailed] unless the file at [path] is as it was at [before].
  static Future<void> _checkSame(String path, FileStat before) async {
    final now = await File(path).stat();
    if (now.type != before.type ||
        now.size != before.size ||
        now.modified != before.modified) {
      throw const SaveFailed(SaveFailure.changed);
    }
  }

  Future<String> _toDocuments(File temp, String name) async {
    try {
      return await source.saveToDocuments(temp.path, name);
    } on DocumentAccessException catch (e) {
      throw SaveFailed(switch (e.failure) {
        DocumentAccessFailure.noSpace => SaveFailure.noSpace,
        DocumentAccessFailure.permission => SaveFailure.noAccess,
        _ => SaveFailure.io,
      }, e);
    }
  }

  Future<void> _writeAndVerify(
    File temp,
    PageMap pages,
    Future<void> Function(String tempPath) write,
    String? password,
  ) async {
    try {
      await write(temp.path);
    } on FileSystemException catch (e) {
      throw _failureOf(e);
    } on SaveFailed {
      rethrow;
    } catch (e) {
      throw SaveFailed(SaveFailure.io, e);
    }
    try {
      var asked = false;
      final opened = await pdf.open(temp.path, () async {
        // One try with the document's own password; a second ask means the
        // file came out wrong.
        if (asked) return null;
        asked = true;
        return password;
      });
      try {
        if (opened.pageCount != pages.pageCount) {
          throw SaveFailed(
            SaveFailure.verifyFailed,
            '${opened.pageCount} pages, expected ${pages.pageCount}',
          );
        }
      } finally {
        await opened.document.dispose();
      }
    } on SaveFailed {
      rethrow;
    } catch (e) {
      throw SaveFailed(SaveFailure.verifyFailed, e);
    }
  }

  /// Copies the file at [path] into a new folder in the backups, with a
  /// note of where it came from and its library data. Throws [SaveFailed].
  Future<Directory> _backUp(String path, String hash) async {
    final savedAt = _now();
    final folder = Directory(p.join(backupsDir.path, _stamp(savedAt)));
    try {
      await folder.create(recursive: true);
      final name = p.basename(path);
      await File(path).copy(p.join(folder.path, name));
      final info = {
        'originalPath': path,
        'name': name,
        'savedAt': savedAt.toIso8601String(),
        'hash': hash,
        'library': (await library.snapshot(hash)).toJson(),
      };
      await File(p.join(folder.path, _infoName))
          .writeAsString(jsonEncode(info), flush: true);
      return folder;
    } on FileSystemException catch (e) {
      await _deleteQuietly(folder);
      throw _failureOf(e);
    }
  }

  static const _infoName = 'backup.json';

  /// Every backup, newest first. Folders that can't be read are skipped.
  Future<List<DocumentBackup>> backups() async {
    if (!await backupsDir.exists()) return const [];
    final found = <DocumentBackup>[];
    await for (final entry in backupsDir.list()) {
      if (entry is! Directory) continue;
      try {
        final info = jsonDecode(
          await File(p.join(entry.path, _infoName)).readAsString(),
        ) as Map<String, Object?>;
        final file = File(p.join(entry.path, info['name']! as String));
        found.add(
          DocumentBackup(
            folder: entry.path,
            file: file.path,
            sizeBytes: await file.length(),
            originalPath: info['originalPath']! as String,
            savedAt: DateTime.parse(info['savedAt']! as String),
            hash: info['hash']! as String,
            library: LibrarySnapshot.fromJson(
              (info['library']! as Map).cast<String, Object?>(),
            ),
          ),
        );
      } catch (e, stack) {
        log?.error(e, stack, context: 'backups');
      }
    }
    found.sort((a, b) => b.savedAt.compareTo(a.savedAt));
    return found;
  }

  /// The file at [from] was moved to [to] (Move in the library): its
  /// earlier versions now belong to [to], so they show in its reader and
  /// are put back there. Backups that can't be read are left as they are.
  Future<void> followMove(String from, String to) async {
    if (!await backupsDir.exists()) return;
    await for (final entry in backupsDir.list()) {
      if (entry is! Directory) continue;
      final infoFile = File(p.join(entry.path, _infoName));
      try {
        final info =
            jsonDecode(await infoFile.readAsString()) as Map<String, Object?>;
        if (info['originalPath'] != from) continue;
        info['originalPath'] = to;
        await infoFile.writeAsString(jsonEncode(info), flush: true);
      } catch (e, stack) {
        log?.error(e, stack, context: 'backups after a move');
      }
    }
  }

  /// Puts [backup] back where its file was, with the library data it had.
  /// The version it replaces is backed up first, so this can be undone the
  /// same way; [backup] itself is then deleted, being the file again. If
  /// the file is gone, it's put back all the same, and so is its folder.
  /// Returns the file's path.
  /// Throws [SaveFailed]; the current file is then untouched.
  Future<String> restore(DocumentBackup backup) async {
    final path = backup.originalPath;
    final temp = _tempBeside(path);
    final current = File(path);
    Directory? kept;
    String? replacedHash;
    final String hash;
    try {
      await _deleteOldTemps(temp.parent);
      try {
        // The folder may have been deleted or renamed since. On a card that
        // was taken out this fails, and the file isn't put back.
        await temp.parent.create(recursive: true);
        await File(backup.file).copy(temp.path);
      } on FileSystemException catch (e) {
        throw _failureOf(e);
      }
      if (await temp.length() != backup.sizeBytes) {
        throw const SaveFailed(SaveFailure.verifyFailed, 'copy incomplete');
      }
      hash = await hashFile(temp.path);
      final before = await current.stat();
      if (before.type != FileSystemEntityType.notFound) {
        replacedHash = await hashFile(path);
        kept = await _backUp(path, replacedHash);
      }
      try {
        // What it replaces must be what was just backed up.
        await _checkSame(path, before);
        await temp.rename(path);
      } on FileSystemException catch (e) {
        throw _failureOf(e);
      }
    } catch (_) {
      await _deleteQuietly(temp);
      if (kept != null) await _deleteQuietly(kept);
      rethrow;
    }
    // From here the old version is back in place.
    await _rescan(path);
    try {
      final stat = await current.stat();
      await library.restoreSnapshot(
        backup.library,
        hash: hash,
        replacedHash: replacedHash ?? hash,
        path: path,
        sizeBytes: stat.size,
        mtime: stat.modified,
      );
    } catch (e, stack) {
      log?.error(e, stack, context: 'restore: library');
    }
    await _deleteQuietly(Directory(backup.folder));
    await _trimBackups();
    return path;
  }

  /// Saves [backup] as a new PDF called [name] in Documents/PageWick, with
  /// the library data it had, leaving the file and the backup as they are.
  /// Returns the new file's path. Throws [SaveFailed].
  Future<String> saveBackupCopy(
    DocumentBackup backup, {
    required String name,
  }) async {
    final path = await _toDocuments(File(backup.file), name);
    try {
      final hash = await hashFile(backup.file);
      // The same bytes may already be in the library (an earlier copy):
      // its data stays as it is.
      if (await library.findByHash(hash) == null) {
        final stat = await File(backup.file).stat();
        // Documents may not be readable by path on every phone.
        final copied = await File(path).stat();
        await library.restoreSnapshot(
          backup.library,
          hash: hash,
          replacedHash: hash,
          path: path,
          sizeBytes: stat.size,
          mtime: copied.type == FileSystemEntityType.notFound
              ? stat.modified
              : copied.modified,
          asCopy: true,
        );
      }
    } catch (e, stack) {
      // The copy is saved; it just starts without the annotations.
      log?.error(e, stack, context: 'backup copy: library');
    }
    return path;
  }

  /// Deletes [backup] for good. One that's already gone counts as deleted.
  /// Throws [FileSystemException] when it can't be deleted.
  Future<void> deleteBackup(DocumentBackup backup) async {
    final folder = Directory(backup.folder);
    if (await folder.exists()) await folder.delete(recursive: true);
  }

  Future<void> _trimBackups() async {
    try {
      final all = await backups();
      var bytes = 0;
      for (var i = 0; i < all.length; i++) {
        bytes += all[i].sizeBytes;
        if (i == 0) continue; // the newest is always kept
        if (i >= keepBackups || bytes > maxBackupBytes) {
          await _deleteQuietly(Directory(all[i].folder));
        }
      }
    } catch (e, stack) {
      log?.error(e, stack, context: 'trim backups');
    }
  }

  /// Hashes the file at [path] and moves or copies the library data of
  /// [oldHash] to it. Returns the new hash.
  Future<String> _record({
    required String path,
    required String oldHash,
    required PageMap pages,
    required bool keepOld,
    bool withAnnotations = true,
    bool withRecognisedText = true,
    String? statOf,
  }) async {
    final measured = statOf ?? path;
    final hash = await hashFile(measured);
    final stat = await File(measured).stat();
    var mtime = stat.modified;
    if (statOf != null) {
      try {
        mtime = (await File(path).stat()).modified;
      } on FileSystemException {
        // Keep the work copy's time; it's only used to skip re-hashing.
      }
    }
    await library.carryOver(
      oldHash: oldHash,
      newHash: hash,
      path: path,
      displayName: p.basename(path),
      sizeBytes: stat.size,
      mtime: mtime,
      pages: pages,
      keepOld: keepOld,
      withAnnotations: withAnnotations,
      withRecognisedText: withRecognisedText,
    );
    return hash;
  }

  /// Tells Android the file changed, so other apps see the new version.
  Future<void> _rescan(String path) async {
    try {
      await source.scanFile(path);
    } catch (e, stack) {
      log?.error(e, stack, context: 'rescan');
    }
  }

  static SaveFailed _failureOf(FileSystemException e) =>
      SaveFailed(switch (FileProblem.of(e)) {
        FileProblem.noAccess => SaveFailure.noAccess,
        FileProblem.noSpace => SaveFailure.noSpace,
        _ => SaveFailure.io,
      }, e);

  static String _stamp(DateTime time) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${time.year}${two(time.month)}${two(time.day)}-'
        '${two(time.hour)}${two(time.minute)}${two(time.second)}-'
        '${time.millisecond.toString().padLeft(3, '0')}'
        '${time.microsecond.toString().padLeft(3, '0')}';
  }

  static Future<void> _deleteQuietly(FileSystemEntity entity) async {
    try {
      if (await entity.exists()) await entity.delete(recursive: true);
    } on FileSystemException {
      // A leftover temp file is harmless; it's never opened.
    }
  }
}

final documentSaverProvider = Provider<DocumentSaver>((ref) {
  final storage = ref.watch(appStorageDirProvider).path;
  return DocumentSaver(
    pdf: ref.watch(pdfServiceProvider),
    library: ref.watch(libraryRepositoryProvider),
    source: ref.watch(documentSourceProvider),
    hashFile: ref.watch(hashFileProvider),
    backupsDir: Directory(p.join(storage, 'backups')),
    workDir: Directory(p.join(storage, 'save-work')),
    log: ref.watch(loggerProvider),
  );
});
