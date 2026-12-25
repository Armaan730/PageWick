import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/gestures.dart' show kLongPressTimeout;
import 'package:flutter/semantics.dart' show SemanticsAction;
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:pagewick/app/parts/floating_dock.dart';
import 'package:pagewick/core/pdf/pdf_service.dart';
import 'package:pagewick/features/new_pdf/crop_screen.dart';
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

  /// Each page's quarter turns, in the order drawn.
  final turns = <int>[];

  /// Each page's crop, in the order drawn.
  final crops = <Rect>[];

  Future<JpegPage> call(
    PhotoPage page,
    PageSize size,
    PhotoQuality quality,
  ) async {
    calls.add((page.path, size, quality));
    turns.add(page.quarterTurns);
    crops.add(page.crop);
    if (unreadable.contains(page.path)) {
      throw const FormatException('not a picture');
    }
    final i = calls.length - 1;
    return JpegPage(Uint8List.fromList([i]), width: 100.0 + i, height: 200);
  }
}

/// 400 × 200, red on the left half and blue on the right.
img.Image _halves() {
  final image = img.Image(width: 400, height: 200);
  img.fillRect(
    image,
    x1: 0,
    y1: 0,
    x2: 199,
    y2: 199,
    color: img.ColorRgb8(200, 0, 0),
  );
  img.fillRect(
    image,
    x1: 200,
    y1: 0,
    x2: 399,
    y2: 199,
    color: img.ColorRgb8(0, 0, 200),
  );
  return image;
}

/// Matches a [Rect] with these sides, give or take rounding.
Matcher _rect(double left, double top, double right, double bottom) =>
    isA<Rect>()
        .having((r) => r.left, 'left', closeTo(left, 1e-9))
        .having((r) => r.top, 'top', closeTo(top, 1e-9))
        .having((r) => r.right, 'right', closeTo(right, 1e-9))
        .having((r) => r.bottom, 'bottom', closeTo(bottom, 1e-9));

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

    test('a page turns a quarter at a time, and its shape with it', () {
      const page = PhotoPage('a.jpg');
      expect(page.rotated().quarterTurns, 1);
      expect(page.rotated().rotated().rotated().rotated(), page);
      expect(page.shownSize(const Size(400, 200)), const Size(400, 200));
      expect(
        page.rotated().shownSize(const Size(400, 200)),
        const Size(200, 400),
      );
    });

    test('a cropped page keeps only its part, turned or not', () {
      const page = PhotoPage('a.jpg', crop: Rect.fromLTRB(0.25, 0, 0.75, 0.5));
      expect(page.isCropped, isTrue);
      expect(const PhotoPage('a.jpg').isCropped, isFalse);
      expect(
        page.cropIn(const Size(400, 200)),
        const Rect.fromLTRB(100, 0, 300, 100),
      );
      expect(page.shownSize(const Size(400, 200)), const Size(200, 100));
      final turned = page.rotated();
      expect(turned.crop, page.crop, reason: 'the same part of the photo');
      expect(turned.shownSize(const Size(400, 200)), const Size(100, 200));
      expect(
        turned.cropped(PhotoPage.fullCrop),
        const PhotoPage('a.jpg', quarterTurns: 1),
      );
    });

    test('a part of a picture turns with the picture', () {
      const part = Rect.fromLTRB(0.1, 0.2, 0.5, 0.6);
      // A quarter clockwise: the left side goes to the top.
      expect(turnPart(part, 1), _rect(0.4, 0.1, 0.8, 0.5));
      expect(turnPart(part, 2), _rect(0.5, 0.4, 0.9, 0.8));
      expect(turnPart(part, 0), part);
      for (final turns in [1, 2, 3]) {
        expect(
          turnPart(turnPart(part, turns), 4 - turns),
          _rect(0.1, 0.2, 0.5, 0.6),
        );
      }
      // The left half of a photo shown turned once is its bottom half.
      expect(
        turnPart(const Rect.fromLTRB(0, 0, 0.5, 1), 3),
        const Rect.fromLTRB(0, 0.5, 1, 1),
      );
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
    expect(
      photosPdfName(DateTime(2026, 12, 7, 8, 5), scan: true),
      'Scan 2026-12-07 08.05.pdf',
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
        [PhotoPage('a.jpg'), PhotoPage('b.jpg'), PhotoPage('c.jpg')],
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
          [PhotoPage('a.jpg'), PhotoPage('b.jpg'), PhotoPage('c.jpg')],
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
          PhotoPage(path),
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
        PhotoPage(path),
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
        PhotoPage(file.path),
        PageSize.a4,
        PhotoQuality.standard,
      );

      expect(page.width, closeTo(595.28, 0.01), reason: 'an upright page');
      final jpeg = img.decodeJpg(page.jpeg)!;
      expect(jpeg.height, 400, reason: 'the photo, upright, 1:1');
      expect(jpeg.width, 283, reason: 'with white either side');
    });

    test('a turned photo: the page turns with it, the photo too', () async {
      // Red on the left, blue on the right; a quarter turn clockwise puts
      // the red at the top.
      final path = _writePng(dir, 'halves.png', _halves());

      final page = await renderPhotoPage(
        PhotoPage(path, quarterTurns: 1),
        PageSize.a4,
        PhotoQuality.standard,
      );

      expect(page.width, closeTo(595.28, 0.01), reason: 'an upright page');
      final jpeg = img.decodeJpg(page.jpeg)!;
      expect(jpeg.height, 400);
      final top = jpeg.getPixel(141, 100);
      final bottom = jpeg.getPixel(141, 300);
      expect(top.r, greaterThan(150), reason: 'red at the top');
      expect(top.b, lessThan(60));
      expect(bottom.b, greaterThan(150), reason: 'blue at the bottom');
      expect(bottom.r, lessThan(60));
    });

    test('a cropped photo: only its part, on a page of its shape', () async {
      final path = _writePng(dir, 'halves.png', _halves());

      // The blue half, a square.
      final page = await renderPhotoPage(
        PhotoPage(path, crop: const Rect.fromLTRB(0.5, 0, 1, 1)),
        PageSize.fit,
        PhotoQuality.standard,
      );

      expect(page.width, closeTo(fitLongSide, 0.01));
      expect(page.height, closeTo(fitLongSide, 0.01));
      final jpeg = img.decodeJpg(page.jpeg)!;
      expect(jpeg.width, 200, reason: 'the half, 1:1');
      expect(jpeg.height, 200);
      for (final (x, y) in [(3, 3), (100, 100), (196, 196)]) {
        final pixel = jpeg.getPixel(x, y);
        expect(pixel.b, greaterThan(150), reason: 'blue at ($x, $y)');
        expect(pixel.r, lessThan(60), reason: 'no red at ($x, $y)');
      }
    });

    test('cropped and turned: the part kept is turned', () async {
      final path = _writePng(dir, 'halves.png', _halves());

      // The middle half (red on its left, blue on its right), turned a
      // quarter: red above blue, on an upright page.
      final page = await renderPhotoPage(
        PhotoPage(
          path,
          quarterTurns: 1,
          crop: const Rect.fromLTRB(0.25, 0, 0.75, 1),
        ),
        PageSize.fit,
        PhotoQuality.standard,
      );

      final jpeg = img.decodeJpg(page.jpeg)!;
      expect(jpeg.width, 200);
      expect(jpeg.height, 200);
      expect(jpeg.getPixel(100, 50).r, greaterThan(150), reason: 'red above');
      expect(jpeg.getPixel(100, 150).b, greaterThan(150), reason: 'blue below');
    });

    test('a file that is not a picture is an error', () async {
      final file = File('${dir.path}/notes.jpg')..writeAsStringSync('hello');
      await expectLater(
        renderPhotoPage(
          PhotoPage(file.path),
          PageSize.a4,
          PhotoQuality.standard,
        ),
        throwsA(anything),
      );
    });
  });

  group('the New PDF screen', () {
    const photos = ['/cache/photos/a.jpg', '/cache/photos/b.jpg'];

    testWidgets('New PDF picks photos and shows them as pages', (tester) async {
      final source = FakeDocumentSource()..pickedImages.add(photos);
      await pumpApp(tester, source: source);

      await tester.tap(find.byTooltip('New PDF'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Choose photos'));
      await tester.pumpAndSettle();

      expect(source.imagePicks, [true], reason: 'a fresh pick');
      expect(find.text('New PDF'), findsOneWidget);
      expect(find.text('2 photos'), findsOneWidget);
      expect(find.bySemanticsLabel('Page 2 of 2'), findsOneWidget);
    });

    testWidgets('choosing no photos stays home', (tester) async {
      final source = FakeDocumentSource();
      await pumpApp(tester, source: source);

      await tester.tap(find.byTooltip('New PDF'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Choose photos'));
      await tester.pumpAndSettle();

      expect(source.imagePicks, [true]);
      expect(find.text('New PDF'), findsNothing);
    });

    testWidgets('the page size and quality chosen are kept for next time', (
      tester,
    ) async {
      final source = FakeDocumentSource()..pickedImages.add(photos);
      final prefs = await pumpApp(tester, source: source);
      await tester.tap(find.byTooltip('New PDF'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Choose photos'));
      await tester.pumpAndSettle();

      await tester.tap(find.textContaining('standard quality'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Fit photo'));
      await tester.ensureVisible(find.text('Best'));
      await tester.tap(find.text('Best'));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Pages fit each photo, best quality'), findsOneWidget);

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
        prefsValues: {'onboardingDone': true, 'newPdfPageSize': 'a4'},
        photoPdfMaker: PhotoPdfMaker(
          pdf: FakePdfService(),
          source: source,
          workDir: work,
          render: render.call,
        ),
      );
      await tester.tap(find.byTooltip('New PDF'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Choose photos'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('A4 pages, standard quality'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Smaller'));
      await tester.tap(find.text('Smaller'));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      // Its name can be changed.
      await tester.tap(find.textContaining('Photos 20'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Receipts');
      await tester.pump();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Create'));
      await pumpUntilFound(tester, find.byType(OpenDocumentScreen));
      await tester.pump(const Duration(seconds: 1)); // the page transition

      expect(render.calls, [
        (photos[0], PageSize.a4, PhotoQuality.smaller),
        (photos[1], PageSize.a4, PhotoQuality.smaller),
      ]);
      expect(source.documents.keys.single, 'Receipts.pdf');
      expect(find.text('Create'), findsNothing, reason: 'replaced');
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
        photoPdfMaker: PhotoPdfMaker(
          pdf: FakePdfService(),
          source: source,
          workDir: work,
          render: _FakeRender(unreadable: {photos[1]}).call,
        ),
      );
      await tester.tap(find.byTooltip('New PDF'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Choose photos'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Create'));
      await pumpUntilFound(tester, find.textContaining("Photo 2 couldn't"));

      expect(find.text('1 selected'), findsOneWidget, reason: 'its tools');
      expect(find.byType(OpenDocumentScreen), findsNothing);
      expect(source.documents, isEmpty);
    });
  });

  group('editing the pages', () {
    const photos = [
      '/cache/photos/a.jpg',
      '/cache/photos/b.jpg',
      '/cache/photos/c.jpg',
    ];

    /// Opens New PDF with [photos]; returns the renderer, to see what
    /// Create PDF drew, and the platform, to pick more.
    Future<(_FakeRender, FakeDocumentSource)> open(WidgetTester tester) async {
      final source = FakeDocumentSource()..pickedImages.add(photos);
      final render = _FakeRender();
      final work = Directory.systemTemp.createTempSync('pagewick_new');
      addTearDown(() => work.deleteSync(recursive: true));
      await pumpApp(
        tester,
        source: source,
        photoPdfMaker: PhotoPdfMaker(
          pdf: FakePdfService(),
          source: source,
          workDir: work,
          render: render.call,
        ),
      );
      await tester.tap(find.byTooltip('New PDF'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Choose photos'));
      await tester.pumpAndSettle();
      return (render, source);
    }

    Finder pageTile(int n) => find.bySemanticsLabel(RegExp('^Page $n of'));

    Future<void> create(WidgetTester tester) async {
      await tester.tap(find.text('Create'));
      await pumpUntilFound(tester, find.byType(OpenDocumentScreen));
      await tester.pump(const Duration(seconds: 1));
    }

    testWidgets('tapping a page shows its tools; Stop selecting ends it', (
      tester,
    ) async {
      await open(tester);

      await tester.tap(pageTile(2));
      await tester.pumpAndSettle();
      expect(find.text('1 selected'), findsOneWidget);
      expect(find.text('Crop'), findsOneWidget);
      expect(find.text('Rotate'), findsOneWidget);
      expect(find.text('Add photos'), findsNothing);

      await tester.tap(find.byTooltip('Stop selecting'));
      await tester.pumpAndSettle();
      expect(find.text('Add photos'), findsOneWidget);
    });

    testWidgets('rotate and move: the PDF has them turned and in order', (
      tester,
    ) async {
      final (render, _) = await open(tester);

      await tester.tap(pageTile(3));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rotate'));
      await tester.tap(find.text('Rotate'));
      await tester.tap(find.text('Move'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('To the start'));
      await tester.pumpAndSettle();
      expect(find.text('Add photos'), findsOneWidget, reason: 'let go');
      await create(tester);

      expect(
        [for (final c in render.calls) c.$1],
        [photos[2], photos[0], photos[1]],
      );
      expect(render.turns, [2, 0, 0]);
    });

    testWidgets('several pages at once: turned, moved, removed and back', (
      tester,
    ) async {
      final (render, _) = await open(tester);
      await tester.tap(pageTile(2));
      await tester.tap(pageTile(3));
      await tester.pumpAndSettle();
      expect(find.text('2 selected'), findsOneWidget);
      expect(
        tester
            .widget<DockTool>(find.widgetWithText(DockTool, 'Crop'))
            .offReason,
        'Crop works on one photo at a time.',
      );
      await tester.tap(find.text('Rotate'));
      await tester.tap(find.text('Move'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('To the start'));
      await tester.pumpAndSettle();

      // b, c, a now: take out the first and the last.
      await tester.tap(pageTile(1));
      await tester.tap(pageTile(3));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove'));
      await tester.pumpAndSettle();
      expect(find.text('1 photo'), findsOneWidget);
      expect(find.text('2 pages removed'), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      await create(tester);

      expect(
        [for (final c in render.calls) c.$1],
        [photos[1], photos[2], photos[0]],
      );
      expect(render.turns, [1, 1, 0]);
    });

    testWidgets('hold and drag a page to move it', (tester) async {
      final (render, _) = await open(tester);

      final gesture = await tester.startGesture(tester.getCenter(pageTile(1)));
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 100));
      await gesture.moveTo(tester.getCenter(pageTile(3)));
      await tester.pump();
      await gesture.moveBy(const Offset(4, 4));
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();
      await create(tester);

      expect(
        [for (final c in render.calls) c.$1],
        [photos[1], photos[2], photos[0]],
      );
    });

    testWidgets('remove a page, and Undo puts it back', (tester) async {
      final (render, _) = await open(tester);

      await tester.tap(pageTile(2));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove'));
      await tester.pumpAndSettle();
      expect(find.text('2 photos'), findsOneWidget);
      expect(find.text('Page removed'), findsOneWidget);

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(find.text('3 photos'), findsOneWidget);
      await create(tester);
      expect([for (final c in render.calls) c.$1], photos);
    });

    testWidgets('remove every page: nothing to create', (tester) async {
      await open(tester);
      for (var i = 0; i < 3; i++) {
        await tester.tap(pageTile(1));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Remove'));
        await tester.pumpAndSettle();
      }

      expect(
        find.text('No photos left. Add some to make a PDF.'),
        findsOneWidget,
      );
      final button = tester.widget<MainButton>(find.byType(MainButton));
      expect(button.onPressed, isNull);
    });

    testWidgets('Add photos puts more at the end', (tester) async {
      final (render, source) = await open(tester);
      source.pickedImages.add(['/cache/photos/d.jpg']);

      await tester.tap(find.text('Add photos'));
      await tester.pumpAndSettle();

      expect(source.imagePicks, [true, false], reason: 'keeps the first pick');
      expect(find.text('4 photos'), findsOneWidget);
      await create(tester);
      expect(render.calls.last.$1, '/cache/photos/d.jpg');
    });

    testWidgets('a second tap while the picker opens does nothing', (
      tester,
    ) async {
      final (_, source) = await open(tester);
      source.pickedImages.add(['/cache/photos/d.jpg']);
      final hold = source.holdImages = Completer();

      await tester.tap(find.text('Add photos'));
      await tester.pump();
      await tester.tap(find.text('Add photos'));
      await tester.pump();
      hold.complete();
      await tester.pumpAndSettle();

      expect(source.imagePicks, [true, false]);
      expect(find.textContaining("Couldn't get the photos"), findsNothing);
      expect(find.text('4 photos'), findsOneWidget);
    });

    testWidgets('Back lets go of a page first, then asks before discarding', (
      tester,
    ) async {
      await open(tester);
      await tester.tap(pageTile(1));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rotate'));
      await tester.pumpAndSettle();

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Add photos'), findsOneWidget, reason: 'deselected');

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Discard these photos?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('New PDF'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();
      expect(find.text('New PDF'), findsNothing);
    });

    testWidgets('Back without changes just leaves', (tester) async {
      await open(tester);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Discard these photos?'), findsNothing);
      expect(find.text('New PDF'), findsNothing);
    });
  });

  group('cropping', () {
    late Directory dir;

    /// Opens New PDF with the red and blue halves (400 × 200) and a plain
    /// photo, and returns the renderer, to see what Create PDF drew.
    Future<_FakeRender> open(WidgetTester tester) async {
      dir = Directory.systemTemp.createTempSync('pagewick_crop');
      addTearDown(() {
        if (dir.existsSync()) dir.deleteSync(recursive: true);
      });
      final photos = [
        _writePng(dir, 'halves.png', _halves()),
        _writePng(dir, 'plain.png', img.Image(width: 300, height: 400)),
      ];
      final source = FakeDocumentSource()..pickedImages.add(photos);
      final render = _FakeRender();
      await pumpApp(
        tester,
        source: source,
        photoPdfMaker: PhotoPdfMaker(
          pdf: FakePdfService(),
          source: source,
          workDir: dir,
          render: render.call,
        ),
      );
      await tester.tap(find.byTooltip('New PDF'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Choose photos'));
      await tester.pumpAndSettle();
      return render;
    }

    Finder pageTile(int n) => find.bySemanticsLabel(RegExp('^Page $n of'));

    /// The photo on the crop screen, as shown (turned or not).
    final shownPhoto = find.descendant(
      of: find.byType(CropScreen),
      matching: find.byType(RotatedBox),
    );

    Future<void> openCrop(WidgetTester tester, int page) async {
      await tester.tap(pageTile(page));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Crop'));
      await tester.pumpAndSettle();
      // The photo is read from the file for real.
      await pumpUntilFound(tester, shownPhoto);
      await tester.pumpAndSettle();
    }

    /// Done on the crop screen, then on the page, then Create PDF.
    Future<void> finish(WidgetTester tester) async {
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Stop selecting'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Create'));
      await pumpUntilFound(tester, find.byType(OpenDocumentScreen));
      await tester.pump(const Duration(seconds: 1));
    }

    testWidgets('drag a corner and an edge: the PDF has only that part', (
      tester,
    ) async {
      final render = await open(tester);
      await openCrop(tester, 1);
      expect(find.text('Crop photo'), findsOneWidget);
      final photo = tester.getRect(shownPhoto);

      // The top left corner to the middle of the top...
      await tester.dragFrom(
        photo.topLeft + const Offset(2, 2),
        Offset(photo.width / 2, 0),
      );
      await tester.pumpAndSettle();
      // ...and the bottom edge (its middle is now three quarters across)
      // a quarter of the way up.
      await tester.dragFrom(
        Offset(photo.left + photo.width * 0.75, photo.bottom - 2),
        Offset(0, -photo.height / 4),
      );
      await tester.pumpAndSettle();
      await finish(tester);

      expect(render.crops, [_rect(0.5, 0, 1, 0.75), PhotoPage.fullCrop]);
    });

    testWidgets('drag inside to move the frame; it stays on the photo', (
      tester,
    ) async {
      final render = await open(tester);
      await openCrop(tester, 1);
      final photo = tester.getRect(shownPhoto);

      // The top edge halfway down, then the frame all the way up and more.
      await tester.dragFrom(
        photo.topCenter + const Offset(0, 2),
        Offset(0, photo.height / 2),
      );
      await tester.pumpAndSettle();
      await tester.dragFrom(
        photo.center + Offset(0, photo.height / 4),
        Offset(0, -photo.height),
      );
      await tester.pumpAndSettle();
      await finish(tester);

      expect(render.crops.first, _rect(0, 0, 1, 0.5));
    });

    testWidgets('Reset takes the frame back to the whole photo; Back keeps '
        'the crop as it was', (tester) async {
      final render = await open(tester);
      await openCrop(tester, 1);
      final photo = tester.getRect(shownPhoto);
      await tester.dragFrom(
        photo.centerRight - const Offset(2, 0),
        Offset(-photo.width / 2, 0),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();

      // Again: Reset, then Back instead of Done.
      await tester.tap(find.text('Crop'));
      await pumpUntilFound(tester, shownPhoto);
      await tester.pumpAndSettle();
      final reset = find.widgetWithText(TextButton, 'Reset');
      expect(tester.widget<TextButton>(reset).onPressed, isNotNull);
      await tester.tap(reset);
      await tester.pumpAndSettle();
      expect(tester.widget<TextButton>(reset).onPressed, isNull);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(CropScreen), findsNothing);
      await tester.tap(find.byTooltip('Stop selecting'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Create'));
      await pumpUntilFound(tester, find.byType(OpenDocumentScreen));
      await tester.pump(const Duration(seconds: 1));

      expect(render.crops.first, _rect(0, 0, 0.5, 1));
    });

    testWidgets('a turned page is cropped as it is shown', (tester) async {
      final render = await open(tester);
      await tester.tap(pageTile(1));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rotate'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Crop'));
      await pumpUntilFound(tester, shownPhoto);
      await tester.pumpAndSettle();
      final photo = tester.getRect(shownPhoto);
      expect(photo.height, greaterThan(photo.width), reason: 'shown turned');

      // Keep the right half of what's shown...
      await tester.dragFrom(
        photo.centerLeft + const Offset(2, 0),
        Offset(photo.width / 2, 0),
      );
      await tester.pumpAndSettle();
      await finish(tester);

      // ...which, turned back, is the top half of the photo.
      expect(render.turns.first, 1);
      expect(render.crops.first, _rect(0, 0, 1, 0.5));
    });

    testWidgets('with TalkBack, each edge is adjusted by swiping', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final render = await open(tester);
      await openCrop(tester, 1);

      final top = find.semantics.byLabel('Top edge');
      expect(
        tester.getSemantics(find.bySemanticsLabel('Top edge')),
        isSemantics(
          label: 'Top edge',
          value: '0% cut off',
          increasedValue: '2% cut off',
          hasIncreaseAction: true,
        ),
      );
      for (var i = 0; i < 5; i++) {
        tester.semantics.performAction(top, SemanticsAction.increase);
        await tester.pump();
      }
      expect(
        tester.getSemantics(find.bySemanticsLabel('Top edge')),
        isSemantics(value: '10% cut off'),
      );
      await finish(tester);

      expect(render.crops.first, _rect(0, 0.1, 1, 1));
      semantics.dispose();
    });
  });

  group('scanning', () {
    const scanned = ['/cache/photos/Scan.jpg', '/cache/photos/Scan (1).jpg'];

    Future<(FakeScanner, FakeDocumentSource)> start(
      WidgetTester tester, {
      bool available = true,
    }) async {
      final scanner = FakeScanner(available: available);
      final source = FakeDocumentSource();
      final work = Directory.systemTemp.createTempSync('pagewick_scan');
      addTearDown(() => work.deleteSync(recursive: true));
      await pumpApp(
        tester,
        source: source,
        scanner: scanner,
        photoPdfMaker: PhotoPdfMaker(
          pdf: FakePdfService(),
          source: source,
          workDir: work,
          render: _FakeRender().call,
        ),
      );
      return (scanner, source);
    }

    testWidgets('a PDF made from a scan is called "Scan …"', (tester) async {
      final (scanner, source) = await start(tester);
      scanner.scans.add(scanned);
      await tester.tap(find.byTooltip('New PDF'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Scan with camera'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Create'));
      await pumpUntilFound(tester, find.byType(OpenDocumentScreen));
      await tester.pump(const Duration(seconds: 1));

      expect(source.documents.keys.single, startsWith('Scan 20'));
    });

    testWidgets('New PDF offers the scanner; scanned pages become pages', (
      tester,
    ) async {
      final (scanner, source) = await start(tester);
      scanner.scans.add(scanned);

      await tester.tap(find.byTooltip('New PDF'));
      await tester.pumpAndSettle();
      expect(find.text('Choose photos'), findsOneWidget);
      await tester.tap(find.text('Scan with camera'));
      await tester.pumpAndSettle();

      expect(scanner.calls, [true], reason: 'a fresh scan');
      expect(source.imagePicks, isEmpty);
      expect(find.text('2 photos'), findsOneWidget);
    });

    testWidgets('Choose photos in the menu opens the photo picker', (
      tester,
    ) async {
      final (scanner, source) = await start(tester);
      source.pickedImages.add(scanned);

      await tester.tap(find.byTooltip('New PDF'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Choose photos'));
      await tester.pumpAndSettle();

      expect(source.imagePicks, [true]);
      expect(scanner.calls, isEmpty);
      expect(find.text('2 photos'), findsOneWidget);
    });

    testWidgets('Scan more pages adds them at the end', (tester) async {
      final (scanner, source) = await start(tester);
      source.pickedImages.add(['/cache/photos/a.jpg']);
      scanner.scans.add(scanned);
      await tester.tap(find.byTooltip('New PDF'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Choose photos'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Scan more'));
      await tester.pumpAndSettle();

      expect(scanner.calls, [false], reason: 'keeps the photos so far');
      expect(find.text('3 photos'), findsOneWidget);
    });

    testWidgets('a second tap while the scanner opens does nothing', (
      tester,
    ) async {
      final (scanner, source) = await start(tester);
      source.pickedImages.add(['/cache/photos/a.jpg']);
      scanner.scans.add(scanned);
      await tester.tap(find.byTooltip('New PDF'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Choose photos'));
      await tester.pumpAndSettle();
      final hold = scanner.hold = Completer();

      await tester.tap(find.text('Scan more'));
      await tester.pump();
      await tester.tap(find.text('Scan more'));
      await tester.pump();
      hold.complete();
      await tester.pumpAndSettle();

      expect(scanner.calls, [false]);
      expect(find.textContaining("The scanner couldn't start"), findsNothing);
      expect(find.text('3 photos'), findsOneWidget);
    });

    testWidgets('a scanner that cannot start says so, and nothing opens', (
      tester,
    ) async {
      final (scanner, _) = await start(tester);
      scanner.fails = true;

      await tester.tap(find.byTooltip('New PDF'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Scan with camera'));
      await tester.pumpAndSettle();

      expect(find.textContaining("The scanner couldn't start"), findsOneWidget);
      expect(find.text('Create'), findsNothing);
    });

    testWidgets(
      'without the scanner: no Scan in the menu, no Scan more pages',
      (tester) async {
        final (_, source) = await start(tester, available: false);
        source.pickedImages.add(scanned);

        await tester.tap(find.byTooltip('New PDF'));
        await tester.pumpAndSettle();
        expect(find.text('Scan with camera'), findsNothing);
        expect(find.text('Combine PDFs'), findsOneWidget);
        await tester.tap(find.text('Choose photos'));
        await tester.pumpAndSettle();

        expect(source.imagePicks, [true]);
        expect(find.text('Scan more'), findsNothing);
      },
    );
  });
}
