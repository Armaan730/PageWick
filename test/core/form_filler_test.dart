import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/painting.dart' show Alignment, Offset;
import 'package:flutter_test/flutter_test.dart';
import 'package:pagewick/core/pdf/form_filler.dart';
import 'package:pagewick/core/pdf/stamp_writer.dart';
import 'package:pagewick/features/forms/field_looks.dart';
import 'package:pagewick/features/forms/form_filling.dart';
import 'package:path/path.dart' as p;
import 'package:pdfrx/pdfrx.dart';

import '../helpers.dart' show pdfOf;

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
  for (
    var y = ((page.height - rect.top) * 2 + 3).round();
    y < ((page.height - rect.bottom) * 2 - 3).round();
    y++
  ) {
    for (
      var x = (rect.left * 2 + 3).round();
      x < (rect.right * 2 - 3).round();
      x++
    ) {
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

  /// A 300 by 400 page stored turned by [turn], with a text field 120 by 40
  /// at (100, 200) that has a red frame, turned with the page or not.
  File framed(int turn, {bool boxTurned = true, String limit = ''}) {
    final file = File(p.join(dir.path, 'framed.pdf'));
    file.writeAsBytesSync(
      pdfOf([
        '<< /Type /Catalog /Pages 2 0 R /AcroForm << /Fields [4 0 R] '
            '/DR << /Font << /Helv 5 0 R >> >> /DA (/Helv 12 Tf 0 g) >> >>',
        '<< /Type /Pages /Kids [3 0 R] /Count 1 >>',
        '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 300 400] '
            '/Rotate $turn /Annots [6 0 R] >>',
        '<< /FT /Tx /T (city) $limit /Kids [6 0 R] '
            '/DA (/Helv 12 Tf 0 g) >>',
        '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>',
        '<< /Type /Annot /Subtype /Widget /Parent 4 0 R /F 4 '
            '/Rect [100 200 220 240] /BS << /W 2 /S /S >> '
            '/MK << /BC [1 0 0] ${boxTurned ? '/R $turn' : ''} >> >>',
      ]),
    );
    return file;
  }

  // The four sides of the frame, just inside the box, as the page is shown.
  for (final (turn, boxTurned) in [
    (0, true),
    (90, true),
    (180, true),
    (270, true),
    (90, false),
    (270, false),
  ]) {
    test('a value PageWick draws keeps the frame of its box, on a page turned '
        'by $turn${boxTurned ? '' : ' with the box not turned'}', () async {
      final file = framed(turn, boxTurned: boxTurned);
      final box = (await readPdfForm(file.path)).widgets.single;
      final out = p.join(dir.path, 'out.pdf');
      await writeFilledPdf(
        sourcePath: file.path,
        outPath: out,
        entries: [
          PdfTextEntry(page: 1, index: box.index, name: 'city', text: 'मुंबई'),
        ],
        looks: [
          PdfFieldLook(
            page: 1,
            index: box.index,
            width: 8,
            height: 4,
            bits: Uint8List.fromList([0, 0, 0, 0]),
          ),
        ],
      );
      final copy = await PdfDocument.openFile(out);
      addTearDown(copy.dispose);
      final page = copy.pages.single;
      final rect = box.rect.toRect(page: page);
      final w = page.width * 2, h = page.height * 2;
      final image = (await page.render(
        width: w.round(),
        height: h.round(),
        fullWidth: w,
        fullHeight: h,
        backgroundColor: 0xFFFFFFFF,
      ))!;
      addTearDown(image.dispose);
      bool red(Offset at) {
        final x = (at.dx * 2).round(), y = (at.dy * 2).round();
        final i = (y * image.width + x) * 4;
        final px = image.pixels; // BGRA
        return px[i + 2] > 200 && px[i + 1] < 90 && px[i] < 90;
      }

      expect(red(rect.centerLeft + const Offset(1, 0)), isTrue);
      expect(red(rect.centerRight - const Offset(1, 0)), isTrue);
      expect(red(rect.topCenter + const Offset(0, 1)), isTrue);
      expect(red(rect.bottomCenter - const Offset(0, 1)), isTrue);
      expect(red(rect.center), isFalse);
    });
  }

  test('a limit on the field above the box is found up to 1000', () async {
    final file = framed(0, limit: '/MaxLen 600');
    expect((await readPdfForm(file.path)).widgets.single.maxLength, 600);
  });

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
          PdfCheckEntry(
            page: 1,
            index: pets.index,
            name: 'pets',
            checked: true,
          ),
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
          PdfCheckEntry(
            page: 1,
            index: pets.index,
            name: 'pets',
            checked: true,
          ),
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

  group('a tricky form', () {
    final tricky = File('test_assets/tricky-form.pdf');
    late PdfForm form;
    setUp(() async => form = await readPdfForm(tricky.path));

    PdfFormWidget at(String name, {int page = 1, int nth = 0}) => form.widgets
        .where((widget) => widget.name == name && widget.page == page)
        .elementAt(nth);

    Future<PdfForm> filled(List<PdfFieldEntry> entries) async {
      final out = p.join(dir.path, 'tricky.pdf');
      await writeFilledPdf(
        sourcePath: tricky.path,
        outPath: out,
        entries: entries,
      );
      return readPdfForm(out);
    }

    test('knows how much a text field takes, wherever the limit is', () {
      expect(at('short').maxLength, 5);
      expect(at('code').maxLength, 4);
      expect(at('code', page: 2).maxLength, 4);
      expect(at('person.city').maxLength, 0);
      expect(at('name').maxLength, 0);
      expect(at('fits').maxLength, 0);
      // Finding out leaves no trace.
      expect(at('name').value, 'Old');
      expect(at('code').value, '');
    });

    test('a signature box that is signed already is not one to fill in', () {
      expect(at('landlord').kind, PdfFieldKind.signature);
      expect(at('landlord').fillable, isFalse);
    });

    test('of two tick boxes sharing a name, one is on', () async {
      final yes = at('answer'), no = at('answer', nth: 1);
      final after = await filled([
        PdfCheckEntry(page: 1, index: no.index, name: 'answer', checked: true),
      ]);
      bool on(PdfFormWidget box) => after.widgets
          .singleWhere((w) => w.page == 1 && w.index == box.index)
          .checked;
      expect(on(no), isTrue);
      expect(on(yes), isFalse);
    });

    test('a field on two pages is drawn on both', () async {
      final box = at('name');
      final out = p.join(dir.path, 'both.pdf');
      final document = await PdfDocument.openFile(tricky.path);
      addTearDown(document.dispose);
      final before = await _inkIn(document.pages[1], at('name', page: 2).rect);
      await writeFilledPdf(
        sourcePath: tricky.path,
        outPath: out,
        entries: [
          PdfTextEntry(
            page: 1,
            index: box.index,
            name: 'name',
            text: 'WWWWWWWW',
            alsoOn: const [1, 2],
          ),
        ],
      );
      final copy = await PdfDocument.openFile(out);
      addTearDown(copy.dispose);
      final first = await _inkIn(copy.pages[0], box.rect);
      final second = await _inkIn(copy.pages[1], at('name', page: 2).rect);
      expect(first, greaterThan(before * 1.5));
      expect(second, first);
    });

    test('choosing in a list that takes several replaces the choice', () async {
      final list = at('many');
      expect(list.selected, [0]);
      final after = await filled([
        PdfChoiceEntry(page: 1, index: list.index, name: 'many', option: 2),
      ]);
      expect(after.widgets.singleWhere((w) => w.name == 'many').selected, [2]);
    });

    test('text longer than its box shows is kept whole', () async {
      final box = at('fits');
      const text = 'Longer than the box is wide';
      final after = await filled([
        PdfTextEntry(page: 1, index: box.index, name: 'fits', text: text),
      ]);
      expect(after.widgets.singleWhere((w) => w.name == 'fits').value, text);
    });

    test('text PDFium has no font for is drawn all the same', () async {
      final fields = fillableFields(form);
      final city = at('person.city');
      final entries = [
        PdfTextEntry(
          page: 1,
          index: city.index,
          name: 'person.city',
          text: 'मुंबई ₹',
        ),
        PdfTextEntry(
          page: 1,
          index: at('name').index,
          name: 'name',
          text: 'Zoë',
          alsoOn: const [1, 2],
        ),
      ];
      final source = await PdfDocument.openFile(tricky.path);
      addTearDown(source.dispose);
      final looks = await fieldLooks(
        entries,
        fields,
        (page) => source.pages[page - 1],
      );
      // Helvetica can write the name.
      expect(looks.map((look) => look.index), [city.index]);
      final out = p.join(dir.path, 'hindi.pdf');
      await writeFilledPdf(
        sourcePath: tricky.path,
        outPath: out,
        entries: entries,
        looks: looks,
      );
      final copy = await PdfDocument.openFile(out);
      addTearDown(copy.dispose);
      expect(await _inkIn(copy.pages[0], city.rect), greaterThan(400));
      final after = await readPdfForm(out);
      expect(
        after.widgets.singleWhere((w) => w.name == 'person.city').value,
        'मुंबई ₹',
      );
    });

    // Ink in the top left quarter of the box, as the page is shown.
    for (final (page, turn) in [(1, 0), (3, 90), (4, 180), (5, 270)]) {
      test('a drawn value is upright on a page turned by $turn', () async {
        final box = page == 1
            ? at('person.city')
            : at('turned$turn', page: page);
        final out = p.join(dir.path, 'turned.pdf');
        await writeFilledPdf(
          sourcePath: tricky.path,
          outPath: out,
          entries: const [],
          looks: [
            PdfFieldLook(
              page: page,
              index: box.index,
              width: 16,
              height: 4,
              bits: Uint8List.fromList([0xFF, 0, 0xFF, 0, 0, 0, 0, 0]),
            ),
          ],
        );
        final copy = await PdfDocument.openFile(out);
        addTearDown(copy.dispose);
        final shown = copy.pages[page - 1];
        final rect = box.rect.toRect(page: shown);
        Future<int> ink(Alignment quarter) {
          final part = quarter.inscribe(rect.size / 2, rect);
          return _inkIn(
            shown,
            PdfRect(
              part.left,
              shown.height - part.top,
              part.right,
              shown.height - part.bottom,
            ),
          );
        }

        expect(await ink(Alignment.topLeft), greaterThan(300));
        expect(await ink(Alignment.topRight), 0);
        expect(await ink(Alignment.bottomLeft), 0);
        expect(await ink(Alignment.bottomRight), 0);
      });
    }

    test('text in other scripts is kept', () async {
      final box = at('person.city');
      const text = 'मुंबई ₹ 日本';
      final after = await filled([
        PdfTextEntry(
          page: 1,
          index: box.index,
          name: 'person.city',
          text: text,
        ),
      ]);
      expect(
        after.widgets.singleWhere((w) => w.name == 'person.city').value,
        text,
      );
    });
  });
}
