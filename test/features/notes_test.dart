import 'package:drift/native.dart';
import 'package:flutter/semantics.dart' show SemanticsAction;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:pagewick/app/theme/app_theme.dart';
import 'package:pagewick/app/theme/tokens.dart';
import 'package:pagewick/core/storage/database.dart';
import 'package:pagewick/core/storage/tables.dart';
import 'package:pagewick/features/annotations/annotation_geometry.dart';
import 'package:pagewick/features/annotations/annotations_repository.dart';
import 'package:pagewick/features/annotations/note_editor.dart';
import 'package:pagewick/features/annotations/notes.dart';
import 'package:pagewick/l10n/app_localizations.dart';

/// A US Letter page (612 × 792 points), turned by [rotation].
class _Page extends Fake implements PdfPage {
  _Page([this.rotation = PdfPageRotation.none]);

  @override
  final PdfPageRotation rotation;

  @override
  double get width => rotation.index.isOdd ? 792 : 612;

  @override
  double get height => rotation.index.isOdd ? 612 : 792;
}

Annotation _row(int id, int page, AnnotationKind kind, String geometry) =>
    Annotation(
      id: id,
      hash: 'a',
      page: page,
      kind: kind,
      color: defaultNoteColor.toARGB32(),
      geometry: geometry,
      note: 'Note $id',
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );

Widget _app(Widget home) => MaterialApp(
  theme: buildTheme(AppStyle.expressive, Brightness.light),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  home: home,
);

void main() {
  test('a note position comes back as saved', () {
    final saved = encodePoint(const PdfPoint(100.456, 700));
    expect(saved, '[100.46,700]');
    expect(decodePoint(saved), const PdfPoint(100.46, 700));
    expect(decodePoint('[[1,2,3,4]]'), isNull);
    expect(decodePoint('nonsense'), isNull);
  });

  test('notes are grouped by page; one with a bad position is left out', () {
    final byPage = notesByPage([
      _row(1, 2, AnnotationKind.note, '[72,720]'),
      _row(2, 2, AnnotationKind.highlight, '[[72,712,200,700]]'),
      _row(3, 4, AnnotationKind.note, 'damaged'),
    ]);
    expect(byPage.keys, [2]);
    final note = byPage[2]!.single;
    expect(note.id, 1);
    expect(note.point, const PdfPoint(72, 720));
    expect(note.text, 'Note 1');
  });

  group('a note placed without tapping (TalkBack)', () {
    test('goes near the top left of the page', () {
      expect(cornerNotePoint(_Page()), const PdfPoint(36, 792 - 36));
    });

    test('is still at the top left on screen when the view is rotated', () {
      final page = _Page(PdfPageRotation.clockwise90);
      final onScreen = cornerNotePoint(page).toOffset(page: page);
      expect(onScreen.dx, closeTo(36, 0.001));
      expect(onScreen.dy, closeTo(36, 0.001));
    });
  });

  test('the repository adds, rewrites and deletes notes', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final annotations = AnnotationsRepository(db);
    final at = DateTime(2026, 12, 6, 12);

    final id = await annotations.addNote(
      'a',
      page: 3,
      point: const PdfPoint(100, 600),
      text: 'Check this figure',
      color: defaultNoteColor.toARGB32(),
      at: at,
    );
    final note = notesByPage(await annotations.watch('a').first)[3]!.single;
    expect(note.text, 'Check this figure');
    expect(note.point, const PdfPoint(100, 600));

    await annotations.setNote(
      id,
      'Checked',
      at: at.add(const Duration(hours: 1)),
    );
    final row = (await annotations.watch('a').first).single;
    expect(row.note, 'Checked');
    expect(row.updatedAt, at.add(const Duration(hours: 1)));
    expect(row.createdAt, at);

    await annotations.delete(id);
    expect(await annotations.watch('a').first, isEmpty);
  });

  group('note editor', () {
    Future<List<NoteEdit?>> open(
      WidgetTester tester, {
      String? text,
      bool comment = false,
    }) async {
      final results = <NoteEdit?>[];
      await tester.pumpWidget(
        _app(
          Builder(
            builder: (context) => TextButton(
              onPressed: () async => results.add(
                await showNoteEditor(context, text: text, comment: comment),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      return results;
    }

    FilledButton save(WidgetTester tester) =>
        tester.widget(find.widgetWithText(FilledButton, 'Save'));

    testWidgets('a new note can be saved once it has words', (tester) async {
      final results = await open(tester);
      expect(find.text('Delete'), findsNothing);
      expect(save(tester).onPressed, isNull);

      await tester.enterText(find.byType(TextField), '   ');
      await tester.pump();
      expect(save(tester).onPressed, isNull, reason: 'only spaces');

      await tester.enterText(find.byType(TextField), '  Ask about this  ');
      await tester.pump();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect((results.single! as NoteSaved).text, 'Ask about this');
    });

    testWidgets('an existing note shows its words and can be deleted', (
      tester,
    ) async {
      final results = await open(tester, text: 'Old words');
      expect(find.text('Old words'), findsOneWidget);
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(results.single, isA<NoteDeleted>());
    });

    testWidgets('a comment on marked text is titled as a comment', (
      tester,
    ) async {
      await open(tester, comment: true);
      expect(find.text('Comment'), findsOneWidget);
      expect(find.text('Write a comment'), findsOneWidget);
      expect(find.text('Note'), findsNothing);
    });

    testWidgets('Cancel changes nothing', (tester) async {
      final results = await open(tester, text: 'Old words');
      await tester.enterText(find.byType(TextField), 'New words');
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(results.single, isNull);
    });
  });

  testWidgets('TalkBack reads a note icon as a button with its words', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    var opened = 0;
    await tester.pumpWidget(
      _app(
        Scaffold(
          body: Center(
            child: SizedBox.square(
              dimension: NoteIcon.size,
              child: NoteIcon(
                note: const NoteMark(
                  id: 1,
                  point: PdfPoint(0, 0),
                  color: defaultNoteColor,
                  text: 'Check the date',
                ),
                onOpen: () => opened++,
              ),
            ),
          ),
        ),
      ),
    );
    expect(
      tester.getSemantics(find.byType(NoteIcon)),
      matchesSemantics(
        label: 'Note: Check the date',
        isButton: true,
        hasTapAction: true,
      ),
    );
    final node = tester.getSemantics(find.byType(NoteIcon));
    node.owner!.performAction(node.id, SemanticsAction.tap);
    expect(opened, 1);
    expect(tester.getSize(find.byType(NoteIcon)), const Size.square(48));
    handle.dispose();
  });
}
