import 'package:flutter_test/flutter_test.dart';
import 'package:pagewick/features/search/search_status.dart';

SearchStatus status({
  bool hasTextLayer = true,
  String query = 'fox',
  bool isSearching = false,
  int matchCount = 0,
  int? currentIndex,
  bool limitReached = false,
}) => describeSearch(
  hasTextLayer: hasTextLayer,
  query: query,
  isSearching: isSearching,
  matchCount: matchCount,
  currentIndex: currentIndex,
  limitReached: limitReached,
);

void main() {
  test('a scanned PDF says there is nothing to search', () {
    expect(status(hasTextLayer: false), isA<SearchUnavailable>());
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
}
