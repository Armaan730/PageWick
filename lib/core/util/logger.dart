import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

/// Writes log lines to a file on the device and keeps at most two files:
/// `pagewick.log` and the older `pagewick.1.log`. Nothing is ever sent anywhere.
///
/// Never log document text or passwords (see PLAN.md, design rule 6).
class AppLogger {
  AppLogger(this.directory, {this.maxBytes = 512 * 1024});

  final Directory directory;
  final int maxBytes;

  File get currentFile => File(p.join(directory.path, 'pagewick.log'));
  File get previousFile => File(p.join(directory.path, 'pagewick.1.log'));

  void info(String message) => _write('INFO', message);

  void error(Object error, StackTrace? stack, {String? context}) {
    final where = context == null ? '' : '[$context] ';
    _write('ERROR', '$where$error\n${stack ?? ''}'.trimRight());
  }

  void _write(String level, String message) {
    final line =
        '${DateTime.now().toIso8601String()} $level ${redactPaths(message)}\n';
    if (kDebugMode) debugPrint(line.trimRight());
    // Synchronous on purpose: this runs inside crash handlers, where the app
    // may be about to die before an async write would finish.
    try {
      directory.createSync(recursive: true);
      final current = currentFile;
      if (current.existsSync() && current.lengthSync() >= maxBytes) {
        current.renameSync(previousFile.path); // replaces the old .1 file
      }
      current.writeAsStringSync(line, mode: FileMode.append, flush: true);
    } on FileSystemException catch (e) {
      // A failing logger must never crash the app it is protecting.
      if (kDebugMode) debugPrint('AppLogger could not write: $e');
    }
  }
}

/// Logs may be shared (About → Share logs), so file locations are cut down
/// to the file name and content:// links to their app (PLAN.md, rule 6):
/// "/storage/emulated/0/Download/Taxes/2025.pdf" becomes "…/2025.pdf".
/// Folder names may hold spaces, so a location runs to the end of the line
/// (or a quote, comma or bracket) and only what follows its last "/" stays.
String redactPaths(String text) => text
    .replaceAllMapped(
      RegExp(r'content://([^/\s]+)[^\s]*'),
      (m) => 'content://${m[1]}/…',
    )
    .replaceAllMapped(
      RegExp(
        r"""(?<![\w:])(?:file://)?/(?:storage|sdcard|data|mnt)/[^\n,)\]"']*""",
      ),
      (m) => '…/${m[0]!.split('/').last}',
    )
    // Windows' drives and network folders, whose paths have the user's name.
    .replaceAllMapped(
      RegExp(r"""(?:file:///)?(?:(?<!\w)[A-Za-z]:[\\/]|\\\\)[^\n,)\]"']*"""),
      // Lines of a stack trace name PageWick's own files.
      (m) => m[0]!.contains('.dart')
          ? m[0]!
          : '…/${m[0]!.split(RegExp(r'[\\/]')).last}',
    );

/// Created in `main()` and handed to Riverpod with `overrideWithValue`.
final loggerProvider = Provider<AppLogger>(
  (ref) => throw UnimplementedError('Overridden in main()'),
);
