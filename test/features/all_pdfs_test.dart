import 'package:flutter_test/flutter_test.dart';
import 'package:pagewick/core/platform/document_source.dart';
import 'package:pagewick/features/library/all_pdfs.dart';

PdfFileInfo pdf(String name, {int size = 1, int day = 1}) => PdfFileInfo(
  path: '/storage/emulated/0/Download/$name',
  name: name,
  sizeBytes: size,
  modified: DateTime(2026, 11, day),
);

void main() {
  final pdfs = [
    pdf('Tax return 2025.pdf', size: 300, day: 3),
    pdf('bus ticket.pdf', size: 10, day: 20),
    pdf('Atlas.pdf', size: 9000, day: 1),
  ];
  List<String> names(String query, AllPdfsSort sort) =>
      filterAndSortPdfs(pdfs, query, sort).map((p) => p.name).toList();

  test('sorts by name, ignoring case', () {
    expect(names('', AllPdfsSort.name), [
      'Atlas.pdf',
      'bus ticket.pdf',
      'Tax return 2025.pdf',
    ]);
  });

  test('sorts by date, newest first', () {
    expect(names('', AllPdfsSort.date).first, 'bus ticket.pdf');
  });

  test('sorts by size, biggest first', () {
    expect(names('', AllPdfsSort.size).first, 'Atlas.pdf');
  });

  test('search matches part of the name, ignoring case', () {
    expect(names('TAX', AllPdfsSort.name), ['Tax return 2025.pdf']);
    expect(names(' ticket ', AllPdfsSort.name), ['bus ticket.pdf']);
    expect(names('missing', AllPdfsSort.name), isEmpty);
  });
}
