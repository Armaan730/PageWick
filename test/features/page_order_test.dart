import 'package:flutter_test/flutter_test.dart';
import 'package:pagewick/features/tools/page_order.dart';
import 'package:pagewick/features/tools/tool_sheets.dart';

void main() {
  const pages = [1, 2, 3, 4, 5, 6];

  test('a page dragged over another takes its place', () {
    List<int> drag(int page, int over) =>
        movedOver(pages, group: {page}, dragged: page, over: over);
    expect(drag(1, 3), [2, 3, 1, 4, 5, 6]);
    expect(drag(5, 2), [1, 5, 2, 3, 4, 6]);
    expect(drag(6, 5), [1, 2, 3, 4, 6, 5]);
  });

  test('selected pages go along and end up side by side', () {
    List<int> drag(int over) =>
        movedOver(pages, group: {2, 5, 6}, dragged: 5, over: over);
    expect(drag(1), [2, 5, 6, 1, 3, 4]);
    // Over one of themselves: nothing to do.
    expect(drag(6), same(pages));
    expect(movedOver(pages, group: {1, 3}, dragged: 1, over: 5), [
      2,
      4,
      5,
      1,
      3,
      6,
    ]);
  });

  test('moves pages after a page, to the start or to the end', () {
    expect(movedAfter(pages, {2, 5}, 0), [2, 5, 1, 3, 4, 6]);
    expect(movedAfter(pages, {2, 5}, 6), [1, 3, 4, 6, 2, 5]);
    expect(movedAfter(pages, {1}, 4), [2, 3, 4, 1, 5, 6]);
    expect(movedAfter(pages, {6}, 1), [1, 6, 2, 3, 4, 5]);
    // After a page that moves too: after the last one before it that stays.
    expect(movedAfter(pages, {2, 3}, 3), [1, 2, 3, 4, 5, 6]);
  });

  test('a typed name becomes a file name Android and Windows accept', () {
    expect(pdfFileName('Field guide'), 'Field guide.pdf');
    expect(pdfFileName(' Notes.PDF '), 'Notes.pdf');
    expect(pdfFileName('a/b: c?'), 'a b  c.pdf');
    expect(pdfFileName('..hidden'), 'hidden.pdf');
    expect(pdfFileName('v1.2'), 'v1.2.pdf');
    for (final empty in ['', '  ', '.pdf', '///', '...']) {
      expect(pdfFileName(empty), isNull, reason: '"$empty"');
    }
    // 100 Hindi letters are 300 bytes, more than a file name may have.
    final long = pdfFileName('क' * 100)!;
    expect(long, '${'क' * 66}.pdf');
  });
}
