/// Moving pages about, for Organise pages and New PDF: one page, or several
/// that move together and end up side by side, in the order they had.
library;

/// [pages] while [dragged] is held over [over]: every page of [group] goes
/// there, taking [over]'s place. The same list when there's nothing to do.
List<T> movedOver<T>(
  List<T> pages, {
  required Set<T> group,
  required T dragged,
  required T over,
}) {
  final from = pages.indexOf(dragged);
  final to = pages.indexOf(over);
  if (from < 0 || to < 0 || group.contains(over)) return pages;
  final others = [
    for (final page in pages)
      if (!group.contains(page)) page,
  ];
  // Dragged forwards, it goes after the page it's over; backwards, before.
  final at = others.indexOf(over) + (from < to ? 1 : 0);
  return others..insertAll(at, pages.where(group.contains).toList());
}

/// [pages] with [group] put after the page numbered [after]; 0 puts them
/// first. If that page is moving too, after the last one before it that
/// isn't.
List<T> movedAfter<T>(List<T> pages, Set<T> group, int after) {
  final others = [
    for (final page in pages)
      if (!group.contains(page)) page,
  ];
  final at = pages.take(after).where((page) => !group.contains(page)).length;
  return others..insertAll(at, pages.where(group.contains).toList());
}
