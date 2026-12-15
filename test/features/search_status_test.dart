import 'package:flutter_test/flutter_test.dart';
import 'package:pagewick/features/search/search_status.dart';

SearchStatus status({
  bool searchable = true,
  String query = 'fox',
  bool isSearching = false,
  int matchCount = 0,
  int? currentIndex,
  bool limitReached = false,
}) => describeSearch(
  searchable: searchable,
  query: query,
  isSearching: isSearching,
  matchCount: matchCount,
  currentIndex: currentIndex,
  limitReached: limitReached,
);

void main() {
  test('a scanned PDF says there is nothing to search', () {
    expect(status(searchable: false), isA<SearchUnavailable>());
  });

  test('nothing typed yet shows nothing', () {
    expect(status(query: '   '), isA<SearchIdle>());
  });

  test('while scanning with no match yet, it says so', () {
    expect(status(isSearching: true), isA<SearchRunning>());
  });

  test('matches show as soon as they are found, 1-based', () {
    final s = status(isSearching: true, matchCount: 27, currentIndex: 2);
    expect(s, isA<SearchMatches>());
    s as SearchMatches;
    expect((s.current, s.total, s.more), (3, 27, false));
  });

  test('hitting the result cap is flagged as "more"', () {
    final s = status(
      matchCount: 1000,
      currentIndex: 0,
      limitReached: true,
    ) as SearchMatches;
    expect(s.more, isTrue);
  });

  test('a finished search without matches says no matches', () {
    expect(status(), isA<SearchNoMatches>());
  });

  test('matches with none picked yet say how many, not "no matches"', () {
    // The search ran again without moving the view: after the view changed,
    // or recognised text arrived.
    final s = status(matchCount: 27) as SearchFound;
    expect((s.total, s.more), (27, false));
    expect(status(isSearching: true, matchCount: 3), isA<SearchFound>());
    expect(
      (status(matchCount: 1000, limitReached: true) as SearchFound).more,
      isTrue,
    );
  });

  group('previous and next with no match picked start from the page', () {
    const pages = [2, 5, 5, 9];
    test('next: the first match on or after it', () {
      expect(matchFrom(pages, 5, forward: true), 1);
      expect(matchFrom(pages, 6, forward: true), 3);
      expect(matchFrom(pages, 1, forward: true), 0);
    });
    test('previous: the last match on or before it', () {
      expect(matchFrom(pages, 5, forward: false), 2);
      expect(matchFrom(pages, 8, forward: false), 2);
      expect(matchFrom(pages, 9, forward: false), 3);
    });
    test('past either end it wraps round', () {
      expect(matchFrom(pages, 10, forward: true), 0);
      expect(matchFrom(pages, 1, forward: false), 3);
    });
    test('no matches: nowhere to go', () {
      expect(matchFrom(const [], 4, forward: true), isNull);
    });
  });
}
