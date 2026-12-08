import 'dart:convert';

import 'package:pdfrx/pdfrx.dart';

import 'recognised_page.dart';

// How a recognised page's lines are kept in `ocr_pages.lines`: a JSON list
// with one object per line, its block, its text and its words, each word
// with its box on the page (left, top, right, bottom in points, y up),
// rounded to a tenth of a point:
//   [{"b":0,"t":"Hello there","w":[["Hello",72,720,108,702],...]}, ...]
// A line's box isn't stored: it's the words' boxes together.

String encodeOcrLines(List<OcrLine> lines) => jsonEncode([
  for (final line in lines)
    {
      'b': line.block,
      't': line.text,
      'w': [
        for (final word in line.words)
          [
            word.text,
            _round(word.box.left),
            _round(word.box.top),
            _round(word.box.right),
            _round(word.box.bottom),
          ],
      ],
    },
]);

num _round(double value) {
  final tenths = (value * 10).round();
  return tenths % 10 == 0 ? tenths ~/ 10 : tenths / 10;
}

/// The lines in [json], or none when it can't be read. Lines without words
/// are left out: they have nowhere to be.
List<OcrLine> decodeOcrLines(String json) {
  try {
    return [
      for (final line in (jsonDecode(json) as List).cast<Map>())
        if (_wordsOf(line['w'] as List) case final words when words.isNotEmpty)
          OcrLine(
            block: line['b'] as int,
            text: line['t'] as String,
            box: words.map((w) => w.box).reduce((a, b) => a.merge(b)),
            words: words,
          ),
    ];
  } on Object {
    return const [];
  }
}

List<OcrWord> _wordsOf(List<Object?> words) => [
  for (final word in words.cast<List>())
    OcrWord(
      word[0] as String,
      PdfRect(
        (word[1] as num).toDouble(),
        (word[2] as num).toDouble(),
        (word[3] as num).toDouble(),
        (word[4] as num).toDouble(),
      ),
    ),
];
