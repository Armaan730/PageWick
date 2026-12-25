import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image/image.dart' as img;
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;

import '../../core/pdf/pdf_service.dart';
import '../../core/platform/document_source.dart';
import '../../core/storage/app_storage.dart';
import 'page_setup.dart';

/// Photo number [index] (0-based) couldn't be read: not a picture, or a kind
/// Android can't decode.
class PhotoUnreadable implements Exception {
  const PhotoUnreadable(this.index, this.detail);

  final int index;
  final Object detail;

  @override
  String toString() => 'PhotoUnreadable($index, $detail)';
}

/// Draws one photo onto its page and returns the page as a JPEG.
typedef PhotoPageRenderer = Future<JpegPage> Function(
  PhotoPage page,
  PageSize size,
  PhotoQuality quality,
);

/// "Photos 2026-12-06 18.49.pdf", or with [scan] "Scan 2026-12-06 18.49.pdf".
String photosPdfName(DateTime time, {bool scan = false}) =>
    '${scan ? 'Scan' : 'Photos'} '
    '${DateFormat('yyyy-MM-dd HH.mm').format(time)}.pdf';

/// Turns photos into a PDF in Documents/PageWick (PLAN.md, Phase 10).
class PhotoPdfMaker {
  PhotoPdfMaker({
    required this.pdf,
    required this.source,
    required this.workDir,
    this.render = renderPhotoPage,
  });

  final PdfService pdf;
  final DocumentSource source;

  /// Where the PDF is written before Android copies it into Documents.
  final Directory workDir;

  final PhotoPageRenderer render;

  /// Makes a PDF with one page per photo in [photos], in order, saves it in
  /// Documents/PageWick as [name] and returns its path. [onProgress] hears
  /// how many pages are done. Throws [PhotoUnreadable], or
  /// [DocumentAccessException] when the PDF can't be saved.
  Future<String> make(
    List<PhotoPage> photos, {
    required PageSize size,
    required PhotoQuality quality,
    required String name,
    void Function(int done)? onProgress,
  }) async {
    await workDir.create(recursive: true);
    // Its own name: a PDF from another app can open a second PageWick.
    final file = File(
      p.join(workDir.path, '${DateTime.now().microsecondsSinceEpoch}.pdf'),
    );
    try {
      await pdf.writeJpegPdf(
        file.path,
        pageCount: photos.length,
        pageAt: (i) async {
          onProgress?.call(i);
          try {
            return await render(photos[i], size, quality);
          } catch (e) {
            throw PhotoUnreadable(i, e);
          }
        },
      );
      onProgress?.call(photos.length);
      return await source.saveToDocuments(file.path, name);
    } finally {
      if (await file.exists()) await file.delete();
    }
  }
}

final photoPdfMakerProvider = Provider<PhotoPdfMaker>(
  (ref) => PhotoPdfMaker(
    pdf: ref.watch(pdfServiceProvider),
    source: ref.watch(documentSourceProvider),
    workDir: Directory(p.join(ref.watch(appStorageDirProvider).path, 'export')),
  ),
);

/// Decodes the photo of [photoPage] (upright as the camera recorded it, then
/// cropped and turned as the user chose), draws it on a white page laid out by
/// [layoutPage], and encodes the page as a JPEG at [quality]. Android does
/// the decoding and drawing; the JPEG is encoded on a background isolate,
/// because Flutter can only make PNGs.
Future<JpegPage> renderPhotoPage(
  PhotoPage photoPage,
  PageSize size,
  PhotoQuality quality,
) async {
  final bytes = await File(photoPage.path).readAsBytes();
  final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
  final limit = maxPhotoSide(quality);
  // How much of the photo's longer side the crop keeps, at most.
  final kept = math.max(photoPage.crop.width, photoPage.crop.height);
  // Decoding at the size needed, not the camera's 12 or 50 megapixels,
  // keeps memory and time down: big enough that the part kept has [limit]
  // pixels along its long side. Giving one side keeps the shape.
  final codec = await ui.instantiateImageCodecWithSize(
    buffer,
    getTargetSize: (width, height) {
      final needed = limit / kept;
      if (math.max(width, height) <= needed) return ui.TargetImageSize();
      return width >= height
          ? ui.TargetImageSize(width: needed.round())
          : ui.TargetImageSize(height: needed.round());
    },
  );
  final ui.Image photo;
  try {
    photo = (await codec.getNextFrame()).image;
  } finally {
    codec.dispose();
  }
  try {
    final photoSize = ui.Size(photo.width.toDouble(), photo.height.toDouble());
    final shown = photoPage.shownSize(photoSize);
    final layout = layoutPage(shown, size);
    final scale = pixelsPerPoint(layout, quality, shown.width.round());
    final width = (layout.page.width * scale).round();
    final height = (layout.page.height * scale).round();
    final target = ui.Rect.fromLTRB(
      layout.image.left * scale,
      layout.image.top * scale,
      layout.image.right * scale,
      layout.image.bottom * scale,
    );
    // Turned about the middle of where it goes: drawn at its unturned
    // shape, centred on the origin, after turning the canvas.
    final unturned = photoPage.quarterTurns.isOdd
        ? target.size.flipped
        : target.size;
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder)
      ..drawColor(const ui.Color(0xffffffff), ui.BlendMode.src)
      ..translate(target.center.dx, target.center.dy)
      ..rotate(photoPage.quarterTurns * math.pi / 2)
      ..drawImageRect(
        photo,
        photoPage.cropIn(photoSize),
        ui.Rect.fromCenter(
          center: ui.Offset.zero,
          width: unturned.width,
          height: unturned.height,
        ),
        ui.Paint()..filterQuality = ui.FilterQuality.medium,
      );
    final picture = recorder.endRecording();
    final ui.Image page;
    try {
      page = await picture.toImage(width, height);
    } finally {
      picture.dispose();
    }
    final ByteData rgba;
    try {
      rgba = (await page.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    } finally {
      page.dispose();
    }
    final jpeg = await Isolate.run(
      () => _encodeJpeg(rgba, width, height, quality.jpegQuality),
    );
    return JpegPage(jpeg, width: layout.page.width, height: layout.page.height);
  } finally {
    photo.dispose();
  }
}

Uint8List _encodeJpeg(ByteData rgba, int width, int height, int quality) =>
    img.encodeJpg(
      img.Image.fromBytes(
        width: width,
        height: height,
        bytes: rgba.buffer,
        bytesOffset: rgba.offsetInBytes,
        numChannels: 4,
      ),
      quality: quality,
      // Half-resolution colour, as cameras save photos: a much smaller file
      // that looks the same.
      chroma: img.JpegChroma.yuv420,
    );
