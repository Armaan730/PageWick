import 'package:path/path.dart' as p;

import '../../core/pdf/pdf_service.dart';

/// How small to make a PDF.
enum CompressChoice { sharp, balanced, small, limit }

const sharpLevel = ShrinkLevel(200, 75);
const balancedLevel = ShrinkLevel(150, 60);

/// The smallest offered: below this, small print falls apart.
const smallLevel = ShrinkLevel(110, 45);

/// Everything a size limit may need, sharpest first. The first three choices
/// are among them.
const compressLevels = [
  sharpLevel,
  balancedLevel,
  ShrinkLevel(130, 50),
  smallLevel,
];

/// Limits websites and email have, in bytes. Counted in thousands: a file
/// under 2 MB that way is also under it counted in 1024s.
const _limits = [
  200000, 500000, 1000000, 2000000, 5000000, 10000000, 20000000, //
];

/// "Book.pdf" becomes "Book (smaller).pdf".
String smallerCopyName(String displayName) =>
    '${p.basenameWithoutExtension(displayName)} (smaller).pdf';

/// 500000 → "500 KB", 1500000 → "1.5 MB". In thousands like the limits, so
/// that a size here can be held against one; `formatBytes` counts in 1024s.
String sizeLabel(int bytes) {
  if (bytes < 999500) return '${(bytes / 1000).round()} KB';
  final text = (bytes / 1000000).toStringAsFixed(1);
  return '${text.endsWith('.0') ? text.substring(0, text.length - 2) : text} '
      'MB';
}

extension CompressSizes on PdfShrinker {
  /// The smallest it gets while small print can still be read.
  int get smallest => sizeAt(smallLevel);

  /// Whether [level] makes enough of a difference to be offered.
  bool helps(ShrinkLevel level) =>
      hasImages && sizeAt(level) <= bytesBefore * 0.9;

  /// The levels that should keep it under [limit], sharpest first.
  List<ShrinkLevel> levelsUnder(int limit) => [
    for (final level in compressLevels)
      if (sizeAt(level) <= limit) level,
  ];

  /// The usual limits this PDF can meet, and the largest it can't.
  ({List<int> possible, int? tooSmall}) get usualLimits {
    final small = smallest;
    return (
      possible: [
        for (final limit in _limits)
          if (limit >= small && limit < bytesBefore) limit,
      ],
      tooSmall: _limits.where((limit) => limit < small).lastOrNull,
    );
  }
}
