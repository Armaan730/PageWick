import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:pagewick/features/library/folder_listing.dart';
import 'package:pagewick/features/library/folder_view.dart';

void main() {
  late Directory root;

  setUp(
    () => root = Directory.systemTemp.createTempSync('pagewick_folder_test'),
  );
  tearDown(() => root.deleteSync(recursive: true));

  void file(String relative) => File(p.join(root.path, relative))
    ..createSync(recursive: true)
    ..writeAsStringSync('%PDF-1.4');
  void dir(String relative) =>
      Directory(p.join(root.path, relative)).createSync(recursive: true);

  test('lists folders and PDFs only, skipping hidden ones', () async {
    file('a.pdf');
    file('B.PDF');
    file('notes.txt');
    file('.secret.pdf');
    dir('Books');
    dir('.thumbnails');

    final names = (await listFolder(root.path)).map((e) => e.name).toSet();

    expect(names, {'a.pdf', 'B.PDF', 'Books'});
  });

  test('hides Android/data and Android/obb but not Android/media', () async {
    dir('Android/data');
    dir('Android/obb');
    dir('Android/media');

    final names = (await listFolder(p.join(root.path, 'Android')))
        .map((e) => e.name);

    expect(names, ['media']);
  });

  group('sortEntries', () {
    final entries = [
      FolderEntry(
        path: '/b.pdf',
        isDirectory: false,
        modified: DateTime(2026, 3),
      ),
      FolderEntry(
        path: '/A.pdf',
        isDirectory: false,
        modified: DateTime(2026, 1),
      ),
      FolderEntry(
        path: '/zeta',
        isDirectory: true,
        modified: DateTime(2026, 2),
      ),
      FolderEntry(
        path: '/alpha',
        isDirectory: true,
        modified: DateTime(2026, 4),
      ),
    ];
    List<String> names(FolderSort sort) =>
        sortEntries(entries, sort).map((e) => e.name).toList();

    test('by name: folders first, A→Z ignoring case', () {
      expect(names(FolderSort.name), ['alpha', 'zeta', 'A.pdf', 'b.pdf']);
    });

    test('by date: folders first, newest first', () {
      expect(names(FolderSort.date), ['alpha', 'zeta', 'b.pdf', 'A.pdf']);
    });
  });

  test('formatBytes', () {
    expect(formatBytes(512), '512 B');
    expect(formatBytes(1536), '1.5 KB');
    expect(formatBytes(25 * 1024 * 1024), '25 MB');
  });
}
