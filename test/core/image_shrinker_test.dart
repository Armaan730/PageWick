import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pagewick/core/pdf/image_shrinker.dart';
import 'package:pagewick/core/pdf/saved_images.dart';
import 'package:pagewick/core/pdf/text_layer_writer.dart'
    show ChangingNotAllowed;
import 'package:path/path.dart' as p;
import 'package:pdfrx/pdfrx.dart';

void main() {
  late Directory dir;

  setUp(() async {
    await pdfrxInitialize();
    dir = Directory.systemTemp.createTempSync('pagewick_shrink');
  });
  tearDown(() => dir.deleteSync(recursive: true));

  Future<PdfShrinker> open(String name, {String? password}) => openPdfShrinker(
    'test_assets/$name',
    workPath: p.join(dir.path, 'work'),
    password: password,
  );

  /// Shrinks a sample; its size before and after, and the copy.
  Future<(int, int, PdfDocument)> shrink(
    String name, {
    int dpi = 150,
    String? password,
  }) async {
    final out = p.join(dir.path, 'out.pdf');
    final shrinker = await open(name, password: password);
    final after = await shrinker.write(out, ShrinkLevel(dpi, 60));
    await shrinker.dispose();
    expect(dir.listSync(), hasLength(1), reason: 'no working file left');
    expect(File(out).lengthSync(), after);
    // Without a password, also when the original has one.
    final copy = await PdfDocument.openFile(out);
    addTearDown(copy.dispose);
    return (shrinker.bytesBefore, after, copy);
  }

  Future<Uint8List> drawn(PdfPage page) async {
    final image = await page.render(
      width: page.width.round(),
      height: page.height.round(),
      backgroundColor: 0xFFFFFFFF,
    );
    return image!.pixels;
  }

  /// How far apart the pixels of two pages are: on average, and at most.
  (double, int) apart(Uint8List a, Uint8List b) {
    expect(a.length, b.length);
    var sum = 0, most = 0;
    for (var i = 0; i < a.length; i++) {
      final by = (a[i] - b[i]).abs();
      sum += by;
      if (by > most) most = by;
    }
    return (sum / a.length, most);
  }

  // Gradients, see-through edges, forms and inline images around the ones
  // that change: PDFium itself loses some of those when it puts images in.
  test('images get smaller and everything else stays', () async {
    final (size, smaller, copy) = await shrink('pictures.pdf');
    expect(smaller, lessThan(size * 0.6));

    final before = await PdfDocument.openFile('test_assets/pictures.pdf');
    addTearDown(before.dispose);
    expect(copy.pages, hasLength(before.pages.length));
    for (final (i, page) in before.pages.indexed) {
      final (average, most) = apart(
        await drawn(page),
        await drawn(copy.pages[i]),
      );
      expect(average, lessThan(1.5), reason: 'page ${i + 1}');
      expect(most, lessThan(100), reason: 'page ${i + 1}');
      expect(
        (await copy.pages[i].loadText())?.fullText,
        (await page.loadText())?.fullText,
      );
    }
    expect(
      [for (final entry in await copy.loadOutline()) entry.title],
      ['Small', 'Large'],
    );
  });

  test('a lower sharpness makes it smaller still', () async {
    final (_, sharp, _) = await shrink('pictures.pdf', dpi: 200);
    final (_, blunt, _) = await shrink('pictures.pdf', dpi: 72);
    expect(blunt, lessThan(sharp));
  });

  test('a PDF without images comes out whole', () async {
    final shrinker = await open('field-guide-120.pdf');
    addTearDown(shrinker.dispose);
    expect(shrinker.hasImages, isFalse);
    await shrinker.measure(const [ShrinkLevel(150, 60)]);
    expect(shrinker.sample, isNull);
    final (_, _, copy) = await shrink('field-guide-120.pdf');
    expect(copy.pages, hasLength(120));
  });

  test('says beforehand how small it gets, and shows a piece', () async {
    const levels = [ShrinkLevel(200, 75), ShrinkLevel(100, 40)];
    final shrinker = await open('pictures.pdf');
    addTearDown(shrinker.dispose);
    await shrinker.measure(levels);
    for (final level in levels) {
      final size = await shrinker.write(p.join(dir.path, 'out.pdf'), level);
      expect(shrinker.sizeAt(level), closeTo(size, size * 0.03));
    }

    final sample = shrinker.sample!;
    expect(sample.quarterTurns, 0);
    expect(sample.after.keys, levels);
    final before = img.decodeJpg(sample.before)!;
    final after = img.decodeJpg(sample.after[levels.last]!)!;
    double shape(double width, double height) => width / height;
    final piece = sample.piece;
    expect(
      shape(before.width.toDouble(), before.height.toDouble()),
      closeTo(sampleShape, 0.1),
    );
    expect(
      shape(piece.width * after.width, piece.height * after.height),
      closeTo(sampleShape, 0.1),
    );
  });

  test('counts the images, and stops when told to', () async {
    final out = p.join(dir.path, 'out.pdf');
    final shrinker = await open('pictures.pdf');
    addTearDown(shrinker.dispose);
    final steps = <int>[];
    late int total;
    void note(int done, int of) {
      steps.add(done);
      total = of;
    }

    await shrinker.write(out, const ShrinkLevel(150, 60), onProgress: note);
    expect(total, greaterThan(1));
    expect(steps, [for (var i = 0; i <= total; i++) i]);
    File(out).deleteSync();

    steps.clear();
    await expectLater(
      shrinker.write(
        out,
        const ShrinkLevel(150, 60),
        onProgress: (done, of) {
          note(done, of);
          if (done == 1) shrinker.cancel();
        },
      ),
      throwsA(isA<ShrinkCancelled>()),
    );
    expect(steps, [0, 1]);
    expect(File(out).existsSync(), isFalse);

    // And can start again.
    await shrinker.write(out, const ShrinkLevel(150, 60));
    expect(File(out).existsSync(), isTrue);
  });

  test('a locked PDF needs its password; the copy has none', () async {
    final (_, _, copy) = await shrink(
      'locked-xpdf123.pdf',
      password: 'xpdf123',
    );
    expect(copy.isEncrypted, isFalse);
    expect(copy.pages, hasLength(5));
  });

  // The copy would allow what the author didn't.
  for (final name in ['no-changes', 'no-copying', 'no-printing']) {
    test('$name.pdf is refused', () async {
      await expectLater(open('$name.pdf'), throwsA(isA<ChangingNotAllowed>()));
      expect(dir.listSync(), isEmpty);
    });
  }

  test('pixels are averaged, not picked', () {
    // Black and white columns, with a padded row end as PDFium has.
    final (:width, :height, :rgb) = shrinkPixels(
      Uint8List.fromList([0, 200, 0, 200, 9, 0, 200, 0, 200, 9]),
      width: 4,
      height: 2,
      stride: 5,
      channels: 1,
      scale: 0.5,
    );
    expect((width, height), (2, 1));
    expect(rgb, List.filled(6, 100));

    // Blue, green, red in; red, green, blue out.
    final same = shrinkPixels(
      Uint8List.fromList([1, 2, 3, 0, 4, 5, 6, 0]),
      width: 2,
      height: 1,
      stride: 8,
      channels: 4,
      scale: 1,
    );
    expect(same.rgb, [3, 2, 1, 6, 5, 4]);

    // Three columns into two: the middle one is shared.
    final uneven = shrinkPixels(
      Uint8List.fromList([30, 60, 90]),
      width: 3,
      height: 1,
      stride: 3,
      channels: 1,
      scale: 0.67,
    );
    expect(uneven.rgb, [40, 40, 40, 80, 80, 80]);
  });

  test('reads an entry whatever is in the ones before it', () {
    expect(
      dictEntries(
        '<</A[ 1 2 0 R<</B(>>]\\))>>]/C<41 42>/Decode[ 1 0]/F(a(b)c)'
        '/Length 12/SMask 7 0 R /X/Y/Z null>>',
      ),
      {
        'A': '[ 1 2 0 R<</B(>>]\\))>>]',
        'C': '<41 42>',
        'Decode': '[ 1 0]',
        'F': '(a(b)c)',
        'Length': '12',
        'SMask': '7 0 R',
        'X': '/Y',
        'Z': 'null',
      },
    );
  });
}
