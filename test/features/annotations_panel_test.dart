import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:pagewick/app/theme/app_theme.dart';
import 'package:pagewick/app/theme/tokens.dart';
import 'package:pagewick/core/storage/database.dart';
import 'package:pagewick/core/storage/tables.dart';
import 'package:pagewick/features/annotations/annotation_geometry.dart';
import 'package:pagewick/features/annotations/annotation_list.dart';
import 'package:pagewick/features/annotations/annotations_exporter.dart';
import 'package:pagewick/features/annotations/annotations_panel.dart';
import 'package:pagewick/features/annotations/annotations_repository.dart';
import 'package:pagewick/features/annotations/text_marks.dart';
import 'package:pagewick/l10n/app_localizations.dart';

import '../app/theme_test.dart' show contrast;
import '../helpers.dart';

const _hash = 'book';
final _at = DateTime(2026, 12, 6);

Annotation _mark(
  int id,
  int page,
  List<PdfRect> lines, {
  AnnotationKind kind = AnnotationKind.highlight,
  String? quote,
  String? note,
}) => Annotation(
  id: id,
  hash: _hash,
  page: page,
  kind: kind,
  color: defaultMarkColor(kind).toARGB32(),
  geometry: encodeLines([for (final line in lines) TextLine(line)]),
  quote: quote,
  note: note,
  createdAt: _at,
  updatedAt: _at,
);

Annotation _note(int id, int page, PdfPoint at, String text) => Annotation(
  id: id,
  hash: _hash,
  page: page,
  kind: AnnotationKind.note,
  color: 0xFFFFD54F,
  geometry: encodePoint(at),
  note: text,
  createdAt: _at,
  updatedAt: _at,
);

void main() {
  final l10n = lookupAppLocalizations(const Locale('en'));
  setUpAll(() => initializeDateFormatting('en'));

  group('the list', () {
    test('runs by page, then down the page, then across', () {
      final entries = annotationEntries([
        _mark(1, 5, [const PdfRect(72, 300, 200, 288)], quote: 'lower'),
        _mark(2, 2, [const PdfRect(72, 700, 200, 688)], quote: 'page two'),
        _note(3, 5, const PdfPoint(500, 650), 'further down'),
        _mark(4, 5, [const PdfRect(72, 700, 200, 688)], quote: 'top left'),
      ]);
      expect(entries.map((e) => e.id), [2, 4, 3, 1]);
    });

    test('a mark covers all its lines; a note a little around its point', () {
      final [mark, note] = annotationEntries([
        _mark(1, 1, [
          const PdfRect(72, 700, 300, 688),
          const PdfRect(72, 686, 150, 674),
        ]),
        _note(2, 1, const PdfPoint(100, 100), 'x'),
      ]);
      expect(mark.area, const PdfRect(72, 700, 300, 674));
      expect(note.area, const PdfRect(76, 124, 124, 76));
    });

    test('leaves out a shape it cannot read; blank words count as none', () {
      final entries = annotationEntries([
        _mark(1, 1, [const PdfRect(72, 700, 300, 688)], quote: '  '),
        _mark(2, 1, const []),
        _note(3, 1, const PdfPoint(1, 2), 'x').copyWith(geometry: 'nonsense'),
      ]);
      expect(entries.map((e) => e.id), [1]);
      expect(entries.single.quote, isNull);
    });
  });

  group('export', () {
    final entries = annotationEntries([
      _mark(1, 1, [
        const PdfRect(72, 700, 300, 688),
      ], quote: 'Chapter one\nbegins *here*'),
      _note(2, 1, const PdfPoint(72, 600), 'Check this.\n\n# not a heading'),
      _mark(3, 4, [
        const PdfRect(72, 700, 300, 688),
      ], kind: AnnotationKind.strikeout),
    ]);

    test('as Markdown: a heading per page, a list under it', () {
      expect(
        exportAnnotations(
          entries,
          documentName: 'field_guide.pdf',
          at: _at,
          l10n: l10n,
          markdown: true,
        ),
        '# Annotations: field\\_guide.pdf\n'
        '\n'
        'Exported from PageWick on December 6, 2026.\n'
        '\n'
        '## Page 1\n'
        '\n'
        '- **Highlight**: “Chapter one begins \\*here\\*”\n'
        '- **Note**: Check this.\n'
        '\n'
        '  \\# not a heading\n'
        '\n'
        '## Page 4\n'
        '\n'
        '- **Strikethrough**\n',
      );
    });

    test('as plain text: the same, without the marks', () {
      expect(
        exportAnnotations(
          entries,
          documentName: 'field_guide.pdf',
          at: _at,
          l10n: l10n,
          markdown: false,
        ),
        'Annotations: field_guide.pdf\n'
        'Exported from PageWick on December 6, 2026.\n'
        '\n'
        'Page 1\n'
        '- Highlight: “Chapter one begins *here*”\n'
        '- Note: Check this.\n'
        '\n'
        '  # not a heading\n'
        '\n'
        'Page 4\n'
        '- Strikethrough\n',
      );
    });

    test('the file is named after the document', () {
      expect(
        annotationsFileName(l10n, 'Field Guide.PDF'),
        'Field Guide - annotations',
      );
      expect(annotationsFileName(l10n, 'notes'), 'notes - annotations');
    });
  });

  group('the Annotations tab', () {
    Future<
      ({
        List<AnnotationEntry> selected,
        List<(AnnotationExportFormat, List<AnnotationEntry>)> exported,
      })
    >
    pump(
      WidgetTester tester,
      List<Annotation> rows, {
      AppStyle style = AppStyle.expressive,
      Brightness brightness = Brightness.light,
    }) async {
      final selected = <AnnotationEntry>[];
      final exported = <(AnnotationExportFormat, List<AnnotationEntry>)>[];
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            // drift's live queries don't advance on the test clock.
            annotationsProvider.overrideWith((ref, hash) => Stream.value(rows)),
          ],
          child: MaterialApp(
            theme: buildTheme(style, brightness),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: Scaffold(
              body: AnnotationsList(
                documentHash: _hash,
                onSelect: selected.add,
                onExport: (format, entries) => exported.add((format, entries)),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      return (selected: selected, exported: exported);
    }

    testWidgets('says how to add one when there are none', (tester) async {
      await pump(tester, const []);
      await pumpUntilFound(tester, find.textContaining('No highlights'));
    });

    testWidgets('lists them under their pages; tapping one goes to it', (
      tester,
    ) async {
      final rows = [
        _mark(1, 3, [const PdfRect(72, 700, 300, 688)], quote: 'Marked'),
        _note(2, 9, const PdfPoint(72, 600), 'A thought'),
      ];
      final result = await pump(tester, rows);
      await pumpUntilFound(tester, find.text('“Marked”'));
      expect(find.text('Page 3'), findsOneWidget);
      expect(find.text('Page 9'), findsOneWidget);
      expect(find.text('A thought'), findsOneWidget);

      await tester.tap(find.text('A thought'));
      expect(result.selected.single.id, 2);
    });

    testWidgets('chips show one kind; Export hands out what is shown', (
      tester,
    ) async {
      final rows = [
        _mark(1, 3, [const PdfRect(72, 700, 300, 688)], quote: 'Marked'),
        _note(2, 9, const PdfPoint(72, 600), 'A thought'),
      ];
      final result = await pump(tester, rows);
      await pumpUntilFound(tester, find.text('“Marked”'));
      // Only the kinds in the document get a chip.
      expect(find.widgetWithText(ChoiceChip, 'Underlines'), findsNothing);

      await tester.tap(find.widgetWithText(ChoiceChip, 'Notes'));
      await tester.pump();
      expect(find.text('“Marked”'), findsNothing);
      expect(find.text('A thought'), findsOneWidget);

      await tester.tap(find.text('Export'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save as Markdown'));
      await tester.pumpAndSettle();
      final (format, entries) = result.exported.single;
      expect(format, AnnotationExportFormat.markdown);
      expect(entries.map((e) => e.id), [2]);

      await tester.tap(find.widgetWithText(ChoiceChip, 'All'));
      await tester.pump();
      expect(find.text('“Marked”'), findsOneWidget);
    });

    testWidgets('Export offers a copy of the PDF with them', (tester) async {
      final rows = [
        _mark(1, 3, [const PdfRect(72, 700, 300, 688)], quote: 'Marked'),
      ];
      final result = await pump(tester, rows);
      await pumpUntilFound(tester, find.text('“Marked”'));

      await tester.tap(find.text('Export'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save a copy with annotations'));
      await tester.pumpAndSettle();
      expect(result.exported.single.$1, AnnotationExportFormat.pdf);
    });

    testWidgets('no chips when there is only one kind', (tester) async {
      final rows = [
        _mark(1, 3, [const PdfRect(72, 700, 300, 688)], quote: 'Marked'),
      ];
      await pump(tester, rows);
      await pumpUntilFound(tester, find.text('“Marked”'));
      expect(find.byType(ChoiceChip), findsNothing);
      expect(find.text('Export'), findsOneWidget);
    });

    testWidgets('each says what it is to TalkBack', (tester) async {
      final semantics = tester.ensureSemantics();
      final rows = [
        _mark(1, 3, [const PdfRect(72, 700, 300, 688)], quote: 'Marked'),
        _mark(2, 3, [
          const PdfRect(72, 600, 300, 588),
        ], kind: AnnotationKind.underline),
      ];
      await pump(tester, rows);
      await pumpUntilFound(tester, find.text('“Marked”'));
      final node = tester.getSemantics(
        find.widgetWithText(ListTile, '“Marked”'),
      );
      expect(node.label, 'Highlight\n“Marked”');
      expect(node.flagsCollection.isButton, isTrue);
      semantics.dispose();
    });

    for (final style in AppStyle.values) {
      for (final brightness in Brightness.values) {
        testWidgets('readable and usable: ${style.name} ${brightness.name}', (
          tester,
        ) async {
          final semantics = tester.ensureSemantics();
          final rows = [
            _mark(1, 3, [const PdfRect(72, 700, 300, 688)], quote: 'Marked'),
            _note(2, 9, const PdfPoint(72, 600), 'A thought'),
          ];
          await pump(tester, rows, style: style, brightness: brightness);
          await pumpUntilFound(tester, find.text('“Marked”'));
          await expectLater(tester, meetsGuideline(textContrastGuideline));
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          // The kind's icon on its colour.
          final context = tester.element(find.byType(AnnotationsList));
          for (final icon in tester.widgetList<Icon>(
            find.descendant(
              of: find.byType(ListTile),
              matching: find.byType(Icon),
            ),
          )) {
            final disc =
                tester
                        .widget<Container>(
                          find
                              .ancestor(
                                of: find.byWidget(icon),
                                matching: find.byType(Container),
                              )
                              .first,
                        )
                        .decoration!
                    as BoxDecoration;
            expect(
              contrast(icon.color!, disc.color!),
              greaterThan(3),
              reason:
                  '${icon.semanticLabel} in ${Theme.of(context).brightness}',
            );
          }
          semantics.dispose();
        });
      }
    }
  });
}
