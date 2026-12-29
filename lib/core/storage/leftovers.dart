import 'dart:io';

import 'package:path/path.dart' as p;

import '../util/logger.dart';

/// How old a working file must be before it counts as left behind. Longer
/// than any save or sitting: opening a PDF from another app can start a
/// second PageWick beside the first, whose files must be left alone.
const leftoverAge = Duration(days: 1);

/// Folders in the app's storage that only hold files while something is
/// being made from them. `print` isn't here: `DocumentPrinter` tidies it.
/// `picked` is only on Windows.
const _workFolders = [
  'combine',
  'export',
  'ocr',
  'save-work',
  'backup-work',
  'picked',
];

/// Deletes what was left in [appStorage] when Android closed the app in the
/// middle of something: working copies, shared files that were only partly
/// copied in, and earlier versions whose copy was never finished.
///
/// Run at start-up. Something that can't be deleted is logged and tried
/// again next time.
Future<void> deleteLeftovers(
  Directory appStorage, {
  required AppLogger log,
  DateTime? now,
}) async {
  final before = (now ?? DateTime.now()).subtract(leftoverAge);
  Future<void> sweep(
    String folder,
    Future<bool> Function(FileSystemEntity entry) isLeftover,
  ) async {
    final dir = Directory(p.join(appStorage.path, folder));
    try {
      if (!await dir.exists()) return;
      await for (final entry in dir.list(followLinks: false)) {
        if (!(await entry.stat()).modified.isBefore(before)) continue;
        if (await isLeftover(entry)) await entry.delete(recursive: true);
      }
    } on FileSystemException catch (e, stack) {
      log.error(e, stack, context: 'leftovers: $folder');
    }
  }

  for (final folder in _workFolders) {
    await sweep(folder, (_) async => true);
  }
  await sweep(
    'imported',
    (entry) async => entry is File && entry.path.endsWith('.part'),
  );
  // `backup.json` is written last, before the PDF is replaced: without one,
  // the PDF was never changed and nothing can use the copy.
  await sweep(
    'backups',
    (entry) async =>
        entry is Directory &&
        !await File(p.join(entry.path, 'backup.json')).exists(),
  );
}
