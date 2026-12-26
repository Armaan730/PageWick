import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart' show immutable, visibleForTesting;
import 'package:image/image.dart' as img;
import 'package:pdfium_dart/pdfium_dart.dart' as pdfium_bindings;
import 'package:pdfrx/pdfrx.dart';

import 'page_arranger.dart' show pdfiumFailure, savePdfium;
import 'saved_images.dart';
import 'text_layer_writer.dart' show ChangingNotAllowed;

/// How small to make images: no sharper than [dpi] at the size they're
/// shown, as JPEGs of [quality] (1 to 100).
@immutable
class ShrinkLevel {
  const ShrinkLevel(this.dpi, this.quality);

  final int dpi;
  final int quality;

  @override
  bool operator ==(Object other) =>
      other is ShrinkLevel && other.dpi == dpi && other.quality == quality;

  @override
  int get hashCode => Object.hash(dpi, quality);

  @override
  String toString() => 'ShrinkLevel($dpi, $quality)';
}

/// A piece of one of the PDF's images, before and after.
@immutable
class ShrinkSample {
  const ShrinkSample({
    required this.before,
    required this.after,
    required this.piece,
    required this.quarterTurns,
  });

  /// The piece as it is now, as a JPEG that shows no difference.
  final Uint8List before;

  /// The whole image at each level, as a JPEG…
  final Map<ShrinkLevel, Uint8List> after;

  /// …and where the piece is on it, each side out of 1.
  final Rect piece;

  /// How it's turned on the page as shown, clockwise.
  final int quarterTurns;
}

/// [PdfShrinker.cancel] was called while writing.
class ShrinkCancelled implements Exception {
  const ShrinkCancelled();
}

/// Makes the images in one PDF smaller. Everything else on the pages stays
/// as it is.
abstract interface class PdfShrinker {
  /// How large the PDF is now.
  int get bytesBefore;

  /// Whether it has images that could be made smaller at all.
  bool get hasImages;

  /// Tries [levels] on a few images, for [sizeAt] and [sample].
  Future<void> measure(List<ShrinkLevel> levels);

  /// About how large the PDF would be at [level], once measured.
  int sizeAt(ShrinkLevel level);

  /// Null when no image shows upright or turned a quarter.
  ShrinkSample? get sample;

  /// Writes the PDF at [level] to [outPath] and returns how large it is.
  /// Throws [ShrinkCancelled] and [FileSystemException].
  Future<int> write(
    String outPath,
    ShrinkLevel level, {
    void Function(int done, int total)? onProgress,
  });

  /// Stops [write] after the image it's at.
  void cancel();

  /// Deletes the working files.
  Future<void> dispose();
}

/// Starts on the PDF at [sourcePath], with working files called [workPath]
/// and something after it.
///
/// PDFium only reads the images here. Letting it put new ones in means
/// letting it write the page again, which loses gradients, see-through
/// edges and inline images (docs/decisions.md, 2026-12-26). So PDFium saves
/// a plain copy, and the images are swapped inside that file, object by
/// object, without touching the pages.
///
/// An image is left alone when a JPEG can't take its place (one bit per
/// pixel, a stencil, a colour that's see-through) or wouldn't be clearly
/// smaller. What's written has no password, also for a protected PDF.
///
/// Throws [ChangingNotAllowed] when the PDF's permissions forbid anything,
/// and otherwise as `arrangePdfPages` does.
Future<PdfShrinker> openPdfShrinker(
  String sourcePath, {
  required String workPath,
  String? password,
}) async {
  final plainPath = '$workPath.plain';
  try {
    final failure = await _onWorker(_savePlain, (
      modulePath: Pdfrx.pdfiumModulePath,
      source: sourcePath,
      out: plainPath,
      password: password,
    ));
    if (failure case (final step, final code)?) {
      if (step == 'permission') throw const ChangingNotAllowed();
      throw pdfiumFailure(step, code, outPath: plainPath, password: password);
    }
    final shown = await _onWorker(_findImages, (
      modulePath: Pdfrx.pdfiumModulePath,
      path: plainPath,
    ));
    final saved = await Isolate.run(() => savedImages(plainPath));
    final images = <_Image>[];
    for (final MapEntry(key: data, value: place) in shown.entries) {
      // The same data in objects that show it differently can't be told
      // apart, so it's left alone.
      final same = [...saved.where((o) => o.data == data)];
      if (same.isEmpty || same.any((o) => o.keep == null)) continue;
      if (same.any((o) => o.dict != same.first.dict)) continue;
      images.add((shown: place, length: data.length, objects: same));
    }
    images.sort((a, b) => b.length.compareTo(a.length));
    return _PdfiumShrinker(
      plainPath: plainPath,
      jpegsPath: '$workPath.jpegs',
      bytesBefore: await File(sourcePath).length(),
      plainBytes: await File(plainPath).length(),
      images: images,
    );
  } on Object {
    final plain = File(plainPath);
    if (await plain.exists()) await plain.delete();
    rethrow;
  }
}

Future<R> _onWorker<M, R>(R Function(M) job, M message) =>
    PdfrxEntryFunctions.instance.compute(job, message);

/// An image that can change: where it's shown largest, how many bytes it
/// has, and its objects in the file (usually one).
typedef _Image = ({_Shown shown, int length, List<SavedImage> objects});

/// An image PDFium found: where, its size in pixels, how many of them go to
/// an inch where it's shown largest, and how it's turned there: quarters
/// clockwise, or null for anything else.
typedef _Shown = ({
  int page,
  List<int> place,
  int width,
  int height,
  double dpi,
  int? turns,
});

typedef _Pixels = ({int width, int height, Uint8List rgb});

/// How much smaller an image gets at [dpi]. One that's hardly sharper is
/// left as sharp as it is: scaling would only blur it.
double _scaleAt(_Shown image, int dpi) {
  final scale = dpi / image.dpi;
  return scale > 0.8 ? 1 : scale;
}

/// A JPEG has to be clearly smaller than what it replaces.
bool _worthIt(int jpeg, int before) => jpeg <= before * 0.9;

Uint8List _encode(_Pixels pixels, int quality) => img.encodeJpg(
  img.Image.fromBytes(
    width: pixels.width,
    height: pixels.height,
    bytes: pixels.rgb.buffer,
    numChannels: 3,
  ),
  quality: quality,
  chroma: img.JpegChroma.yuv420,
);

class _PdfiumShrinker implements PdfShrinker {
  _PdfiumShrinker({
    required this.plainPath,
    required this.jpegsPath,
    required this.bytesBefore,
    required this.plainBytes,
    required this.images,
  });

  final String plainPath;
  final String jpegsPath;
  final int plainBytes;

  /// Most bytes first.
  final List<_Image> images;

  @override
  final int bytesBefore;

  @override
  ShrinkSample? sample;

  /// How large each image tried turned out, at each level.
  final _tried = <_Image, Map<ShrinkLevel, int>>{};
  bool _cancelled = false;

  /// How many images [measure] tries. All of them, when there are no more.
  static const _samples = 2;

  @override
  bool get hasImages => images.isNotEmpty;

  /// [image] at each of [scales], or only a [piece] of it.
  Future<List<_Pixels>?> _read(
    _Image image,
    List<double> scales, {
    Rect? piece,
  }) => _onWorker(_readImage, (
    modulePath: Pdfrx.pdfiumModulePath,
    path: plainPath,
    page: image.shown.page,
    place: image.shown.place,
    scales: scales,
    piece: piece,
  ));

  @override
  Future<void> measure(List<ShrinkLevel> levels) async {
    // The largest, and one from the middle of the list.
    final count = math.min(_samples, images.length);
    final picked = [
      for (var i = 0; i < count; i++) images[i * images.length ~/ count],
    ];
    final work = <Future<void>>[];
    for (final image in picked) {
      final pixels = await _read(image, [
        for (final level in levels) _scaleAt(image.shown, level.dpi),
      ]);
      if (pixels == null) {
        images.remove(image); // it stays as it is
        continue;
      }
      final sampled = sample == null && image.shown.turns != null;
      if (sampled) {
        // Taken now, so no other image is; filled in below.
        sample = ShrinkSample(
          before: Uint8List(0),
          after: const {},
          piece: Rect.zero,
          quarterTurns: image.shown.turns!,
        );
      }
      final turns = image.shown.turns ?? 0;
      // Of the sharpest, which the piece is looked for on.
      final dpi = image.shown.dpi * pixels.first.width / image.shown.width;
      work.add(() async {
        final (:jpegs, :piece) = await Isolate.run(
          () => _tryLevels(pixels, levels, sampled ? dpi : null, turns.isOdd),
        );
        _tried[image] = {
          for (final MapEntry(:key, :value) in jpegs.entries) key: value.length,
        };
        if (!sampled) return;
        final before = await _read(image, const [1], piece: piece);
        sample = before == null
            ? null
            : ShrinkSample(
                before: await Isolate.run(() => _encode(before.first, 95)),
                after: jpegs,
                piece: piece!,
                quarterTurns: turns,
              );
      }());
    }
    await Future.wait(work);
  }

  @override
  int sizeAt(ShrinkLevel level) {
    double pixelsOf(_Image image) {
      final scale = _scaleAt(image.shown, level.dpi);
      return image.shown.width * scale * image.shown.height * scale;
    }

    var bytes = 0, pixels = 0.0;
    for (final MapEntry(key: image, value: sizes) in _tried.entries) {
      bytes += sizes[level]!;
      pixels += pixelsOf(image);
    }
    if (pixels == 0) return plainBytes;
    var size = plainBytes;
    for (final image in images) {
      final jpeg =
          _tried[image]?[level] ?? (pixelsOf(image) * bytes / pixels).round();
      if (_worthIt(jpeg, image.length)) {
        size -= (image.length - jpeg) * image.objects.length;
      }
    }
    return size;
  }

  @override
  Future<int> write(
    String outPath,
    ShrinkLevel level, {
    void Function(int done, int total)? onProgress,
  }) async {
    _cancelled = false;
    // The new images wait in a file: a long scan's would fill the memory.
    final store = await File(jpegsPath).open(mode: FileMode.write);
    final jpegs = <SavedImage, StoredJpeg>{};
    try {
      onProgress?.call(0, images.length);
      for (final (i, image) in images.indexed) {
        final pixels = await _read(image, [_scaleAt(image.shown, level.dpi)]);
        if (_cancelled) throw const ShrinkCancelled();
        if (pixels != null) {
          final quality = level.quality;
          final jpeg = await Isolate.run(() => _encode(pixels.first, quality));
          if (_cancelled) throw const ShrinkCancelled();
          if (_worthIt(jpeg.length, image.length)) {
            final start = await store.position();
            await store.writeFrom(jpeg);
            for (final object in image.objects) {
              jpegs[object] = (
                width: pixels.first.width,
                height: pixels.first.height,
                start: start,
                length: jpeg.length,
              );
            }
          }
        }
        onProgress?.call(i + 1, images.length);
      }
    } finally {
      await store.close();
    }
    final (from, jpegsFrom) = (plainPath, jpegsPath);
    return Isolate.run(() => writeSwapped(from, outPath, jpegsFrom, jpegs));
  }

  @override
  void cancel() => _cancelled = true;

  @override
  Future<void> dispose() async {
    _cancelled = true;
    for (final path in [plainPath, jpegsPath]) {
      final file = File(path);
      if (await file.exists()) await file.delete();
    }
  }
}

/// [images], one for each of [levels], as JPEGs; with the [dpi] of the first,
/// also the piece of it most worth comparing.
({Map<ShrinkLevel, Uint8List> jpegs, Rect? piece}) _tryLevels(
  List<_Pixels> images,
  List<ShrinkLevel> levels,
  double? dpi,
  bool turned,
) => (
  jpegs: {
    for (final (i, level) in levels.indexed)
      level: _encode(images[i], level.quality),
  },
  piece: dpi == null ? null : _pieceToCompare(images.first, dpi, turned),
);

/// How wide a piece to compare is on the page.
const _pieceInches = 3.5;

/// Its width over its height, like the box it's shown in on a phone.
@visibleForTesting
const sampleShape = 1.9;

/// The piece with the most going on in it: words, not margins. [turned]
/// when the image lies on its side on the page.
Rect _pieceToCompare(_Pixels image, double dpi, bool turned) {
  final wide = turned ? image.height : image.width;
  final tall = turned ? image.width : image.height;
  final across = math.min(
    _pieceInches * dpi,
    math.min(wide.toDouble(), tall * sampleShape),
  );
  final (w, h) = turned
      ? (across / sampleShape, across)
      : (across, across / sampleShape);
  // Along each side, a few places to look.
  const places = 6;
  var best = Rect.zero;
  var most = -1;
  for (var i = 0; i < places * places; i++) {
    final left = (image.width - w) * (i % places) / (places - 1);
    final top = (image.height - h) * (i ~/ places) / (places - 1);
    var change = 0;
    for (var y = top.floor(); y < (top + h).floor(); y += 3) {
      var last = -1;
      for (var x = left.floor(); x < (left + w).floor(); x += 3) {
        final green = image.rgb[(y * image.width + x) * 3 + 1];
        // Paper's grain doesn't count.
        if (last >= 0 && (green - last).abs() > 24) change++;
        last = green;
      }
    }
    if (change > most) {
      most = change;
      best = Rect.fromLTWH(
        left / image.width,
        top / image.height,
        w / image.width,
        h / image.height,
      );
    }
  }
  return best;
}

/// Printing, changing, copying and annotating. All of them are needed: the
/// copy has no security, so it would allow what its author didn't.
const _permissions = 0x4 | 0x8 | 0x10 | 0x20;

/// The bits of PDFium this needs, opened and closed around [body].
R _withDocument<R>(
  String? modulePath,
  String path,
  String? password,
  R Function(int error) failed,
  R Function(
    pdfium_bindings.PDFium pdfium,
    pdfium_bindings.FPDF_DOCUMENT document,
    Arena arena,
  )
  body,
) {
  final pdfium = pdfium_bindings.getPdfium(modulePath: modulePath);
  return using((arena) {
    final document = pdfium.FPDF_LoadDocument(
      path.toNativeUtf8(allocator: arena).cast(),
      password == null
          ? nullptr
          : password.toNativeUtf8(allocator: arena).cast(),
    );
    if (document == nullptr) return failed(pdfium.FPDF_GetLastError());
    try {
      return body(pdfium, document, arena);
    } finally {
      pdfium.FPDF_CloseDocument(document);
    }
  });
}

/// Saves the PDF the way PDFium always does: one table of objects, none
/// packed into others, every length written out, and no password.
(String, int)? _savePlain(
  ({String? modulePath, String source, String out, String? password}) job,
) => _withDocument(
  job.modulePath,
  job.source,
  job.password,
  (error) => ('load', error),
  (pdfium, document, arena) {
    final permissions = pdfium.FPDF_GetDocPermissions(document);
    if (permissions & _permissions != _permissions) {
      return ('permission', permissions);
    }
    return savePdfium(
      pdfium,
      document,
      job.out,
      arena,
      flags:
          pdfium_bindings.FPDF_NO_INCREMENTAL |
          pdfium_bindings.FPDF_REMOVE_SECURITY,
    );
  },
);

/// Every image on the pages, also those inside forms, by its stored bytes.
Map<ImageData, _Shown> _findImages(({String? modulePath, String path}) job) =>
    _withDocument(job.modulePath, job.path, null, (_) => const {}, (
      pdfium,
      document,
      arena,
    ) {
      final found = <ImageData, _Shown>{};
      final matrix = arena<pdfium_bindings.FS_MATRIX>();
      final width = arena<UnsignedInt>(), height = arena<UnsignedInt>();

      void look(
        int page,
        int turned,
        pdfium_bindings.FPDF_PAGEOBJECT object,
        List<int> place,
        List<double> outer,
      ) {
        final type = pdfium.FPDFPageObj_GetType(object);
        if (type != pdfium_bindings.FPDF_PAGEOBJ_IMAGE &&
            type != pdfium_bindings.FPDF_PAGEOBJ_FORM) {
          return;
        }
        if (pdfium.FPDFPageObj_GetMatrix(object, matrix) == 0) return;
        final m = matrix.ref;
        // Only how it's stretched and turned; where it is doesn't matter.
        final [a, b, c, d] = outer;
        final whole = [
          m.a * a + m.b * c,
          m.a * b + m.b * d,
          m.c * a + m.d * c,
          m.c * b + m.d * d,
        ];
        if (type == pdfium_bindings.FPDF_PAGEOBJ_FORM) {
          final count = pdfium.FPDFFormObj_CountObjects(object);
          for (var i = 0; i < count; i++) {
            final inner = pdfium.FPDFFormObj_GetObject(object, i);
            look(page, turned, inner, [...place, i], whole);
          }
          return;
        }
        if (pdfium.FPDFImageObj_GetImagePixelSize(object, width, height) == 0) {
          return;
        }
        final length = pdfium.FPDFImageObj_GetImageDataRaw(object, nullptr, 0);
        if (length == 0) return;
        final wide = math.sqrt(whole[0] * whole[0] + whole[1] * whole[1]);
        final tall = math.sqrt(whole[2] * whole[2] + whole[3] * whole[3]);
        if (wide == 0 || tall == 0) return;
        final dpi =
            72 * math.min(width.value / wide, height.value / tall).toDouble();
        final buffer = malloc<Uint8>(length);
        final ImageData data;
        try {
          pdfium.FPDFImageObj_GetImageDataRaw(object, buffer.cast(), length);
          data = (length: length, hash: hashBytes(buffer.asTypedList(length)));
        } finally {
          malloc.free(buffer);
        }
        final before = found[data];
        if (before == null || dpi < before.dpi) {
          found[data] = (
            page: page,
            place: place,
            width: width.value,
            height: height.value,
            dpi: dpi,
            turns: _turnsOf(whole, turned),
          );
        }
      }

      final pages = pdfium.FPDF_GetPageCount(document);
      for (var i = 0; i < pages; i++) {
        final page = pdfium.FPDF_LoadPage(document, i);
        // One that can't be read keeps its images.
        if (page == nullptr) continue;
        try {
          final turned = pdfium.FPDFPage_GetRotation(page);
          final count = pdfium.FPDFPage_CountObjects(page);
          for (var j = 0; j < count; j++) {
            final object = pdfium.FPDFPage_GetObject(page, j);
            look(i, turned, object, [j], [1, 0, 0, 1]);
          }
        } finally {
          pdfium.FPDF_ClosePage(page);
        }
      }
      return found;
    });

/// How an image is turned on the page as shown, in quarters clockwise: [m]
/// says how its sides lie on the page, which is itself shown [page] quarters
/// round. Null when it's mirrored or at an angle.
int? _turnsOf(List<double> m, int page) {
  final [a, b, c, d] = m;
  if (a * d - b * c <= 0) return null;
  final quarters = math.atan2(b, a) / (math.pi / 2);
  if ((quarters - quarters.round()).abs() > 0.05) return null;
  return (page - quarters.round()) % 4;
}

/// The image at [place] on [page], at each of [scales] times its size, or
/// only a [piece] of it (each side out of 1), three bytes a pixel. Null when PDFium can't
/// draw it as one without see-through parts.
List<_Pixels>? _readImage(
  ({
    String? modulePath,
    String path,
    int page,
    List<int> place,
    List<double> scales,
    Rect? piece,
  })
  job,
) => _withDocument(job.modulePath, job.path, null, (_) => null, (
  pdfium,
  document,
  _,
) {
  final page = pdfium.FPDF_LoadPage(document, job.page);
  if (page == nullptr) return null;
  try {
    var object = pdfium.FPDFPage_GetObject(page, job.place.first);
    for (final i in job.place.skip(1)) {
      object = pdfium.FPDFFormObj_GetObject(object, i);
    }
    final bitmap = pdfium.FPDFImageObj_GetBitmap(object);
    if (bitmap == nullptr) return null;
    try {
      final channels = switch (pdfium.FPDFBitmap_GetFormat(bitmap)) {
        pdfium_bindings.FPDFBitmap_Gray => 1,
        pdfium_bindings.FPDFBitmap_BGR => 3,
        pdfium_bindings.FPDFBitmap_BGRx => 4,
        _ => 0,
      };
      if (channels == 0) return null;
      final width = pdfium.FPDFBitmap_GetWidth(bitmap);
      final height = pdfium.FPDFBitmap_GetHeight(bitmap);
      final stride = pdfium.FPDFBitmap_GetStride(bitmap);
      final pixels = pdfium.FPDFBitmap_GetBuffer(bitmap)
          .cast<Uint8>()
          .asTypedList(stride * height);
      final piece = job.piece ?? const Rect.fromLTRB(0, 0, 1, 1);
      final left = (piece.left * width).floor().clamp(0, width - 1);
      final top = (piece.top * height).floor().clamp(0, height - 1);
      final right = (piece.right * width).round().clamp(left + 1, width);
      final bottom = (piece.bottom * height).round().clamp(top + 1, height);
      final from = Uint8List.sublistView(
        pixels,
        top * stride + left * channels,
      );
      return [
        for (final scale in job.scales)
          shrinkPixels(
            from,
            width: right - left,
            height: bottom - top,
            stride: stride,
            channels: channels,
            scale: scale,
          ),
      ];
    } finally {
      pdfium.FPDFBitmap_Destroy(bitmap);
    }
  } finally {
    pdfium.FPDF_ClosePage(page);
  }
});

/// [pixels] (grey, BGR or BGRx) at [scale] times their size, as RGB. Each
/// new pixel is the average of the ones it covers, so thin strokes fade
/// rather than vanish.
@visibleForTesting
({int width, int height, Uint8List rgb}) shrinkPixels(
  Uint8List pixels, {
  required int width,
  required int height,
  required int stride,
  required int channels,
  required double scale,
}) {
  final w = math.max(1, (width * scale).round());
  final h = math.max(1, (height * scale).round());
  final rgb = Uint8List(w * h * 3);
  final green = channels == 1 ? 0 : 1;
  final red = channels == 1 ? 0 : 2;
  // How much of each old column falls in the new one, out of 256.
  final firsts = Int32List(w + 1);
  final parts = Int32List(w + 1);
  for (var x = 0; x <= w; x++) {
    final edge = x * width * 256 ~/ w;
    firsts[x] = edge >> 8;
    parts[x] = edge & 255;
  }
  final sums = Int64List(w * 3);
  final weights = Int64List(w);

  void addRow(int y, int share) {
    final row = y * stride;
    for (var x = 0; x < w; x++) {
      final first = firsts[x], last = firsts[x + 1];
      var r = 0, g = 0, b = 0, weight = 0;
      for (var from = first; from <= last && from < width; from++) {
        var part = 256;
        if (from == first) part -= parts[x];
        if (from == last) part -= 256 - parts[x + 1];
        if (part <= 0) continue;
        final i = row + from * channels;
        r += pixels[i + red] * part;
        g += pixels[i + green] * part;
        b += pixels[i] * part;
        weight += part;
      }
      sums[x * 3] += r * share;
      sums[x * 3 + 1] += g * share;
      sums[x * 3 + 2] += b * share;
      weights[x] += weight * share;
    }
  }

  var out = 0;
  for (var y = 0; y < h; y++) {
    final from = y * height * 256 ~/ h, to = (y + 1) * height * 256 ~/ h;
    sums.fillRange(0, sums.length, 0);
    weights.fillRange(0, w, 0);
    for (var row = from >> 8; row << 8 < to && row < height; row++) {
      final int share = math.min(to, (row + 1) << 8) - math.max(from, row << 8);
      if (share > 0) addRow(row, share);
    }
    for (var x = 0; x < w; x++) {
      final weight = weights[x], half = weight >> 1;
      rgb[out++] = (sums[x * 3] + half) ~/ weight;
      rgb[out++] = (sums[x * 3 + 1] + half) ~/ weight;
      rgb[out++] = (sums[x * 3 + 2] + half) ~/ weight;
    }
  }
  return (width: w, height: h, rgb: rgb);
}
