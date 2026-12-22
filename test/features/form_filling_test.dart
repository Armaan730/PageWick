import 'dart:io';
import 'dart:ui' show Offset, Rect, Size;

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagewick/core/pdf/pdf_service.dart';
import 'package:pagewick/core/saving/document_saver.dart';
import 'package:pagewick/core/storage/database.dart';
import 'package:pagewick/core/storage/tables.dart';
import 'package:pagewick/features/forms/filled_copy.dart';
import 'package:pagewick/features/forms/form_filling.dart';
import 'package:pagewick/features/library/library_repository.dart';
import 'package:pagewick/features/opening/open_document.dart';
import 'package:path/path.dart' as p;
import 'package:pdfrx/pdfrx.dart' show PdfRect;

import '../helpers.dart';
import 'sign_test.dart' show formDocument;

PdfFormWidget widget(
  String name,
  PdfFieldKind kind, {
  int page = 1,
  int index = 0,
  double top = 700,
  double left = 72,
  String? label,
  String value = '',
  bool checked = false,
  String exportValue = '',
  List<String> options = const [],
  List<int> selected = const [],
  bool readOnly = false,
}) => PdfFormWidget(
  page: page,
  index: index,
  name: name,
  kind: kind,
  rect: PdfRect(left, top, left + 100, top - 20),
  label: label,
  value: value,
  checked: checked,
  exportValue: exportValue,
  options: options,
  selected: selected,
  readOnly: readOnly,
);

PdfForm formOf(List<PdfFormWidget> widgets) =>
    PdfForm(kind: PdfFormKind.acroForm, widgets: widgets, fillingAllowed: true);

void main() {
  group('readableFieldName', () {
    test('takes the last part and splits the words', () {
      expect(readableFieldName('applicant.phone'), 'Phone');
      expect(readableFieldName('dateOfBirth'), 'Date of birth');
      expect(readableFieldName('Text1'), 'Text 1');
      expect(readableFieldName('first_name'), 'First name');
      expect(readableFieldName('customer.PIN'), 'PIN');
    });
  });

  group('fillableFields', () {
    test('reading order: page, then down, then across; read-only left out',
        () {
      final form = formOf([
        widget('b', PdfFieldKind.text, page: 2, top: 700),
        widget('right', PdfFieldKind.text, top: 600, left: 300),
        widget('left', PdfFieldKind.text, top: 601, left: 72),
        widget('top', PdfFieldKind.text, top: 700),
        widget('fixed', PdfFieldKind.text, top: 650, readOnly: true),
      ]);
      expect(fillableFields(form).map((f) => f.name), [
        'top',
        'left',
        'right',
        'b',
      ]);
    });

    test('round buttons of a field are one field', () {
      final fields = fillableFields(
        formOf([
          widget('job', PdfFieldKind.radio, index: 1, exportValue: 'A'),
          widget('job', PdfFieldKind.radio, index: 2, exportValue: 'B'),
        ]),
      );
      expect(fields, hasLength(1));
      expect(fields.single.widgets, hasLength(2));
    });

    test('labels prefer the author\'s name; blank choices are left out', () {
      final fields = fillableFields(
        formOf([
          widget('applicant.name', PdfFieldKind.text, label: 'Full name'),
          widget(
            'moving',
            PdfFieldKind.comboBox,
            top: 500,
            options: [' ', 'January', 'February'],
          ),
        ]),
      );
      expect(fields.first.label, 'Full name');
      expect(fields.last.label, 'Moving');
      expect(fields.last.choices, [(1, 'January'), (2, 'February')]);
    });
  });

  group('FormValues and changedEntries', () {
    final fields = fillableFields(
      formOf([
        widget('name', PdfFieldKind.text, top: 700, value: 'Ada'),
        widget('job', PdfFieldKind.radio, index: 1, top: 650, exportValue: 'A'),
        widget(
          'job',
          PdfFieldKind.radio,
          index: 2,
          top: 650,
          left: 300,
          exportValue: 'B',
          checked: true,
        ),
        widget('pets', PdfFieldKind.checkBox, index: 3, top: 600),
        widget(
          'rooms',
          PdfFieldKind.listBox,
          index: 4,
          top: 550,
          options: ['One', 'Two'],
          selected: [0],
        ),
      ]),
    );

    test('start as the PDF has them', () {
      final values = FormValues.of(fields);
      expect(values.texts, {'name': 'Ada'});
      expect(values.radios, {'job': 'B'});
      expect(values.checks, {(1, 3): false});
      expect(values.choices, {'rooms': 0});
      expect(changedEntries(fields, values, values), isEmpty);
    });

    test('only what changed is written', () {
      final original = FormValues.of(fields);
      final now = original.copyWith(
        texts: {'name': 'Ada Lovelace'},
        radios: {'job': 'A'},
        checks: {(1, 3): true},
      );
      final entries = changedEntries(fields, original, now);
      expect(entries, hasLength(3));
      expect(
        entries.whereType<PdfTextEntry>().single.text,
        'Ada Lovelace',
      );
      final checks = entries.whereType<PdfCheckEntry>().toList();
      expect(checks.map((e) => (e.index, e.checked)), [(1, true), (3, true)]);
    });
  });

  group('FormFillingController', () {
    late ProviderContainer container;
    late OpenedDocument document;

    setUp(() {
      container = ProviderContainer();
      document = OpenedDocument(
        hash: 'form',
        path: '/docs/Form.pdf',
        displayName: 'Form.pdf',
        pdf: OpenedPdf(
          FakePdfDocument(),
          pageCount: 2,
          isEncrypted: false,
          hasTextLayer: true,
        ),
      );
    });
    tearDown(() => container.dispose());

    FormFillingController controller() {
      container.listen(formFillingProvider(document), (_, _) {});
      return container.read(formFillingProvider(document).notifier);
    }

    FormFillingState state() => container.read(formFillingProvider(document));

    test('counts, typing as one change, undo and stop', () {
      final forms = controller();
      forms.setForm(
        formOf([
          widget('name', PdfFieldKind.text, top: 700),
          widget('city', PdfFieldKind.text, index: 1, top: 650),
          widget('pets', PdfFieldKind.checkBox, index: 2, top: 600),
        ]),
      );
      expect(state().offerCard, isTrue);
      expect(state().answerable, 2);
      expect(state().filledCount, 0);

      forms.start();
      expect(state().offerCard, isFalse);
      forms.type('name');
      forms.setText('name', 'A', sameChange: false);
      forms.setText('name', 'Ad', sameChange: true);
      forms.setText('name', 'Ada', sameChange: true);
      expect(state().history, hasLength(1));
      expect(state().filledCount, 1);
      expect(state().changed, isTrue);

      forms.toggle(state().fields.last.first);
      expect(state().values.checks[(1, 2)], isTrue);
      forms.undo();
      expect(state().values.checks[(1, 2)], isFalse);
      forms.undo();
      expect(state().values.texts['name'], '');
      expect(state().changed, isFalse);

      forms.setText('name', 'Ada', sameChange: false);
      forms.stop();
      expect(state().active, isFalse);
      expect(state().changed, isFalse);
      expect(state().history, isEmpty);
    });

    test('a round button can\'t be turned off, only another chosen', () {
      final forms = controller();
      forms.setForm(
        formOf([
          widget('job', PdfFieldKind.radio, index: 1, exportValue: 'A'),
          widget('job', PdfFieldKind.radio, index: 2, exportValue: 'B'),
        ]),
      );
      final [a, b] = state().fields.single.widgets;
      forms.toggle(a);
      forms.toggle(a);
      expect(state().values.radios, {'job': 'A'});
      expect(state().history, hasLength(1));
      forms.toggle(b);
      expect(state().values.checked(b), isTrue);
      expect(state().values.checked(a), isFalse);
    });

    test('no card for a form that can\'t be filled in', () {
      final forms = controller();
      forms.setForm(
        PdfForm(
          kind: PdfFormKind.acroForm,
          widgets: [widget('name', PdfFieldKind.text)],
          fillingAllowed: false,
        ),
      );
      expect(state().offerCard, isFalse);
    });
  });

  test('a signature fits in the middle of its box', () {
    final rect = fitInside(
      const Size(200, 50),
      const Rect.fromLTWH(0, 0, 100, 100),
    );
    expect(rect.center, const Offset(50, 50));
    expect(rect.width, closeTo(84, 0.01));
    expect(rect.height, closeTo(21, 0.01));
  });

  group('saveFilledCopy', () {
    late Directory dir;
    late File file;
    late FakePdfService pdf;
    late FakeDocumentSource source;
    late AppDatabase db;
    late DocumentSaver saver;
    const entries = [
      PdfTextEntry(page: 1, index: 0, name: 'name', text: 'Ada'),
    ];

    setUp(() async {
      dir = Directory.systemTemp.createTempSync('pagewick_filled');
      file = File(p.join(dir.path, 'Form.pdf'))..writeAsStringSync('%PDF v1');
      pdf = FakePdfService(pageCount: 3);
      source = FakeDocumentSource();
      db = AppDatabase(NativeDatabase.memory());
      final library = LibraryRepository(db);
      saver = DocumentSaver(
        pdf: pdf,
        library: library,
        source: source,
        hashFile: (path) async => File(path).readAsStringSync(),
        backupsDir: Directory(p.join(dir.path, 'backups')),
        workDir: Directory(p.join(dir.path, 'work')),
      );
      await library.recordOpened(
        hash: 'form',
        path: file.path,
        sourceKind: SourceKind.path,
        displayName: 'Form.pdf',
        sizeBytes: 7,
        mtime: DateTime(2026),
        pageCount: 3,
        hasTextLayer: true,
        isEncrypted: false,
        openedAt: DateTime(2026, 12, 21),
      );
    });
    tearDown(() async {
      await db.close();
      dir.deleteSync(recursive: true);
    });

    Future<String> save({String? password}) => saveFilledCopy(
      saver: saver,
      pdf: pdf,
      document: formDocument(path: file.path, password: password),
      entries: entries,
    );

    test('names the copy after the document', () {
      expect(filledCopyName('Form.PDF'), 'Form (filled).pdf');
    });

    test('writes a copy with the values; the original stays', () async {
      final path = await save(password: 'secret');
      expect(p.basename(path), 'Form (filled).pdf');
      expect(source.documents.keys, ['Form (filled).pdf']);
      expect(pdf.filled.single.$1, entries);
      expect(pdf.filled.single.$3, 'secret');
      expect(file.readAsStringSync(), '%PDF v1');
    });

    test('a PDF that forbids filling in says so, and nothing is saved',
        () async {
      pdf.fillError = const FillingNotAllowed();
      await expectLater(save(), throwsA(isA<FillingNotAllowed>()));
      expect(source.documents, isEmpty);
    });
  });
}
