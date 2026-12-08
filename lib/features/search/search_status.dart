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
  if (isSearching) return const SearchRunning();
  return const SearchNoMatches();
}
