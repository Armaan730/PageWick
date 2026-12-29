import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../core/pdf/pdf_service.dart';
import '../../core/platform/document_source.dart';
import '../../core/storage/app_storage.dart';
import '../../core/util/logger.dart';

/// First pages of the PDFs on the phone, for All PDFs, including the ones
/// PageWick has never opened (opened ones also have [ThumbnailCache]'s).
///
/// A picture is kept per file version (path, size and modified time), so a
/// changed file is drawn again. Drawing opens the file, so it happens one
/// file at a time at low priority, newest request first: the rows just
/// scrolled to come before the ones scrolled past (PLAN.md, rule 3).
class PdfThumbnails {
  PdfThumbnails({required Directory appStorage, required this.pdf, this.logger})
    : directory = Directory(p.join(appStorage.path, 'pdf-thumbs'));

  final Directory directory;
  final PdfService pdf;
  final AppLogger? logger;

  /// Waiting to be drawn, oldest request first (a map keeps its order).
  final _waiting = <String, (PdfFileInfo, Completer<String?>)>{};

  /// Drawn (or found unreadable) this session: the picture's path, or null.
  final _known = <String, String?>{};

  /// Cancelled while [request] was still looking on disk.
  final _cancelled = <String>{};
  bool _drawing = false;

  /// What [request] last gave for [file], without waiting or drawing: for
  /// rows that may not ask for more right now (a hidden tab).
  String? known(PdfFileInfo file) => _known[_key(file)];

  /// The path of [file]'s first page as a PNG, drawn if needed. Null when
  /// it can't be drawn: a password, a damaged file, an empty one.
  Future<String?> request(PdfFileInfo file) async {
    final key = _key(file);
    _cancelled.remove(key);
    if (_known.containsKey(key)) return _known[key];
    final picture = _pictureFile(key);
    if (await picture.exists()) return _known[key] = picture.path;
    if (await _unreadableFile(key).exists()) return _known[key] = null;
    if (_cancelled.remove(key)) return null;
    if (file.onlineOnly) return null;
    final waiting = _waiting.remove(key);
    final completer = waiting?.$2 ?? Completer<String?>();
    // Taken out and put back, so it's now the newest.
    _waiting[key] = (file, completer);
    unawaited(_drawNext());
    return completer.future;
  }

  /// [file] isn't needed any more (its row scrolled away); not drawn unless
  /// it's asked for again.
  void cancel(PdfFileInfo file) {
    final key = _key(file);
    final waiting = _waiting.remove(key);
    if (waiting == null) {
      // Not queued yet: [request] may still be looking on disk.
      if (!_known.containsKey(key)) _cancelled.add(key);
    } else if (!waiting.$2.isCompleted) {
      waiting.$2.complete(null);
    }
  }

  /// Deletes the pictures of files that aren't among [current] any more.
  Future<void> prune(Iterable<PdfFileInfo> current) async {
    if (!await directory.exists()) return;
    final keep = {for (final file in current) _key(file)};
    await for (final entry in directory.list()) {
      final key = p.basenameWithoutExtension(entry.path);
      if (!keep.contains(key)) {
        _known.remove(key);
        await entry.delete().catchError((Object _) => entry);
      }
    }
  }

  Future<void> _drawNext() async {
    if (_drawing) return;
    _drawing = true;
    try {
      while (_waiting.isNotEmpty) {
        final key = _waiting.keys.last;
        final (file, completer) = _waiting.remove(key)!;
        final path = await _draw(key, file);
        _known[key] = path;
        if (!completer.isCompleted) completer.complete(path);
      }
    } finally {
      _drawing = false;
    }
  }

  Future<String?> _draw(String key, PdfFileInfo file) async {
    OpenedPdf? opened;
    try {
      // No password is asked for: a list can't stop to ask.
      opened = await pdf.open(file.path, () => null);
      final png = await pdf.renderThumbnailPng(opened.document);
      if (png != null) {
        await directory.create(recursive: true);
        final picture = _pictureFile(key);
        await picture.writeAsBytes(png, flush: true);
        return picture.path;
      }
    } on PasswordCancelled {
      // Locked: shown with the plain icon.
    } on PdfDamaged {
      // Can't be read: the same.
    } catch (e, stack) {
      logger?.error(e, stack, context: 'All PDFs thumbnail');
      return null; // not marked: it may work next time
    } finally {
      await opened?.document.dispose();
    }
    // Not tried again until the file changes.
    await directory.create(recursive: true);
    await _unreadableFile(key).writeAsBytes(const []);
    return null;
  }

  File _pictureFile(String key) => File(p.join(directory.path, '$key.png'));
  File _unreadableFile(String key) => File(p.join(directory.path, '$key.none'));

  /// The pictures' width is part of it, so ones drawn smaller by an older
  /// version are drawn again.
  static String _key(PdfFileInfo file) => sha1
      .convert(
        utf8.encode(
          '${file.path}\n${file.sizeBytes}\n'
          '${file.modified.millisecondsSinceEpoch}\n$thumbnailWidth',
        ),
      )
      .toString();
}

final pdfThumbnailsProvider = Provider<PdfThumbnails>(
  (ref) => PdfThumbnails(
    appStorage: ref.watch(appStorageDirProvider),
    pdf: ref.watch(pdfServiceProvider),
    logger: ref.watch(loggerProvider),
  ),
);

/// [file]'s first page, drawn while something on screen shows it; stops
/// waiting when nothing does.
final pdfThumbnailProvider = FutureProvider.autoDispose
    .family<String?, PdfFileInfo>((ref, file) {
      final thumbnails = ref.watch(pdfThumbnailsProvider);
      ref.onDispose(() => thumbnails.cancel(file));
      return thumbnails.request(file);
    });
