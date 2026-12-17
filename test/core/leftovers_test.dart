import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pagewick/core/storage/leftovers.dart';
import 'package:pagewick/core/util/logger.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory storage;
  setUp(() => storage = Directory.systemTemp.createTempSync('pw_leftovers'));
  tearDown(() => storage.deleteSync(recursive: true));

  File file(String path) => File(p.join(storage.path, path))
    ..createSync(recursive: true)
    ..writeAsStringSync('x');

  Future<void> sweep({Duration after = Duration.zero}) => deleteLeftovers(
    storage,
    log: AppLogger(Directory(p.join(storage.path, 'logs'))),
    now: DateTime.now().add(after),
  );

  test('deletes old working files, and nothing else', () async {
    final gone = [
      file('combine/1-a.pdf'),
      file('export/new.pdf'),
      file('ocr/page-3.png'),
      file('save-work/copy.pdf'),
      file('backup-work/restore/library.sqlite'),
      file('imported/shared.pdf.part'),
      // Closed while the old version was being copied: no backup.json yet.
      file('backups/20261201-100000-000000/Book.pdf'),
    ];
    final kept = [
      file('imported/shared.pdf'),
      file('backups/20261202-100000-000000/Book.pdf'),
      file('backups/20261202-100000-000000/backup.json'),
      file('thumbs/a.png'),
      file('pagewick.sqlite'),
    ];

    await sweep(after: const Duration(days: 2));

    for (final f in gone) {
      expect(f.existsSync(), isFalse, reason: f.path);
    }
    for (final f in kept) {
      expect(f.existsSync(), isTrue, reason: f.path);
    }
  });

  test('leaves files in use now alone', () async {
    final working = file('save-work/copy.pdf');
    final backup = file('backups/20261202-100000-000000/Book.pdf');
    await sweep();
    expect(working.existsSync(), isTrue);
    expect(backup.existsSync(), isTrue);
  });

  test('nothing to do on a new phone', () async {
    await sweep();
    expect(storage.listSync(), isEmpty);
  });
}
