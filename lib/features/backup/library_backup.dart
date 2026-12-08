import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../core/storage/app_storage.dart';
import '../../core/storage/database.dart';
import '../../core/storage/tables.dart';
import '../library/thumbnail_cache.dart';

/// Saves the library (documents, bookmarks, annotations, recognised text and
/// thumbnails) as
/// one .zip and adds a backup's contents back (PLAN.md, Phases 5 and 9).
///
/// A backup holds:
/// - `manifest.json`: `{"app": "pagewick", "format": 1, "schemaVersion": …}`
/// - `library.sqlite`: a clean copy of the database (`VACUUM INTO`)
/// - `thumbs/<hash>.png`: first-page thumbnails
///
/// Imported copies and settings are not included. Restoring *merges*: it
/// never deletes anything, a document in both keeps whichever was read more
/// recently, and bookmarks and annotations from both are kept (one in both
/// keeps whichever was changed more recently). A page recognised on this
/// phone keeps its own text.
class LibraryBackup {
  LibraryBackup({
    required this.db,
    required this.thumbnails,
    required this.workDir,
  });

  final AppDatabase db;
  final ThumbnailCache thumbnails;

  /// Scratch space in app storage; emptied by [cleanUp].
  final Directory workDir;

  /// Bump when the zip's layout changes in a way older apps can't read.
  static const format = 1;

  static const mimeType = 'application/zip';

  /// What the file picker offers. Some apps label zips differently.
  static const pickerMimeTypes = [
    'application/zip',
    'application/x-zip-compressed',
    'application/octet-stream',
  ];

  /// "PageWick-backup-2026-12-02-0715.zip"
  static String fileName(DateTime time) {
    String two(int n) => n.toString().padLeft(2, '0');
    return 'PageWick-backup-${time.year}-${two(time.month)}-${two(time.day)}'
        '-${two(time.hour)}${two(time.minute)}.zip';
  }

  /// Writes a backup into [workDir] and returns it. The caller copies it
  /// somewhere the user can see (Downloads), then calls [cleanUp].
  Future<File> create({DateTime? now}) async {
    final time = now ?? DateTime.now();
    final dir = await _freshDir('backup');
    final dbCopy = p.join(dir.path, _databaseName);
    // A consistent snapshot of the open database, even mid-write (WAL).
    await db.customStatement('VACUUM INTO ?', [dbCopy]);
    final manifest = jsonEncode({
      'app': _appId,
      'format': format,
      'schemaVersion': db.schemaVersion,
      'createdAt': time.toUtc().toIso8601String(),
      'documents': await db.documents.count().getSingle(),
      'annotations': await db.annotations.count().getSingle(),
    });
    final zip = p.join(dir.path, fileName(time));
    final thumbsDir = thumbnails.directory.path;
    // Zipping runs on another isolate so the screen stays smooth.
    await Isolate.run(() => _writeZip(zip, dbCopy, thumbsDir, manifest));
    await File(dbCopy).delete();
    return File(zip);
  }

  /// Checks that [zipPath] is a backup this app can read and unpacks it.
  /// Throws [BackupException].
  Future<OpenedBackup> open(String zipPath) async {
    final dir = await _freshDir('restore');
    final manifestText = await Isolate.run(() => _unpack(zipPath, dir.path));
    final Object? manifest;
    try {
      manifest = jsonDecode(manifestText);
    } on FormatException {
      throw const BackupException(BackupFailure.notBackup);
    }
    if (manifest is! Map || manifest['app'] != _appId) {
      throw const BackupException(BackupFailure.notBackup);
    }
    final backupFormat = manifest['format'];
    final schemaVersion = manifest['schemaVersion'];
    if (backupFormat is! int || schemaVersion is! int) {
      throw const BackupException(BackupFailure.damaged);
    }
    // A newer app may have added columns this version can't understand.
    if (backupFormat > format || schemaVersion > db.schemaVersion) {
      throw const BackupException(BackupFailure.tooNew);
    }
    return OpenedBackup(
      directory: dir,
      createdAt: DateTime.tryParse('${manifest['createdAt']}')?.toLocal(),
      documentCount: manifest['documents'] is int
          ? manifest['documents'] as int
          : null,
    );
  }

  /// Adds the documents, bookmarks and annotations in [backup] to the
  /// library, and says how many documents and annotations were added or
  /// brought up to date.
  Future<RestoreResult> restore(OpenedBackup backup) async {
    final (rows, bookmarks, annotations, ocrPages) = await _readLibrary(
      File(p.join(backup.directory.path, _databaseName)),
    );
    var restored = 0;
    var restoredAnnotations = 0;
    await db.transaction(() async {
      for (final annotation in annotations) {
        if (await _restoreAnnotation(annotation)) restoredAnnotations++;
      }
      for (final bookmark in bookmarks) {
        await db
            .into(db.bookmarks)
            .insert(bookmark, mode: InsertMode.insertOrIgnore);
      }
      for (final page in ocrPages) {
        await db
            .into(db.ocrPages)
            .insert(page, mode: InsertMode.insertOrIgnore);
      }
      for (final row in rows) {
        final current = await (db.select(
          db.documents,
        )..where((d) => d.hash.equals(row.hash))).getSingleOrNull();
        if (current != null && !_readMoreRecently(row, current)) continue;

        var thumbPath = thumbnails.has(row.hash)
            ? thumbnails.fileFor(row.hash).path
            : null;
        final backupThumb = File(
          p.join(backup.directory.path, 'thumbs', '${row.hash}.png'),
        );
        if (await backupThumb.exists()) {
          await thumbnails.directory.create(recursive: true);
          thumbPath = (await backupThumb.copy(
            thumbnails.fileFor(row.hash).path,
          )).path;
        }

        var lastOpenedAt = row.lastOpenedAt;
        // Imported copies aren't in the backup. One that isn't on this phone
        // stays out of Recent, but if the same file is shared again it still
        // opens where it was left (the row is found by its hash).
        if (row.sourceKind == SourceKind.imported &&
            !await File(row.path).exists()) {
          lastOpenedAt = null;
        }
        await db
            .into(db.documents)
            .insertOnConflictUpdate(
              row.copyWith(
                thumbPath: Value(thumbPath),
                lastOpenedAt: Value(lastOpenedAt),
              ),
            );
        restored++;
      }
    });
    return RestoreResult(documents: restored, annotations: restoredAnnotations);
  }

  /// Adds [annotation] unless this phone has it already, and returns whether
  /// anything changed. Ids differ from phone to phone, so "the same one"
  /// means the same document, page, kind and shape, made at the same moment.
  /// When both have it, the one changed more recently (colour, note) wins.
  Future<bool> _restoreAnnotation(Annotation annotation) async {
    final same =
        await (db.select(db.annotations)..where(
              (a) =>
                  a.hash.equals(annotation.hash) &
                  a.page.equals(annotation.page) &
                  a.kind.equalsValue(annotation.kind) &
                  a.createdAt.equals(annotation.createdAt) &
                  a.geometry.equals(annotation.geometry),
            ))
            .get();
    if (same.isEmpty) {
      await db
          .into(db.annotations)
          .insert(
            annotation.toCompanion(false).copyWith(id: const Value.absent()),
          );
      return true;
    }
    final current = same.first;
    if (!annotation.updatedAt.isAfter(current.updatedAt)) return false;
    await (db.update(
      db.annotations,
    )..where((a) => a.id.equals(current.id))).write(
      AnnotationsCompanion(
        color: Value(annotation.color),
        note: Value(annotation.note),
        updatedAt: Value(annotation.updatedAt),
      ),
    );
    return true;
  }

  /// Deletes the scratch files of [create] and [open].
  Future<void> cleanUp() async {
    if (await workDir.exists()) await workDir.delete(recursive: true);
  }

  /// Opens the backup's own database with the app's schema, so an older
  /// backup is upgraded through the normal migrations first.
  Future<(List<Document>, List<Bookmark>, List<Annotation>, List<OcrPageRow>)>
  _readLibrary(File file) async {
    final source = AppDatabase(NativeDatabase(file));
    try {
      return (
        await source.select(source.documents).get(),
        await source.select(source.bookmarks).get(),
        // Empty in a backup made before annotations (the migration adds the
        // table).
        await source.select(source.annotations).get(),
        // Likewise before text recognition.
        await source.select(source.ocrPages).get(),
      );
    } on Object {
      throw const BackupException(BackupFailure.damaged);
    } finally {
      await source.close();
    }
  }

  static bool _readMoreRecently(Document backup, Document current) {
    final b = backup.lastOpenedAt;
    final c = current.lastOpenedAt;
    return b != null && (c == null || b.isAfter(c));
  }

  Future<Directory> _freshDir(String name) async {
    final dir = Directory(p.join(workDir.path, name));
    if (await dir.exists()) await dir.delete(recursive: true);
    return dir.create(recursive: true);
  }
}

/// What a restore added or brought up to date.
class RestoreResult {
  const RestoreResult({required this.documents, required this.annotations});

  final int documents;
  final int annotations;
}

/// A backup that passed [LibraryBackup.open], unpacked and ready to restore.
class OpenedBackup {
  const OpenedBackup({
    required this.directory,
    this.createdAt,
    this.documentCount,
  });

  final Directory directory;
  final DateTime? createdAt;
  final int? documentCount;
}

enum BackupFailure {
  /// Not a zip, or a zip that isn't a PageWick backup.
  notBackup,

  /// Made by a newer PageWick than this one.
  tooNew,

  /// A PageWick backup whose contents can't be read.
  damaged,
}

class BackupException implements Exception {
  const BackupException(this.failure);

  final BackupFailure failure;

  @override
  String toString() => 'BackupException(${failure.name})';
}

const _appId = 'pagewick';
const _manifestName = 'manifest.json';
const _databaseName = 'library.sqlite';

/// Anything bigger is not a library backup (they're a few MB), and reading
/// it into memory could crash the app.
const _maxBackupBytes = 256 * 1024 * 1024;

/// Thumbnails are named by the document's SHA-256. Matching exactly also
/// stops a crafted zip from writing outside the restore folder ("../…").
final _thumbName = RegExp(r'^[0-9a-f]{64}\.png$');

void _writeZip(String zip, String dbPath, String thumbsDir, String manifest) {
  final archive = Archive()
    ..addFile(ArchiveFile.string(_manifestName, manifest))
    ..addFile(ArchiveFile.bytes(_databaseName, File(dbPath).readAsBytesSync()));
  final thumbs = Directory(thumbsDir);
  if (thumbs.existsSync()) {
    for (final file in thumbs.listSync().whereType<File>()) {
      final name = p.basename(file.path);
      if (!_thumbName.hasMatch(name)) continue;
      final bytes = file.readAsBytesSync();
      // PNGs are already compressed; storing them as-is is faster.
      archive.addFile(
        ArchiveFile.noCompress('thumbs/$name', bytes.length, bytes),
      );
    }
  }
  File(zip).writeAsBytesSync(ZipEncoder().encodeBytes(archive), flush: true);
}

/// Unpacks only the entries a backup may contain and returns the manifest.
String _unpack(String zipPath, String outDir) {
  final file = File(zipPath);
  if (file.lengthSync() > _maxBackupBytes) {
    throw const BackupException(BackupFailure.notBackup);
  }
  final Archive archive;
  try {
    archive = ZipDecoder().decodeBytes(file.readAsBytesSync());
  } on Object {
    throw const BackupException(BackupFailure.notBackup);
  }
  final manifest = archive.findFile(_manifestName);
  final database = archive.findFile(_databaseName);
  if (manifest == null || database == null) {
    throw const BackupException(BackupFailure.notBackup);
  }
  var total = 0;
  for (final entry in archive) {
    total += entry.size;
    if (total > _maxBackupBytes) {
      throw const BackupException(BackupFailure.damaged);
    }
  }
  try {
    File(p.join(outDir, _databaseName)).writeAsBytesSync(database.content);
    final thumbsOut = Directory(p.join(outDir, 'thumbs'))..createSync();
    for (final entry in archive) {
      final parts = entry.name.split('/');
      if (!entry.isFile ||
          parts.length != 2 ||
          parts[0] != 'thumbs' ||
          !_thumbName.hasMatch(parts[1])) {
        continue; // anything else is ignored, never written
      }
      File(p.join(thumbsOut.path, parts[1])).writeAsBytesSync(entry.content);
    }
    return utf8.decode(manifest.content);
  } on BackupException {
    rethrow;
  } on Object {
    throw const BackupException(BackupFailure.damaged);
  }
}

final libraryBackupProvider = Provider<LibraryBackup>(
  (ref) => LibraryBackup(
    db: ref.watch(databaseProvider),
    thumbnails: ref.watch(thumbnailCacheProvider),
    workDir: Directory(
      p.join(ref.watch(appStorageDirProvider).path, 'backup-work'),
    ),
  ),
);
