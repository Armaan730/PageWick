/// Pages picked by tapping, kept in step with the page numbers typed.
library;

/// [picked] without [page], or with it: in its place while the pages are in
/// order, else at the end, so an order the user typed is left alone.
List<int> togglePage(List<int> picked, int page) {
  if (picked.contains(page)) {
    return [
      for (final other in picked)
        if (other != page) other,
    ];
  }
  return _added(picked, [page]);
}

/// [picked] with every page from [from] to [to], either way round.
List<int> addPagesBetween(List<int> picked, int from, int to) {
  final has = picked.toSet();
  final (first, last) = from <= to ? (from, to) : (to, from);
  return _added(picked, [
    for (var page = first; page <= last; page++)
      if (!has.contains(page)) page,
  ]);
}

List<int> _added(List<int> picked, List<int> pages) {
  final inOrder = _ascending(picked);
  final all = [...picked, ...pages];
  return inOrder ? (all..sort()) : all;
}

bool _ascending(List<int> pages) {
  for (var i = 1; i < pages.length; i++) {
    if (pages[i] <= pages[i - 1]) return false;
  }
  return true;
}
