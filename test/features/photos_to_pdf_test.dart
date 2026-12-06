import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pagewick/core/pdf/pdf_service.dart';
import 'package:pagewick/features/new_pdf/page_setup.dart';
import 'package:pagewick/features/new_pdf/photo_pdf_maker.dart';
import 'package:pagewick/features/opening/open_document_screen.dart';

import '../helpers.dart';

/// Stands in for [renderPhotoPage]: page i is one byte, i, and 100 + i
/// points wide. Photos named in [unreadable] throw.
class _FakeRender {
  _FakeRender({this.unreadable = const {}});

  final Set<String> unreadable;
  final calls = <(String, PageSize, PhotoQuality)>[];

  Future<JpegPage> call(
    String path,
    PageSize size,
    PhotoQuality quality,
  ) async {
    calls.add((path, size, quality));
    if (unreadable.contains(path)) throw const FormatException('not a picture');
    final i = calls.length - 1;
    return JpegPage(Uint8List.fromList([i]), width: 100.0 + i, height: 200);
  }
}

String _writePng(Directory dir, String name, img.Image image) {
  final file = File('${dir.path}/$name')
    ..writeAsBytesSync(img.encodePng(image));
  return file.path;
}

void main() {
  group('page layout', () {
    test('A4: a portrait photo as large as fits, centred', () {
      final layout = layoutPage(const Size(1000, 2000), PageSize.a4);
      expect(layout.page, PageSize.a4.paper);
      expect(layout.image.top, 0);
      expect(layout.image.height, closeTo(841.89, 0.01));
      expect(layout.image.width, closeTo(420.945, 0.01));
      expect(layout.image.left, closeTo((595.28 - 420.945) / 2, 0.01));
    });

    test('a landscape photo turns the page sideways', () {
      final layout = layoutPage(const Size(4000, 3000), PageSize.letter);
      expect(layout.page, const Size(792, 612));
      expect(layout.image.left, 0);
      expect(layout.image.width, closeTo(792, 0.01));
      expect(layout.image.height, closeTo(594, 0.01));
      expect(layout.image.top, closeTo(9, 0.01));
    });

    test('a square photo stays on an upright page', () {
      final layout = layoutPage(const Size(500, 500), PageSize.a4);
      expect(layout.page, PageSize.a4.paper);
      expect(layout.image.width, closeTo(595.28, 0.01));
      expect(layout.image.top, closeTo((841.89 - 595.28) / 2, 0.01));
    });

    test('Fit photo: the page is the photo, its long side as long as A4', () {
      final layout = layoutPage(const Size(3000, 1000), PageSize.fit);
      expect(layout.page.width, closeTo(841.89, 0.01));
      expect(layout.page.height, closeTo(280.63, 0.01));
      expect(layout.image, Offset.zero & layout.page);
    });

    test('pixels per point: the quality, but never enlarging the photo', () {
      final layout = layoutPage(const Size(1000, 1000), PageSize.fit);
      expect(
        pixelsPerPoint(layout, PhotoQuality.standard, 4000),
        closeTo(200 / 72, 1e-9),
      );
      // 1000 px across an 842-point-wide picture: fewer than 200 dpi needs.
      expect(
        pixelsPerPoint(layout, PhotoQuality.standard, 1000),
        closeTo(1000 / 841.89, 1e-9),
      );
    });

    test('photos are decoded only as large as the longest page side needs', () {
      expect(maxPhotoSide(PhotoQuality.smaller), 1754);
      expect(maxPhotoSide(PhotoQuality.standard), 2339);
      expect(maxPhotoSide(PhotoQuality.best), 3508);
    });

    test('Letter where it is used, A4 everywhere else', () {
      expect(defaultPageSize('US'), PageSize.letter);
      expect(defaultPageSize('CA'), PageSize.letter);
      expect(defaultPageSize('IN'), PageSize.a4);
      expect(defaultPageSize('GB'), PageSize.a4);
      expect(defaultPageSize(null), PageSize.a4);
    });
  });

  test('the PDF is named after when it was made', () {
    expect(
      photosPdfName(DateTime(2026, 12, 6, 18, 49)),
      'Photos 2026-12-06 18.49.pdf',
    );
  });

  group('PhotoPdfMaker', () {
    late Directory work;
    setUp(() => work = Directory.systemTemp.createTempSync('pagewick_new'));
    tearDown(() => work.deleteSync(recursive: true));

    test('one page per photo, in order, saved to Documents', () async {
      final pdf = FakePdfService();
      final source = FakeDocumentSource();
      final render = _FakeRender();
      final maker = PhotoPdfMaker(
        pdf: pdf,
        source: source,
        workDir: work,
        render: render.call,
      );
      final progress = <int>[];

      final path = await maker.make(
        ['a.jpg', 'b.jpg', 'c.jpg'],
        size: PageSize.letter,
        quality: PhotoQuality.best,
        name: 'Photos.pdf',
        onProgress: progress.add,
      );

      expect(path, '/storage/emulated/0/Documents/PageWick/Photos.pdf');
      expect(render.calls, [
        ('a.jpg', PageSize.letter, PhotoQuality.best),
        ('b.jpg', PageSize.letter, PhotoQuality.best),
        ('c.jpg', PageSize.letter, PhotoQuality.best),
      ]);
      expect([for (final p in pdf.jpegPdfs.single) p.width], [100, 101, 102]);
      expect(progress, [0, 1, 2, 3]);
      expect(source.documents.keys, ['Photos.pdf']);
      expect(work.listSync(), isEmpty, reason: 'scratch PDF deleted');
    });

    test('a photo that cannot be read stops it, and says which', () async {
      final source = FakeDocumentSource();
      final maker = PhotoPdfMaker(
        pdf: FakePdfService(),
        source: source,
        workDir: work,
        render: _FakeRender(unreadable: {'b.jpg'}).call,
      );

      await expectLater(
        maker.make(
          ['a.jpg', 'b.jpg', 'c.jpg'],
          size: PageSize.a4,
          quality: PhotoQuality.standard,
          name: 'x.pdf',
        ),
        throwsA(isA<PhotoUnreadable>().having((e) => e.index, 'index', 1)),
      );
      expect(source.documents, isEmpty);
      expect(work.listSync(), isEmpty);
    });
  });

  // The real decoding and drawing: Flutter's image decoder runs in tests too.
  group('renderPhotoPage', () {
    late Directory dir;
    setUpAll(TestWidgetsFlutterBinding.ensureInitialized);
    setUp(() => dir = Directory.systemTemp.createTempSync('pagewick_photo'));
    tearDown(() => dir.deleteSync(recursive: true));

    test(
      'a small landscape photo: sideways page, photo 1:1 on white',
      () async {
        final path = _writePng(
          dir,
          'red.png',
          img.Image(width: 400, height: 200)..clear(img.ColorRgb8(200, 0, 0)),
        );

        final page = await renderPhotoPage(
          path,
          PageSize.a4,
          PhotoQuality.standard,
        );

        expect(page.width, closeTo(841.89, 0.01));
        expect(page.height, closeTo(595.28, 0.01));
        final jpeg = img.decodeJpg(page.jpeg)!;
        // 400 px is fewer than 200 dpi needs, so it isn't blown up.
        expect(jpeg.width, 400);
        expect(jpeg.height, 283);
        final middle = jpeg.getPixel(200, 141);
        expect(middle.r, greaterThan(150));
        expect(middle.g, lessThan(60));
        final corner = jpeg.getPixel(2, 2);
        expect(corner.r, greaterThan(240), reason: 'white above the photo');
        expect(corner.g, greaterThan(240));
      },
    );

    test('a large photo is drawn at the quality, not its own size', () async {
      final path = _writePng(
        dir,
        'big.png',
        img.Image(width: 2400, height: 1600)..clear(img.ColorRgb8(0, 0, 200)),
      );

      final page = await renderPhotoPage(
        path,
        PageSize.fit,
        PhotoQuality.smaller,
      );

      final jpeg = img.decodeJpg(page.jpeg)!;
      expect(jpeg.width, maxPhotoSide(PhotoQuality.smaller));
      expect(jpeg.height, closeTo(1754 * 2 / 3, 1));
    });

    test('a photo is turned upright the way the camera recorded', () async {
      // Phones save a portrait photo as a landscape image plus an EXIF note
      // saying "turn me 90° clockwise".
      final image = img.Image(width: 400, height: 200)
        ..clear(img.ColorRgb8(0, 150, 0));
      image.exif.imageIfd.orientation = 6;
      final file = File('${dir.path}/upright.jpg')
        ..writeAsBytesSync(img.encodeJpg(image));

      final page = await renderPhotoPage(
        file.path,
        PageSize.a4,
        PhotoQuality.standard,
      );

      expect(page.width, closeTo(595.28, 0.01), reason: 'an upright page');
      final jpeg = img.decodeJpg(page.jpeg)!;
      expect(jpeg.height, 400, reason: 'the photo, upright, 1:1');
      expect(jpeg.width, 283, reason: 'with white either side');
    });

    test('a file that is not a picture is an error', () async {
      final file = File('${dir.path}/notes.jpg')..writeAsStringSync('hello');
      await expectLater(
        renderPhotoPage(file.path, PageSize.a4, PhotoQuality.standard),
        throwsA(anything),
      );
    });
  });

  group('the New PDF screen', () {
    const photos = ['/cache/photos/a.jpg', '/cache/photos/b.jpg'];

    testWidgets('New PDF picks photos and shows them as pages', (tester) async {
      final source = FakeDocumentSource()..pickedImages.add(photos);
      await pumpApp(tester, source: source, startOnFolders: false);

      await tester.tap(find.byTooltip('New PDF from photos'));
      await tester.pumpAndSettle();

      expect(source.imagePicks, [true], reason: 'a fresh pick');
      expect(find.text('New PDF'), findsOneWidget);
      expect(find.text('2 pages'), findsOneWidget);
      expect(find.bySemanticsLabel('Page 2 of 2'), findsOneWidget);
    });

    testWidgets('choosing no photos stays home', (tester) async {
      final source = FakeDocumentSource();
      await pumpApp(tester, source: source, startOnFolders: false);

      await tester.tap(find.byTooltip('New PDF from photos'));
      await tester.pumpAndSettle();

      expect(source.imagePicks, [true]);
      expect(find.text('New PDF'), findsNothing);
    });

    testWidgets('the page size and quality chosen are kept for next time', (
      tester,
    ) async {
      final source = FakeDocumentSource()..pickedImages.add(photos);
      final prefs = await pumpApp(
        tester,
        source: source,
        startOnFolders: false,
      );
      await tester.tap(find.byTooltip('New PDF from photos'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Fit photo'));
      await tester.tap(find.text('Best'));
      await tester.pumpAndSettle();

      expect(prefs.getString('newPdfPageSize'), 'fit');
      expect(prefs.getString('newPdfQuality'), 'best');
    });

    testWidgets('Create PDF makes it with the choices and opens it', (
      tester,
    ) async {
      final source = FakeDocumentSource()..pickedImages.add(photos);
      final render = _FakeRender();
      final work = Directory.systemTemp.createTempSync('pagewick_new');
      addTearDown(() => work.deleteSync(recursive: true));
      await pumpApp(
        tester,
        source: source,
        startOnFolders: false,
        prefsValues: {'onboardingDone': true, 'newPdfPageSize': 'a4'},
        photoPdfMaker: PhotoPdfMaker(
          pdf: FakePdfService(),
          source: source,
          workDir: work,
          render: render.call,
        ),
      );
      await tester.tap(find.byTooltip('New PDF from photos'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Smaller'));
      await tester.tap(find.text('Create PDF'));
      await pumpUntilFound(tester, find.byType(OpenDocumentScreen));
      await tester.pump(const Duration(seconds: 1)); // the page transition

      expect(render.calls, [
        (photos[0], PageSize.a4, PhotoQuality.smaller),
        (photos[1], PageSize.a4, PhotoQuality.smaller),
      ]);
      expect(source.documents.keys.single, startsWith('Photos '));
      expect(find.text('Create PDF'), findsNothing, reason: 'replaced');
    });

    testWidgets('a photo that cannot be read is named, and nothing opens', (
      tester,
    ) async {
      final source = FakeDocumentSource()..pickedImages.add(photos);
      final work = Directory.systemTemp.createTempSync('pagewick_new');
      addTearDown(() => work.deleteSync(recursive: true));
      await pumpApp(
        tester,
        source: source,
        startOnFolders: false,
        photoPdfMaker: PhotoPdfMaker(
          pdf: FakePdfService(),
          source: source,
          workDir: work,
          render: _FakeRender(unreadable: {photos[1]}).call,
        ),
      );
      await tester.tap(find.byTooltip('New PDF from photos'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Create PDF'));
      await pumpUntilFound(tester, find.textContaining("Photo 2 couldn't"));

      expect(find.text('Create PDF'), findsOneWidget);
      expect(find.byType(OpenDocumentScreen), findsNothing);
      expect(source.documents, isEmpty);
    });
  });
}
