import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:xpdf/core/platform/document_source.dart';
import 'package:xpdf/core/storage/tables.dart';
import 'package:xpdf/features/opening/obtain_path.dart';

import '../helpers.dart';

void main() {
  const shared = IncomingFile(uri: 'content://gmail/attachment/1');

  group('obtainPath', () {
    test('opens in place when the bridge finds a real path', () async {
      final source = FakeDocumentSource(resolvedPath: '/storage/emulated/0/a.pdf');

      final result = await obtainPath(shared, source);

      expect(result.path, '/storage/emulated/0/a.pdf');
      expect(result.sourceKind, SourceKind.path);
      expect(source.imports, 0);
    });

    test('imports a copy when there is no real path', () async {
      final source = FakeDocumentSource();

      final result = await obtainPath(shared, source);

      expect(result.path, '/data/imported/shared.pdf');
      expect(result.sourceKind, SourceKind.imported);
      expect(source.imports, 1);
    });

    test('imports without All files access, even if a path exists', () async {
      final source = FakeDocumentSource(
        access: false,
        resolvedPath: '/storage/emulated/0/a.pdf',
      );

      final result = await obtainPath(shared, source);

      expect(result.sourceKind, SourceKind.imported);
    });

    test('passes on import failures', () {
      final source = FakeDocumentSource(
        importError: const DocumentAccessException(DocumentAccessFailure.noSpace),
      );

      expect(
        obtainPath(shared, source),
        throwsA(
          isA<DocumentAccessException>().having(
            (e) => e.failure,
            'failure',
            DocumentAccessFailure.noSpace,
          ),
        ),
      );
    });
  });

  group('looksLikePdf', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('xpdf_header_test'));
    tearDown(() => dir.deleteSync(recursive: true));

    Future<bool> check(List<int> bytes) {
      final file = File(p.join(dir.path, 'f'))..writeAsBytesSync(bytes);
      return looksLikePdf(file.path);
    }

    test('true for a file that starts with %PDF-', () async {
      expect(await check('%PDF-1.7\n...'.codeUnits), isTrue);
    });

    test('true when a little junk comes before %PDF-', () async {
      expect(await check([...List.filled(100, 0), ...'%PDF-1.4'.codeUnits]), isTrue);
    });

    test('false for other files', () async {
      expect(await check('Just some text, not a PDF'.codeUnits), isFalse);
      expect(await check([]), isFalse);
    });

    test('the sample "not-really-a.pdf" is not a PDF', () async {
      expect(await looksLikePdf('test_assets/not-really-a.pdf'), isFalse);
      expect(await looksLikePdf('test_assets/field-guide-120.pdf'), isTrue);
    });
  });
}
