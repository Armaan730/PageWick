import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pagewick/core/util/file_hash.dart';

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('pagewick_hash_test'));
  tearDown(() => dir.deleteSync(recursive: true));

  File write(String name, List<int> bytes) =>
      File('${dir.path}/$name')..writeAsBytesSync(bytes);

  test('matches the published SHA-256 of "abc"', () async {
    final file = write('abc', 'abc'.codeUnits);

    expect(
      await sha256OfFile(file.path),
      'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
    );
  });

  test('same bytes give the same hash, whatever the name', () async {
    final a = write('a.pdf', List.generate(300000, (i) => i % 251));
    final b = write('renamed copy.pdf', List.generate(300000, (i) => i % 251));

    expect(await sha256OfFile(a.path), await sha256OfFile(b.path));
  });

  test('one changed byte changes the hash', () async {
    final a = write('a', [1, 2, 3]);
    final b = write('b', [1, 2, 4]);

    expect(await sha256OfFile(a.path), isNot(await sha256OfFile(b.path)));
  });
}
