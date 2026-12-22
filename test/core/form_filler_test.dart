import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pagewick/core/pdf/form_filler.dart';
import 'package:pagewick/core/pdf/stamp_writer.dart';
import 'package:path/path.dart' as p;
import 'package:pdfrx/pdfrx.dart';

/// A4's height in points, which reportlab measures the sample's fields from.
const _h = 841.8897637795275;

/// How many dark pixels are inside [rect] (PDF points from the bottom left)
/// of [page] as it's shown, two pixels per point.
Future<int> _inkIn(PdfPage page, PdfRect rect) async {
  final w = page.width * 2, h = page.height * 2;
  final image = (await page.render(
    width: w.round(),
    height: h.round(),
    fullWidth: w,
    fullHeight: h,
    backgroundColor: 0xFFFFFFFF,
  ))!;
  var dark = 0;
  // Inside the frame, so a field's border doesn't count.
  for (var y = ((page.height - rect.top) * 2 + 3).round();
      y < ((page.height - rect.bottom) * 2 - 3).round();
      y++) {
    for (var x = (rect.left * 2 + 3).round();
        x < (rect.right * 2 - 3).round();
        x++) {
      final i = (y * image.width + x) * 4;
      final px = image.pixels;
      if (px[i] + px[i + 1] + px[i + 2] < 300) dark++;
    }
  }
  image.dispose();
  return dark;
}

void main() {
  final fillable = File('test_assets/fillable-form.pdf');
  late Directory dir;

  setUp(() async {
    await pdfrxInitialize();
    dir = Directory.systemTemp.createTempSync('pagewick_forms');
  });
  tearDown(() => dir.deleteSync(recursive: true));

  PdfFormWidget only(PdfForm form, String name) =>
      form.widgets.singleWhere((widget) => widget.name == name);

  group('reading a form', () {
    late PdfForm form;
    setUp(() async => form = await readPdfForm(fillable.path));

    test('finds every kind of field, with its label', () {
      expect(form.kind, PdfFormKind.acroForm);
      expect(form.fillingAllowed, isTrue);
      expect(form.hasFields, isTrue);
      final name = only(form, 'applicant.name');
      expect(name.kind, PdfFieldKind.text);
      expect(name.label, 'Full name');
      expect(name.page, 1);
      expect(name.value, '');
      // No tooltip: no label.
      expect(only(form, 'applicant.phone').label, isNull);
      expect(only(form, 'applicant.address').multiline, isTrue);
      expect(only(form, 'pets').kind, PdfFieldKind.checkBox);
      expect(only(form, 'pets').checked, isFalse);
      expect(only(form, 'signature').kind, PdfFieldKind.signature);
      expect(only(form, 'signature').label, 'Signature');
      expect(only(form, 'notes').page, 2);
    });

    test('a field is where the PDF puts it', () {
      final rect = only(form, 'applicant.name').rect;
      expect(rect.left, closeTo(72, 0.5));
      expect(rect.right, closeTo(522, 0.5));
      expect(rect.bottom, closeTo(_h - 200, 0.5));
      expect(rect.top, closeTo(_h - 178, 0.5));
    });

    test('a group of round buttons is one field in three places', () {
      final buttons = [
        for (final widget in form.widgets)
          if (widget.name == 'employment') widget,
      ];
      expect(buttons.map((b) => b.kind), everyElement(PdfFieldKind.radio));
      expect(buttons.map((b) => b.exportValue), [
        'Employed',
        'Self-employed',
        'Student',
      ]);
      expect(buttons.any((b) => b.checked), isFalse);
    });

    test('lists have their choices, and what is chosen', () {
      final moving = only(form, 'moving');
      expect(moving.kind, PdfFieldKind.comboBox);
      expect(moving.options, [
        ' ',
        'January 2027',
        'February 2027',
        'March 2027',
        'Not sure yet',
      ]);
      expect(moving.selected, [0]);
      final rooms = only(form, 'rooms');
      expect(rooms.kind, PdfFieldKind.listBox);
      expect(rooms.options, ['One', 'Two', 'Three']);
      expect(rooms.selected, [0]);
    });

    test('a read-only field has its value and is not fillable', () {
      final reference = only(form, 'reference');
      expect(reference.readOnly, isTrue);
      expect(reference.value, 'R-1042');
      expect(reference.fillable, isFalse);
    });

    test('a few pages at a time', () async {
      final second = await readPdfForm(fillable.path, first: 2, last: 2);
      expect(second.widgets.map((w) => w.name), ['notes']);
    });
  });

  test('a PDF without a form has none', () async {
    final form = await readPdfForm('test_assets/form.pdf');
    expect(form.kind, PdfFormKind.none);
    expect(form.hasFields, isFalse);
  });

  test('a signature field with no place on the page is left out', () async {
    final form = await readPdfForm('test_assets/signed-digitally.pdf');
    expect(form.kind, PdfFormKind.acroForm);
    expect(form.widgets, isEmpty);
  });

  test('an Adobe-only form is told apart', () async {
    final form = await readPdfForm('test_assets/xfa-form.pdf');
    expect(form.kind, PdfFormKind.xfaOnly);
    expect(form.hasFields, isFalse);
  });

  test('a form whose author turned filling in off', () async {
    final locked = File('test_assets/form-no-filling.pdf');
    final form = await readPdfForm(locked.path);
    expect(form.fillingAllowed, isFalse);
    final name = only(form, 'applicant.name');
    await expectLater(
      writeFilledPdf(
        sourcePath: locked.path,
        outPath: p.join(dir.path, 'out.pdf'),
        entries: [
          PdfTextEntry(
            page: 1,
            index: name.index,
            name: name.name,
            text: 'Asha Verma',
          ),
        ],
      ),
      throwsA(isA<FillingNotAllowed>()),
    );
  });

  group('filling in', () {
    late PdfForm before;
    late String out;
    setUp(() async {
      before = await readPdfForm(fillable.path);
      out = p.join(dir.path, 'filled.pdf');
    });

    PdfTextEntry text(String name, String value) {
      final widget = only(before, name);
      return PdfTextEntry(
        page: widget.page,
        index: widget.index,
        name: name,
        text: value,
      );
    }

    test('writes every kind of value, and the fields stay fields', () async {
      final student = before.widgets.singleWhere(
        (w) => w.name == 'employment' && w.exportValue == 'Student',
      );
      final pets = only(before, 'pets');
      final moving = only(before, 'moving');
      final rooms = only(before, 'rooms');
      await writeFilledPdf(
        sourcePath: fillable.path,
        outPath: out,
        entries: [
          text('applicant.name', 'Asha Verma'),
          text('applicant.address', 'Flat 3, 12 Lake Road\nPune 411001'),
          text('notes', 'A cat called Biscuit.'),
          PdfCheckEntry(
            page: 1,
            index: student.index,
            name: 'employment',
            checked: true,
          ),
          PdfCheckEntry(page: 1, index: pets.index, name: 'pets', checked: true),
          PdfChoiceEntry(
            page: 1,
            index: moving.index,
            name: 'moving',
            option: 2,
          ),
          PdfChoiceEntry(page: 1, index: rooms.index, name: 'rooms', option: 2),
        ],
      );

      final after = await readPdfForm(out);
      expect(only(after, 'applicant.name').value, 'Asha Verma');
      expect(
        only(after, 'applicant.address').value,
        'Flat 3, 12 Lake Road\nPune 411001',
      );
      expect(only(after, 'notes').value, 'A cat called Biscuit.');
      expect(only(after, 'pets').checked, isTrue);
      expect(only(after, 'smoke').checked, isFalse);
      expect(
        [
          for (final w in after.widgets)
            if (w.name == 'employment' && w.checked) w.exportValue,
        ],
        ['Student'],
      );
      expect(only(after, 'moving').value, 'February 2027');
      expect(only(after, 'rooms').selected, [2]);
      // Untouched fields are as they were.
      expect(only(after, 'reference').value, 'R-1042');
      expect(only(after, 'applicant.phone').value, '');
      expect(after.hasFields, isTrue);
    });

    test('other apps see the text: it is drawn into the field', () async {
      final name = only(before, 'applicant.name');
      final document = await PdfDocument.openFile(fillable.path);
      final empty = await _inkIn(document.pages[0], name.rect);
      await document.dispose();
      await writeFilledPdf(
        sourcePath: fillable.path,
        outPath: out,
        entries: [text('applicant.name', 'Asha Verma')],
      );
      final copy = await PdfDocument.openFile(out);
      addTearDown(copy.dispose);
      expect(empty, 0);
      expect(await _inkIn(copy.pages[0], name.rect), greaterThan(40));
    });

    test('a tick box can be turned off again', () async {
      final pets = only(before, 'pets');
      final on = p.join(dir.path, 'on.pdf');
      await writeFilledPdf(
        sourcePath: fillable.path,
        outPath: on,
        entries: [
          PdfCheckEntry(page: 1, index: pets.index, name: 'pets', checked: true),
        ],
      );
      await writeFilledPdf(
        sourcePath: on,
        outPath: out,
        entries: [
          PdfCheckEntry(
            page: 1,
            index: pets.index,
            name: 'pets',
            checked: false,
          ),
        ],
      );
      expect(only(await readPdfForm(out), 'pets').checked, isFalse);
    });

    test('a signature goes on the page with the values', () async {
      final box = only(before, 'signature').rect;
      final document = await PdfDocument.openFile(fillable.path);
      final empty = await _inkIn(document.pages[0], box);
      await document.dispose();
      await writeFilledPdf(
        sourcePath: fillable.path,
        outPath: out,
        entries: [text('date', '21/12/2026')],
        stamps: [
          PdfInkStamp(
            page: 1,
            color: 0xFF202124,
            width: 2,
            strokes: [
              [
                PdfPoint(box.left + 20, box.bottom + 10),
                PdfPoint(box.right - 20, box.top - 10),
              ],
            ],
          ),
        ],
      );
      final copy = await PdfDocument.openFile(out);
      addTearDown(copy.dispose);
      expect(empty, 0);
      expect(await _inkIn(copy.pages[0], box), greaterThan(40));
      expect(only(await readPdfForm(out), 'date').value, '21/12/2026');
    });

    test('never fills a field the file no longer has there', () async {
      final name = only(before, 'applicant.name');
      await expectLater(
        writeFilledPdf(
          sourcePath: fillable.path,
          outPath: out,
          entries: [
            PdfTextEntry(
              page: 1,
              index: name.index,
              name: 'something.else',
              text: 'Asha',
            ),
          ],
        ),
        throwsA(isA<PdfException>()),
      );
      expect(File(out).existsSync(), isFalse);
    });
  });
}
