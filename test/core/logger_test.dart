import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pagewick/core/util/logger.dart';

void main() {
  late Directory dir;

  setUp(() => dir = Directory.systemTemp.createTempSync('pagewick_log_test'));
  tearDown(() => dir.deleteSync(recursive: true));

  test('writes errors with their context and stack trace', () {
    final logger = AppLogger(dir);

    logger.error(StateError('boom'), StackTrace.current, context: 'test');

    final text = logger.currentFile.readAsStringSync();
    expect(text, contains('ERROR [test] Bad state: boom'));
    expect(text, contains('logger_test.dart'));
  });

  test('rolls over to pagewick.1.log when the file is full', () {
    final logger = AppLogger(dir, maxBytes: 100);

    for (var i = 0; i < 10; i++) {
      logger.info('line $i, long enough to fill the file quickly');
    }

    expect(logger.previousFile.existsSync(), isTrue);
    expect(logger.currentFile.lengthSync(), lessThan(200));
    expect(dir.listSync(), hasLength(2)); // never more than two files
  });

  group('redactPaths', () {
    test('cuts file locations down to the file name', () {
      expect(
        redactPaths('Opening /storage/emulated/0/Download/Taxes/2025.pdf now'),
        'Opening …/2025.pdf now',
      );
      expect(
        redactPaths(
          '(/data/user/0/com.armaan730.pagewick/files/imported/report.pdf)',
        ),
        '(…/report.pdf)',
      );
    });

    test('folders with spaces in their names stay hidden', () {
      expect(
        redactPaths('Opening /storage/emulated/0/My Taxes/2025 final.pdf'),
        'Opening …/2025 final.pdf',
      );
      expect(
        redactPaths(
          "PathNotFoundException: path = '/storage/emulated/0/Bank Statements"
          "/May.pdf' (OS Error: No such file or directory, errno = 2)",
        ),
        "PathNotFoundException: path = '…/May.pdf' "
        '(OS Error: No such file or directory, errno = 2)',
      );
    });

    test('file:// links to a file are cut down too', () {
      expect(
        redactPaths('open file:///storage/emulated/0/Medical/scan.pdf'),
        'open …/scan.pdf',
      );
    });

    test("Windows' folders have the user's name, so they go too", () {
      expect(
        redactPaths(
          r"Cannot open file, path = 'C:\Users\Some One\Taxes\2025.pdf' (OS",
        ),
        "Cannot open file, path = '…/2025.pdf' (OS",
      );
      expect(
        redactPaths('file:///C:/Users/Some/a.pdf and more'),
        '…/a.pdf and more',
      );
      expect(redactPaths(r'\\pc\share\b.pdf'), '…/b.pdf');
      expect(redactPaths('saved: 12, error: none'), 'saved: 12, error: none');
    });

    test('keeps only the app part of content:// links', () {
      expect(
        redactPaths('uri=content://com.whatsapp.provider.media/item/123'),
        'uri=content://com.whatsapp.provider.media/…',
      );
    });

    test('leaves stack traces and other text alone', () {
      const line =
          '#0 main (package:pagewick/main.dart:12:3) file:///C:/x/a.dart';
      expect(redactPaths(line), line);
    });

    test('the log file never holds the full path', () {
      final logger = AppLogger(dir);
      logger.info('open /sdcard/Private/medical.pdf');
      final text = logger.currentFile.readAsStringSync();
      expect(text, contains('…/medical.pdf'));
      expect(text, isNot(contains('Private')));
    });
  });
}
