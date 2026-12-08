// Text recognition with the real ML Kit (PLAN.md Phase 12): the recogniser
// only exists on a device, so this isn't part of all_tests.dart.
//   flutter test integration_test/ocr_device_test.dart -d emulator-5554
//
// Each test draws a page of text, makes it a "scanned" PDF page (a JPEG and
// nothing else), recognises it, and checks the words come back where they
// were drawn, mapped back onto the page as the reader will draw highlights.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pagewick/core/pdf/pdf_service.dart';
import 'package:pagewick/core/platform/ocr_service.dart';
import 'package:pagewick/features/ocr/recognised_page.dart';
import 'package:pdfrx/pdfrx.dart';

/// The picture: A4 at 150 dpi.
const _width = 1240;
const _height = 1754;

const _lines = [
  'PageWick reads scanned pages',
  'The quick brown fox jumps over the lazy dog',
  'Invoice 2026-12-08 total 1,234.50',
];

/// Where each line's first word was drawn, in the upright picture's pixels.
final _firstWords = <String, Rect>{};

Future<Uint8List> _pageJpeg({required bool sideways}) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)
    ..drawRect(
      Rect.fromLTWH(0, 0, _width.toDouble(), _height.toDouble()),
      Paint()..color = Colors.white,
    );
  const style = TextStyle(color: Colors.black, fontSize: 40);
  for (final (i, line) in _lines.indexed) {
    final at = Offset(120, 200 + i * 120.0);
    TextPainter(
        text: TextSpan(text: line, style: style),
        textDirection: TextDirection.ltr,
      )
      ..layout()
      ..paint(canvas, at);
    final first = line.split(' ').first;
    final word = TextPainter(
      text: TextSpan(text: first, style: style),
      textDirection: TextDirection.ltr,
    )..layout();
    _firstWords[first] = at & word.size;
  }
  final picture = await recorder.endRecording().toImage(_width, _height);
  final rgba = (await picture.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  var image = img.Image.fromBytes(
    width: _width,
    height: _height,
    bytes: rgba.buffer,
    numChannels: 4,
  );
  // A page scanned sideways: stored turned a quarter anticlockwise, with a
  // /Rotate of 90 that turns it upright on screen.
  if (sideways) image = img.copyRotate(image, angle: -90);
  return img.encodeJpg(image, quality: 90);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  late Directory work;

  setUpAll(() async {
    await pdfrxFlutterInitialize();
    work = Directory.systemTemp.createTempSync('pagewick_ocr');
  });
  tearDownAll(() => work.deleteSync(recursive: true));

  Future<void> check({required bool sideways}) async {
    final ocr = AndroidOcr();
    expect(await ocr.isAvailable(), isTrue);
    final jpeg = await _pageJpeg(sideways: sideways);
    final document = await PdfDocument.createFromJpegData(
      jpeg,
      width: sideways ? 842 : 595,
      height: sideways ? 595 : 842,
      sourceName: 'ocr-test-$sideways',
    );
    try {
      if (sideways) {
        document.pages = [
          document.pages.first.rotatedBy(PdfPageRotation.clockwise90),
        ];
      }
      final page = document.pages.first;
      expect(page.width, closeTo(595, 1), reason: 'shown upright');

      final stopwatch = Stopwatch()..start();
      final result = await recognisePage(
        pdf: PdfrxPdfService(),
        ocr: ocr,
        document: document,
        pageNumber: 1,
        workDir: work,
      );
      debugPrint(
        'Recognised in ${stopwatch.elapsedMilliseconds} ms:\n'
        '${result.text}',
      );

      expect(result.text, contains('PageWick reads scanned pages'));
      expect(
        result.text,
        contains('The quick brown fox jumps over the lazy dog'),
      );
      expect(result.text, contains('1,234.50'));
      expect(work.listSync(), isEmpty);

      // Back onto the page as shown, in the picture's pixels: the reader
      // draws a highlight the same way.
      const shown = Size(_width + 0.0, _height + 0.0);
      for (final MapEntry(key: text, value: drawn) in _firstWords.entries) {
        final word = result.lines
            .expand((line) => line.words)
            .firstWhere((w) => w.text == text);
        final box = word.box.toRect(page: page, scaledPageSize: shown);
        expect(
          box.left,
          closeTo(drawn.left, 12),
          reason: '$text: $box, drawn $drawn',
        );
        expect(
          box.right,
          closeTo(drawn.right, 12),
          reason: '$text: $box, drawn $drawn',
        );
        // The painter's box has room above and below the letters.
        expect(
          box.center.dy,
          closeTo(drawn.center.dy, 15),
          reason: '$text: $box, drawn $drawn',
        );
        expect(box.height, lessThan(drawn.height + 5), reason: '$text: $box');
      }
    } finally {
      await document.dispose();
    }
  }

  testWidgets('a scanned page', (tester) async {
    await tester.runAsync(() => check(sideways: false));
  });

  testWidgets('a page scanned sideways and turned upright', (tester) async {
    await tester.runAsync(() => check(sideways: true));
  });
}
