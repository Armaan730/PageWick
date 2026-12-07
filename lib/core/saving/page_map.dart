import 'dart:math' as math;

import 'package:flutter/foundation.dart' show immutable, listEquals;

/// Where each page of a saved PDF came from, so bookmarks, annotations and
/// the reading position can follow their pages (PLAN.md Phase 11).
///
/// `sources[i]` is the old page (1-based) that new page `i + 1` is, or null
/// for a page that came from somewhere else (another PDF). An old page that
/// appears nowhere was deleted; one that appears twice was duplicated.
/// Turning a page doesn't matter here: annotations are kept in the
/// unrotated page's coordinates, which turning doesn't change.
@immutable
class PageMap {
  const PageMap(this.sources);

  /// The pages unchanged: 1 → 1, 2 → 2 …
  PageMap.identity(int pageCount)
    : sources = [for (var page = 1; page <= pageCount; page++) page];

  final List<int?> sources;

  int get pageCount => sources.length;

  /// The new pages (1-based, in order) that show old page [oldPage]; empty
  /// when it was deleted.
  List<int> newPagesOf(int oldPage) => [
    for (var i = 0; i < sources.length; i++)
      if (sources[i] == oldPage) i + 1,
  ];

  /// Where the reader should be after saving: the first copy of
  /// [oldPage], or, when it was deleted, the nearest page kept before it
  /// (else after it, else page 1).
  int newPageFor(int oldPage) {
    final same = newPagesOf(oldPage);
    if (same.isNotEmpty) return same.first;
    for (var before = oldPage - 1; before >= 1; before--) {
      final found = newPagesOf(before);
      if (found.isNotEmpty) return found.first;
    }
    final kept = sources.whereType<int>().where((page) => page > oldPage);
    if (kept.isEmpty) return 1;
    return newPagesOf(kept.reduce(math.min)).first;
  }

  @override
  bool operator ==(Object other) =>
      other is PageMap && listEquals(other.sources, sources);

  @override
  int get hashCode => Object.hashAll(sources);

  @override
  String toString() => 'PageMap($sources)';
}
