/// Why [parsePageRanges] couldn't read what was typed.
enum PageRangeError {
  /// Nothing typed.
  empty,

  /// Something that isn't a page number or a range of them.
  notUnderstood,

  /// A page number below 1 or past the last page.
  outOfRange,
}

/// The result of [parsePageRanges]: the ranges, or why there are none.
class ParsedRanges {
  const ParsedRanges._(this.ranges, this.error);

  /// Each range as its pages, in the order typed. "10-8" counts down.
  final List<List<int>> ranges;
  final PageRangeError? error;

  bool get isValid => error == null;

  /// Every page of every range, in order: what "Extract" saves.
  List<int> get pages => [for (final range in ranges) ...range];
}

final _range = RegExp(r'^(\d+)\s*(?:[-–—]\s*(\d+))?$');

/// Reads page ranges as people type them: "1-3, 7, 10-12". Commas or
/// semicolons separate them; a dash, en dash or em dash joins a range.
ParsedRanges parsePageRanges(String text, int pageCount) {
  final parts = text
      .split(RegExp(r'[,;]'))
      .map((part) => part.trim())
      .where((part) => part.isNotEmpty)
      .toList();
  if (parts.isEmpty) return const ParsedRanges._([], PageRangeError.empty);
  final ranges = <List<int>>[];
  for (final part in parts) {
    final match = _range.firstMatch(part);
    if (match == null) {
      return const ParsedRanges._([], PageRangeError.notUnderstood);
    }
    // Too many digits for an int is beyond the last page too.
    final from = int.tryParse(match[1]!);
    final to = match[2] == null ? from : int.tryParse(match[2]!);
    if (from == null ||
        to == null ||
        from < 1 ||
        to < 1 ||
        from > pageCount ||
        to > pageCount) {
      return const ParsedRanges._([], PageRangeError.outOfRange);
    }
    final step = to >= from ? 1 : -1;
    ranges.add([for (var page = from; page != to + step; page += step) page]);
  }
  return ParsedRanges._(ranges, null);
}

/// [pageCount] pages in runs of [size]: 1-10, 11-20 … (the last may be
/// shorter).
List<List<int>> everyNPages(int pageCount, int size) => [
  for (var start = 1; start <= pageCount; start += size)
    [
      for (var page = start; page < start + size && page <= pageCount; page++)
        page,
    ],
];

/// Pages written back the short way, for file names: [1, 2, 3, 7] is
/// "1-3, 7".
String describePages(List<int> pages) {
  final parts = <String>[];
  var i = 0;
  while (i < pages.length) {
    var end = i;
    while (end + 1 < pages.length && pages[end + 1] == pages[end] + 1) {
      end++;
    }
    parts.add(end > i ? '${pages[i]}-${pages[end]}' : '${pages[i]}');
    i = end + 1;
  }
  return parts.join(', ');
}
