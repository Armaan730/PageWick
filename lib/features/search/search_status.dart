/// What the search bar's counter should say, worked out from the searcher's
/// state. Kept free of Flutter so it can be unit-tested.
sealed class SearchStatus {
  const SearchStatus();
}

/// Nothing typed yet.
final class SearchIdle extends SearchStatus {
  const SearchIdle();
}

/// The document has no text to search: a scanned PDF whose text hasn't been
/// recognised.
final class SearchUnavailable extends SearchStatus {
  const SearchUnavailable();
}

/// Still scanning pages, nothing found yet. (No percentage: the scan starts
/// at the current page and wraps round, so a percentage would jump about.)
final class SearchRunning extends SearchStatus {
  const SearchRunning();
}

/// Done, and nothing matched.
final class SearchNoMatches extends SearchStatus {
  const SearchNoMatches();
}

/// [current] of [total] (1-based). [more] when the result cap was hit.
final class SearchMatches extends SearchStatus {
  const SearchMatches(this.current, this.total, {this.more = false});
  final int current;
  final int total;
  final bool more;
}

/// [total] matches found, none of them picked yet: the search was run
/// again without moving the view (the view changed, or recognised text
/// arrived), so previous and next start from the page being read.
final class SearchFound extends SearchStatus {
  const SearchFound(this.total, {this.more = false});
  final int total;
  final bool more;
}

SearchStatus describeSearch({
  required bool searchable,
  required String query,
  required bool isSearching,
  required int matchCount,
  required int? currentIndex,
  required bool limitReached,
}) {
  if (!searchable) return const SearchUnavailable();
  if (query.trim().isEmpty) return const SearchIdle();
  if (matchCount > 0 && currentIndex != null) {
    // Matches show as soon as they're found, even while the scan goes on.
    return SearchMatches(currentIndex + 1, matchCount, more: limitReached);
  }
  if (matchCount > 0) return SearchFound(matchCount, more: limitReached);
  if (isSearching) return const SearchRunning();
  return const SearchNoMatches();
}

/// The match previous or next goes to when none is picked yet: the first at
/// or after [page] going forward, the last at or before it going back,
/// wrapping round at the ends. [matchPages] is each match's page, in order.
/// Null when there are no matches.
int? matchFrom(List<int> matchPages, int page, {required bool forward}) {
  if (matchPages.isEmpty) return null;
  if (forward) {
    final i = matchPages.indexWhere((p) => p >= page);
    return i == -1 ? 0 : i;
  }
  final i = matchPages.lastIndexWhere((p) => p <= page);
  return i == -1 ? matchPages.length - 1 : i;
}

/// A match in a page's [text], from [start] to [end], with a few words of
/// what's round it on one line, for the list of matches.
({String before, String found, String after}) matchInContext(
  String text,
  int start,
  int end,
) {
  const most = 32;
  String line(String part) => part.replaceAll(RegExp(r'\s+'), ' ');
  var from = start > most ? start - most : 0;
  // Not from the middle of a word, unless it's a very long one.
  if (from > 0) {
    final space = text.indexOf(RegExp(r'\s'), from);
    if (space >= 0 && space < start) from = space + 1;
  }
  // The list cuts off the end where there's no more room.
  final to = end + 120 < text.length ? end + 120 : text.length;
  final before = line(text.substring(from, start));
  return (
    before: from == 0 ? before.trimLeft() : '…$before',
    found: line(text.substring(start, end)),
    after: line(text.substring(end, to)),
  );
}
