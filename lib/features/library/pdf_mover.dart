import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../core/platform/document_source.dart';
import '../../core/saving/document_saver.dart';
import '../../core/util/logger.dart';
import 'library_repository.dart';

/// One file moved: where it was and where it is now.
typedef PdfMove = ({String from, String to});

/// Moves PDFs between folders (Move in All PDFs and Folders), which All
/// files access allows. Each PDF's library rows and earlier versions follow
/// it, so it keeps its place in Recent, its star, bookmarks and marks. A
/// move can be put back with [undo].
class PdfMover {
  PdfMover({
    required this.source,
    required this.library,
    required this.saver,
    this.log,
  });

  final DocumentSource source;
  final LibraryRepository library;
  final DocumentSaver saver;
  final AppLogger? log;

  /// Moves the PDFs at [paths] into [folder] and returns the moves made.
  /// Those already in [folder] stay; a name that's taken there gets " (1)"
  /// as Android does. One that can't be moved is left out (and logged), so
  /// fewer moves than [paths] means some stayed where they were. [onStart]
  /// is told the place of each PDF among them (from 1) as its turn comes.
  Future<List<PdfMove>> moveTo(
    List<String> paths,
    String folder, {
    void Function(int number)? onStart,
  }) => _moveAll([
    for (final path in paths)
      if (!p.equals(p.dirname(path), folder))
        (from: path, to: p.join(folder, p.basename(path))),
  ], onStart: onStart);

  /// Puts [moves] back where they were (Undo).
  Future<List<PdfMove>> undo(List<PdfMove> moves) =>
      _moveAll([for (final move in moves) (from: move.to, to: move.from)]);

  Future<List<PdfMove>> _moveAll(
    List<PdfMove> wanted, {
    void Function(int number)? onStart,
  }) async {
    final done = <PdfMove>[];
    for (final (i, move) in wanted.indexed) {
      onStart?.call(i + 1);
      try {
        final to = await _freePath(move.to);
        await _moveFile(move.from, to);
        done.add((from: move.from, to: to));
        // At once, not after the last one: Android can close the app in the
        // middle of a long move to an SD card.
        await _follow(move.from, to);
      } catch (e, stack) {
        log?.error(e, stack, context: 'move a PDF');
      }
    }
    if (done.isNotEmpty) {
      try {
        await source.scanFiles([
          for (final move in done) ...[move.from, move.to],
        ]);
      } catch (e, stack) {
        log?.error(e, stack, context: 'media index after a move');
      }
    }
    return done;
  }

  /// The library and the earlier versions follow a PDF that was moved. The
  /// file stays moved when they can't: moving it back could fail as well,
  /// and the library finds it by its hash when it's opened.
  Future<void> _follow(String from, String to) async {
    try {
      try {
        await library.movePath(from, to);
      } catch (e, stack) {
        // Most likely a second PageWick was writing to the library.
        log?.error(e, stack, context: 'library after a move, first try');
        await Future<void>.delayed(const Duration(milliseconds: 300));
        await library.movePath(from, to);
      }
    } catch (e, stack) {
      log?.error(e, stack, context: 'library after a move');
    }
    try {
      await saver.followMove(from, to);
    } catch (e, stack) {
      log?.error(e, stack, context: 'earlier versions after a move');
    }
  }

  /// [path], or "name (1).pdf", "name (2).pdf" … beside it when it's taken.
  static Future<String> _freePath(String path) async {
    if (!await FileSystemEntity.isFile(path) &&
        !await FileSystemEntity.isDirectory(path)) {
      return path;
    }
    final dir = p.dirname(path);
    final base = p.basenameWithoutExtension(path);
    final ext = p.extension(path);
    for (var i = 1; ; i++) {
      final candidate = p.join(dir, '$base ($i)$ext');
      if (!await File(candidate).exists() &&
          !await Directory(candidate).exists()) {
        return candidate;
      }
    }
  }

  /// A rename where it can be one; to or from an SD card (another file
  /// system) a copy under a temporary name, renamed when it's whole, with
  /// the original's date kept, and then the original deleted.
  static Future<void> _moveFile(String from, String to) async {
    final file = File(from);
    try {
      await file.rename(to);
      return;
    } on FileSystemException {
      if (!await file.exists()) rethrow;
    }
    final temp = File('$to.pagewick-move');
    try {
      final modified = await file.lastModified();
      await file.copy(temp.path);
      if (await temp.length() != await file.length()) {
        throw FileSystemException('The copy is incomplete', temp.path);
      }
      try {
        await temp.setLastModified(modified);
      } on FileSystemException {
        // Some cards don't take a date: the PDF moves with today's.
      }
      await temp.rename(to);
    } catch (_) {
      if (await temp.exists()) await temp.delete();
      rethrow;
    }
    try {
      await file.delete();
    } catch (_) {
      // It stays where it was, so there mustn't be a second one.
      if (await file.exists()) await File(to).delete();
      rethrow;
    }
  }
}

final pdfMoverProvider = Provider<PdfMover>(
  (ref) => PdfMover(
    source: ref.watch(documentSourceProvider),
    library: ref.watch(libraryRepositoryProvider),
    saver: ref.watch(documentSaverProvider),
    log: ref.watch(loggerProvider),
  ),
);
