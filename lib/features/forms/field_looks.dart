import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../core/pdf/pdf_service.dart';
import 'form_filling.dart';

/// The size, in points, a value is shown in [box] at: what the field asks
/// for, or, when it leaves that open, one that fits its height.
double valuePoints(PdfFormWidget box, {required bool multiline}) =>
    box.fontSize > 0
    ? box.fontSize
    : multiline
    ? 10.0
    : math.min(12.0, box.rect.height * 0.7);

/// The space round a value in its box, in points.
const valuePadding = EdgeInsets.symmetric(horizontal: 2, vertical: 1);

TextStyle valueStyle(double fontSize, Color colour) => TextStyle(
  fontFamily: 'Roboto',
  fontSize: fontSize,
  height: 1.15,
  color: colour,
);

/// How the boxes of [entries]' fields look where PDFium can't draw the
/// value: it leaves out letters its own fonts lack (Hindi, the rupee sign,
/// Japanese), so other apps would show an empty field. The phone's fonts
/// draw them here instead. The value itself is saved as text either way.
Future<List<PdfFieldLook>> fieldLooks(
  List<PdfFieldEntry> entries,
  List<FillableField> fields,
  PdfPage Function(int page) pageOf,
) async {
  final looks = <PdfFieldLook>[];
  for (final entry in entries) {
    final field = fields.firstWhere((field) => field.name == entry.name);
    final String text;
    switch (entry) {
      case PdfTextEntry():
        // A password is shown as dots, which PDFium can draw.
        if (field.first.secret) continue;
        text = entry.text;
      case PdfChoiceEntry():
        // A list that stays open shows every choice, not only this one.
        if (field.kind != PdfFieldKind.comboBox) continue;
        text = field.first.options[entry.option];
      case PdfCheckEntry():
        continue;
    }
    final letters = text.replaceAll('\n', '');
    if (latinText(letters) == letters) continue;
    for (final box in field.widgets) {
      looks.add(await _look(text, box, pageOf(box.page)));
    }
  }
  return looks;
}

Future<PdfFieldLook> _look(String text, PdfFormWidget box, PdfPage page) async {
  // As the page is shown, so the text is upright on one stored sideways.
  final size = box.rect.toRect(page: page).size;
  // Sharp enough to print; less for a field as large as the page.
  final scale = math.min(
    400 / 72,
    math.sqrt(8e6 / math.max(1, size.width * size.height)),
  );
  final width = math.max(1, (size.width * scale).ceil());
  final height = math.max(1, (size.height * scale).ceil());
  final room = valuePadding.deflateRect(Offset.zero & size);

  final multiline = box.multiline;
  final painter = TextPainter(
    text: TextSpan(
      text: text,
      style: valueStyle(valuePoints(box, multiline: multiline), Colors.black),
    ),
    textDirection: TextDirection.ltr,
    maxLines: multiline ? null : 1,
  )..layout(maxWidth: multiline ? math.max(1, room.width) : double.infinity);
  // A field that leaves the size open shrinks its text to fit.
  final fit = box.fontSize > 0 || multiline || painter.width <= room.width
      ? 1.0
      : math.max(0.3, room.width / painter.width);

  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)
    ..scale(width / size.width, height / size.height)
    ..drawRect(Offset.zero & size, Paint()..color = Colors.white)
    ..clipRect(Offset.zero & size)
    ..translate(
      room.left,
      multiline ? room.top : room.center.dy - painter.height * fit / 2,
    )
    ..scale(fit);
  painter
    ..paint(canvas, Offset.zero)
    ..dispose();
  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  picture.dispose();
  final data = (await image.toByteData())!.buffer.asUint8List();
  image.dispose();

  // One bit a pixel, on where it's more ink than paper.
  final stride = (width + 7) ~/ 8;
  final bits = Uint8List(stride * height);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final i = (y * width + x) * 4;
      if (data[i] + data[i + 1] + data[i + 2] < 384) {
        bits[y * stride + (x >> 3)] |= 0x80 >> (x & 7);
      }
    }
  }
  return PdfFieldLook(
    page: box.page,
    index: box.index,
    width: width,
    height: height,
    bits: bits,
  );
}
