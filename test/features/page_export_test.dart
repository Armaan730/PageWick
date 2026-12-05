import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pagewick/core/platform/document_source.dart';
import 'package:pagewick/features/reader/page_export.dart';

import '../helpers.dart';

/// Downloads that refuse every file.
class _FullDownloads extends FakeDocumentSource {
  @override
  Future<String> saveToDownloads(
    String path,
    String name, {
    required String mimeType,
  }) async => throw const DocumentAccessException(
    DocumentAccessFailure.noSpace,
    'full',
  );
}

void main() {
  test('the image is named after the document and the page', () {
    expect(
      pageImageName('field-guide-120.pdf', 12),
      'field-guide-120 - page 12.png',
    );
    expect(pageImageName('Notes.PDF', 3), 'Notes - page 3.png');
    expect(pageImageName('scan', 1), 'scan - page 1.png');
  });

  group('PageImageSaver', () {
    late Directory work;
    setUp(() => work = Directory.systemTemp.createTempSync('pagewick_export'));
    tearDown(() => work.deleteSync(recursive: true));

    test('renders the page and saves the PNG to Downloads', () async {
      final pdf = FakePdfService();
      final source = FakeDocumentSource();
      final saver = PageImageSaver(pdf: pdf, source: source, workDir: work);

      final name = await saver.save(
        FakePdfDocument(),
        displayName: 'book.pdf',
        page: 7,
      );

      expect(name, 'book - page 7.png');
      expect(pdf.renderedPages, [7]);
      expect(source.downloads['book - page 7.png'], pdf.pagePng);
      expect(work.listSync(), isEmpty, reason: 'scratch file deleted');
    });

    test('a page that cannot be drawn saves nothing', () async {
      final pdf = FakePdfService()..pagePng = null;
      final source = FakeDocumentSource();
      final saver = PageImageSaver(pdf: pdf, source: source, workDir: work);

      expect(
        await saver.save(FakePdfDocument(), displayName: 'b.pdf', page: 1),
        isNull,
      );
      expect(source.downloads, isEmpty);
    });

    test('when Downloads refuses, the error comes through and the scratch '
        'file is still deleted', () async {
      final saver = PageImageSaver(
        pdf: FakePdfService(),
        source: _FullDownloads(),
        workDir: work,
      );

      await expectLater(
        saver.save(FakePdfDocument(), displayName: 'b.pdf', page: 1),
        throwsA(isA<DocumentAccessException>()),
      );
      expect(work.listSync(), isEmpty);
    });
  });
}
