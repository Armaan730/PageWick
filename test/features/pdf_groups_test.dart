import 'package:flutter_test/flutter_test.dart';
import 'package:pagewick/core/platform/document_source.dart';
import 'package:pagewick/features/library/all_pdfs.dart';
import 'package:pagewick/features/library/pdf_groups.dart';

PdfFileInfo _pdf(String name, {DateTime? modified, int size = 1}) =>
    PdfFileInfo(
      path: '/storage/emulated/0/Download/$name',
      name: name,
      sizeBytes: size,
      modified: modified ?? DateTime(2026),
    );

void main() {
  group('by date', () {
    // A Thursday.
    final now = DateTime(2026, 12, 10, 15);
    String key(DateTime modified, {int firstDayOfWeek = 1}) => pdfGroupKey(
      _pdf('a.pdf', modified: modified),
      AllPdfsSort.date,
      now: now,
      firstDayOfWeek: firstDayOfWeek,
    );

    test('today, this week, this month, earlier this year, then years', () {
      expect(key(DateTime(2026, 12, 10, 0, 1)), DateGroups.today);
      // Monday is the week's first day.
      expect(key(DateTime(2026, 12, 7)), DateGroups.thisWeek);
      expect(key(DateTime(2026, 12, 6, 23)), DateGroups.thisMonth);
      expect(key(DateTime(2026, 12, 1)), DateGroups.thisMonth);
      expect(key(DateTime(2026, 11, 30)), DateGroups.thisYear);
      expect(key(DateTime(2026, 1, 1)), DateGroups.thisYear);
      expect(key(DateTime(2025, 12, 31)), '2025');
      expect(key(DateTime(2019, 6, 1)), '2019');
    });

    test('weeks start where the language says', () {
      // With Sunday first, Sunday the 6th is this week.
      expect(
        key(DateTime(2026, 12, 6), firstDayOfWeek: 0),
        DateGroups.thisWeek,
      );
      expect(
        key(DateTime(2026, 12, 5), firstDayOfWeek: 0),
        DateGroups.thisMonth,
      );
    });

    test('a date ahead of the clock counts as today', () {
      expect(key(DateTime(2027, 2, 1)), DateGroups.today);
    });

    test('a week that began last month comes before this month', () {
      // Wednesday 2 December: the week began on Monday 30 November.
      final early = DateTime(2026, 12, 2);
      String keyOn(DateTime modified) => pdfGroupKey(
        _pdf('a.pdf', modified: modified),
        AllPdfsSort.date,
        now: early,
      );
      expect(keyOn(DateTime(2026, 11, 30)), DateGroups.thisWeek);
      expect(keyOn(DateTime(2026, 11, 29)), DateGroups.thisYear);
    });
  });

  test('sizes: over 10 MB, 1 to 10 MB, under 1 MB', () {
    const mb = 1024 * 1024;
    String key(int size) => pdfGroupKey(
      _pdf('a.pdf', size: size),
      AllPdfsSort.size,
      now: DateTime(2026),
    );
    expect(key(10 * mb + 1), SizeGroups.over10);
    expect(key(10 * mb), SizeGroups.from1To10);
    expect(key(mb), SizeGroups.from1To10);
    expect(key(mb - 1), SizeGroups.under1);
  });

  group('by name', () {
    test('the first letter, in capitals, or # for digits and signs', () {
      expect(nameLetter('atlas.pdf'), 'A');
      expect(nameLetter('Zebra.pdf'), 'Z');
      expect(nameLetter('2025 taxes.pdf'), '#');
      expect(nameLetter('_draft.pdf'), '#');
      expect(nameLetter('élan.pdf'), 'É');
      expect(nameLetter('हिंदी.pdf'), 'ह');
    });

    test('sorting keeps each letter together, # first', () {
      final sorted = filterAndSortPdfs(
        [
          _pdf('zoo.pdf'),
          _pdf('~notes.pdf'),
          _pdf('Bird.pdf'),
          _pdf('2025.pdf'),
          _pdf('apple.pdf'),
          _pdf('banana.pdf'),
        ],
        '',
        AllPdfsSort.name,
      );
      expect(
        [for (final pdf in sorted) pdf.name],
        [
          '2025.pdf',
          '~notes.pdf',
          'apple.pdf',
          'banana.pdf',
          'Bird.pdf',
          'zoo.pdf',
        ],
      );
      final groups = groupPdfs(sorted, AllPdfsSort.name, now: DateTime(2026));
      expect([for (final g in groups) g.key], ['#', 'A', 'B', 'Z']);
      expect(groups[2].pdfs.length, 2);
    });
  });

  test('a heading is there only when it has PDFs', () {
    final now = DateTime(2026, 12, 10);
    final groups = groupPdfs(
      [
        _pdf('a.pdf', modified: DateTime(2026, 12, 10)),
        _pdf('b.pdf', modified: DateTime(2026, 3, 1)),
        _pdf('c.pdf', modified: DateTime(2024, 3, 1)),
        _pdf('d.pdf', modified: DateTime(2024, 1, 1)),
      ],
      AllPdfsSort.date,
      now: now,
    );
    expect(
      [for (final g in groups) g.key],
      [DateGroups.today, DateGroups.thisYear, '2024'],
    );
    expect(groups.last.pdfs.length, 2);
  });
}
