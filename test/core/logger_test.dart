import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:xpdf/core/util/logger.dart';

void main() {
  late Directory dir;

  setUp(() => dir = Directory.systemTemp.createTempSync('xpdf_log_test'));
  tearDown(() => dir.deleteSync(recursive: true));

  test('writes errors with their context and stack trace', () {
    final logger = AppLogger(dir);

    logger.error(StateError('boom'), StackTrace.current, context: 'test');

    final text = logger.currentFile.readAsStringSync();
    expect(text, contains('ERROR [test] Bad state: boom'));
    expect(text, contains('logger_test.dart'));
  });

  test('rolls over to xpdf.1.log when the file is full', () {
    final logger = AppLogger(dir, maxBytes: 100);

    for (var i = 0; i < 10; i++) {
      logger.info('line $i, long enough to fill the file quickly');
    }

    expect(logger.previousFile.existsSync(), isTrue);
    expect(logger.currentFile.lengthSync(), lessThan(200));
    expect(dir.listSync(), hasLength(2)); // never more than two files
  });
}
