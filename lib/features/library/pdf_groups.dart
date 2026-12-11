import '../../core/platform/document_source.dart';

/// How All PDFs is sorted. Each sort has its own headings (see [groupPdfs]).
enum AllPdfsSort { name, date, size }

/// A heading in All PDFs and the PDFs under it, in the list's order.
class PdfGroup {
  const PdfGroup(this.key, this.pdfs);

  /// What the heading says, before translation: a letter or `#` when sorted
  /// by name, one of [DateGroups] or a year ("2025"), or one of
  /// [SizeGroups].
  final String key;
  final List<PdfFileInfo> pdfs;
}

/// The date headings, newest first. Older years are headed by the year.
abstract final class DateGroups {
  static const today = 'today';
  static const thisWeek = 'thisWeek';
  static const thisMonth = 'thisMonth';
  static const thisYear = 'thisYear';
}

/// The size headings, biggest first.
abstract final class SizeGroups {
  static const over10 = 'over10';
  static const from1To10 = '1to10';
  static const under1 = 'under1';
}

const _mb = 1024 * 1024;

/// The letter [name] is filed under: its first letter in capitals, in any
/// alphabet, or `#` for a digit or a sign.
String nameLetter(String name) {
  if (name.isEmpty) return '#';
  final first = String.fromCharCode(name.runes.first);
  if (!_letter.hasMatch(first)) return '#';
  // One letter, even where a capital would be two.
  return String.fromCharCode(first.toUpperCase().runes.first);
}

final _letter = RegExp(r'^\p{L}$', unicode: true);

/// Orders names as [groupPdfs] heads them: `#` first, then by letter, then
/// by the whole name, ignoring case.
int compareNames(String a, String b) {
  final byLetter = _letterRank(nameLetter(a))
      .compareTo(_letterRank(nameLetter(b)));
  return byLetter != 0 ? byLetter : a.toLowerCase().compareTo(b.toLowerCase());
}

int _letterRank(String letter) => letter == '#' ? -1 : letter.runes.first;

/// The heading [pdf] goes under in [sort].
///
/// By date it's Today, This week, This month, Earlier this year, then the
/// year. Weeks start on [firstDayOfWeek] (0 is Sunday, as in Flutter's
/// `MaterialLocalizations.firstDayOfWeekIndex`). A date after [now] (a clock
/// set wrong) counts as today. Sizes are counted in 1024s, as `formatBytes`
/// shows them.
String pdfGroupKey(
  PdfFileInfo pdf,
  AllPdfsSort sort, {
  required DateTime now,
  int firstDayOfWeek = 1,
}) {
  switch (sort) {
    case AllPdfsSort.name:
      return nameLetter(pdf.name);
    case AllPdfsSort.size:
      return pdf.sizeBytes > 10 * _mb
          ? SizeGroups.over10
          : pdf.sizeBytes >= _mb
          ? SizeGroups.from1To10
          : SizeGroups.under1;
    case AllPdfsSort.date:
      final today = DateTime(now.year, now.month, now.day);
      final day = pdf.modified;
      if (!day.isBefore(today)) return DateGroups.today;
      // Days back to the week's first day (weekday 7 is Sunday).
      final intoWeek = (today.weekday % 7 - firstDayOfWeek) % 7;
      final weekStart = DateTime(today.year, today.month, today.day - intoWeek);
      if (!day.isBefore(weekStart)) return DateGroups.thisWeek;
      if (day.year == today.year && day.month == today.month) {
        return DateGroups.thisMonth;
      }
      if (day.year == today.year) return DateGroups.thisYear;
      return '${day.year}';
  }
}

/// Splits [sorted] (already in [sort]'s order) under its headings. A
/// heading that has no PDFs isn't there.
List<PdfGroup> groupPdfs(
  List<PdfFileInfo> sorted,
  AllPdfsSort sort, {
  required DateTime now,
  int firstDayOfWeek = 1,
}) {
  final groups = <PdfGroup>[];
  for (final pdf in sorted) {
    final key = pdfGroupKey(
      pdf,
      sort,
      now: now,
      firstDayOfWeek: firstDayOfWeek,
    );
    if (groups.isEmpty || groups.last.key != key) {
      groups.add(PdfGroup(key, []));
    }
    groups.last.pdfs.add(pdf);
  }
  return groups;
}
