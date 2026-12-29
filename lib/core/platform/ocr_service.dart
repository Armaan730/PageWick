import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'on_windows.dart';

/// A word the recogniser found, its box in the image's pixels.
class OcrImageWord {
  const OcrImageWord(this.text, this.box);

  final String text;
  final Rect box;
}

/// A line of words. Lines with the same [block] form one paragraph or
/// column, in reading order.
class OcrImageLine {
  const OcrImageLine({
    required this.block,
    required this.text,
    required this.box,
    required this.words,
  });

  final int block;
  final String text;
  final Rect box;
  final List<OcrImageWord> words;
}

/// The text found in one image, [width] × [height] pixels.
class OcrImage {
  const OcrImage({
    required this.width,
    required this.height,
    required this.lines,
  });

  final int width;
  final int height;
  final List<OcrImageLine> lines;
}

/// Recognition failed: the image couldn't be read, or the recogniser broke.
class OcrFailed implements Exception {
  const OcrFailed(this.detail);

  final String? detail;

  @override
  String toString() => 'OcrFailed($detail)';
}

/// Text recognition (PLAN.md Phase 12, design rule 10). On Android it's
/// Google's ML Kit with its Latin model in the APK, so it works offline and
/// without Google Play services, but it's closed source: a build without it
/// gets [NoOcr], and the reader doesn't offer recognising text.
abstract interface class OcrService {
  /// Which recogniser this is, kept with what it read (`ocr_pages.engine`),
  /// so a better one can read the pages again later.
  String get engine;

  /// Whether text can be recognised on this phone.
  Future<bool> isAvailable();

  /// The text in the PNG or JPEG at [imagePath]. Throws [OcrFailed].
  Future<OcrImage> recognize(String imagePath);
}

class AndroidOcr implements OcrService {
  static const _channel = MethodChannel('pagewick/ocr');

  @override
  String get engine => 'mlkit-latin';

  @override
  Future<bool> isAvailable() async {
    try {
      return await _channel.invokeMethod<bool>('isAvailable') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  @override
  Future<OcrImage> recognize(String imagePath) async {
    try {
      final result = await _channel.invokeMapMethod<String, Object?>(
        'recognize',
        {'path': imagePath},
      );
      if (result == null) throw const OcrFailed('no result');
      return ocrImageFromMap(result);
    } on PlatformException catch (e) {
      throw OcrFailed('${e.code}: ${e.message}');
    }
  }
}

/// No text recognition: Windows, and builds without Google's parts.
class NoOcr implements OcrService {
  const NoOcr();

  @override
  String get engine => 'none';

  @override
  Future<bool> isAvailable() async => false;

  @override
  Future<OcrImage> recognize(String imagePath) async =>
      throw const OcrFailed('no recogniser');
}

/// What OcrEngine.kt sends back, as an [OcrImage].
OcrImage ocrImageFromMap(Map<String, Object?> map) {
  Rect box(Object? value) {
    final [left, top, right, bottom] = [
      for (final n in value! as List<Object?>) (n! as num).toDouble(),
    ];
    return Rect.fromLTRB(left, top, right, bottom);
  }

  return OcrImage(
    width: map['width']! as int,
    height: map['height']! as int,
    lines: [
      for (final line in (map['lines']! as List<Object?>).cast<Map>())
        OcrImageLine(
          block: line['block'] as int,
          text: line['text'] as String,
          box: box(line['box']),
          words: [
            for (final word in (line['words'] as List<Object?>).cast<Map>())
              OcrImageWord(word['text'] as String, box(word['box'])),
          ],
        ),
    ],
  );
}

final ocrServiceProvider = Provider<OcrService>(
  (ref) => onWindows ? const NoOcr() : AndroidOcr(),
);

/// Whether to offer recognising text; asked once per run.
final ocrAvailableProvider = FutureProvider<bool>(
  (ref) => ref.watch(ocrServiceProvider).isAvailable(),
);
