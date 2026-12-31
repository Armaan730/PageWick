import 'dart:ffi' hide Size;
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagewick/core/pdf/page_printer.dart';
import 'package:pagewick/core/platform/print_job.dart';
import 'package:pagewick/core/platform/windows_printer.dart';
import 'package:path/path.dart' as p;
import 'package:pdfrx/pdfrx.dart';
import 'package:win32/win32.dart';

final class _DocInfo extends Struct {
  @Int32()
  external int size;
  external Pointer<Utf16> name, output, type;
  @Uint32()
  external int flags;
}

/// Prints to a file with Windows' own PDF printer, doing the window's part
/// (`printing.cpp`) without a dialog.
class _PdfPrinter {
  _PdfPrinter(this.output);

  static const _name = 'Microsoft Print to PDF';
  static final _gdi32 = DynamicLibrary.open('gdi32.dll');

  /// Null where the printer isn't there.
  static HDC? _context() {
    final dc = using(
      (arena) => CreateDC(
        null,
        PCWSTR(_name.toNativeUtf16(allocator: arena)),
        null,
        null,
      ),
    );
    return dc.address == 0 ? null : dc;
  }

  static bool get isHere {
    final dc = _context();
    if (dc != null) DeleteDC(dc);
    return dc != null;
  }

  final String output;
  late final HDC _printer = _context()!;

  int start() {
    final started = using((arena) {
      final info = arena<_DocInfo>();
      info.ref
        ..size = sizeOf<_DocInfo>()
        ..name = 'test'.toNativeUtf16(allocator: arena)
        ..output = output.toNativeUtf16(allocator: arena)
        ..type = nullptr
        ..flags = 0;
      return _gdi32.lookupFunction<
        Int Function(Pointer, Pointer),
        int Function(Pointer, Pointer)
      >('StartDocW')(_printer, info);
    });
    expect(started, greaterThan(0));
    return _printer.address;
  }

  void end({required bool finished}) {
    _gdi32.lookupFunction<Int Function(Pointer), int Function(Pointer)>(
      finished ? 'EndDoc' : 'AbortDoc',
    )(_printer);
    DeleteDC(_printer);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('a page on the paper', () {
    // A4 with a 5 mm edge the printer can't reach, at 600 dots to an inch.
    ({int left, int top, int width, int height, bool turned}) place(
      double width,
      double height, {
      int dpiX = 600,
    }) => placeOnPaper(
      pageWidth: width,
      pageHeight: height,
      paperWidth: 4724 * dpiX ~/ 600,
      paperHeight: 6780,
      dpiX: dpiX,
      dpiY: 600,
    );

    test('fills it one way and is in the middle the other', () {
      final upright = place(595, 842);
      expect(upright.turned, isFalse);
      expect((upright.left, upright.width), (0, 4724));
      expect(upright.top * 2 + upright.height, closeTo(6780, 1));
      expect(upright.width / upright.height, closeTo(595 / 842, 0.001));
    });

    test('is turned when it lies the other way', () {
      final wide = place(842, 595);
      expect(wide.turned, isTrue);
      expect(wide.width, 4724);
      expect(wide.height / wide.width, closeTo(842 / 595, 0.001));
      // A square page has no other way.
      expect(place(500, 500).turned, isFalse);
    });

    test('keeps its shape on a printer finer one way', () {
      final fine = place(595, 842, dpiX: 1200);
      expect(fine.width / 2 / fine.height, closeTo(595 / 842, 0.001));
    });
  });

  test('the pages to print come from the ranges', () {
    expect(pagesToPrint([], 3), [1, 2, 3]);
    expect(pagesToPrint([2, 4, 7, 7], 9), [2, 3, 4, 7]);
    // The dialog lets both of these through.
    expect(pagesToPrint([4, 2], 9), [2, 3, 4]);
    expect(pagesToPrint([8, 20], 9), [8, 9]);
  });

  final away = !Platform.isWindows || !_PdfPrinter.isHere
      ? 'needs Microsoft Print to PDF'
      : null;

  group('printing', () {
    late Directory folder;
    late _PdfPrinter printer;
    late List<MethodCall> calls;
    List<int>? ranges;

    setUpAll(pdfrxInitialize);

    setUp(() {
      folder = Directory.systemTemp.createTempSync('pagewick_print');
      printer = _PdfPrinter(p.join(folder.path, 'out.pdf'));
      calls = [];
      ranges = [];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(const MethodChannel('pagewick/window'), (
            call,
          ) async {
            calls.add(call);
            final asked = call.arguments as List;
            if (call.method == 'startPrint') {
              return ranges == null
                  ? null
                  : [printer.start(), Int32List.fromList(ranges!)];
            }
            printer.end(finished: asked[1] as bool);
            return null;
          });
    });
    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('pagewick/window'),
            null,
          );
      folder.deleteSync(recursive: true);
    });

    /// What was printed, once the printer has written it all.
    Future<PdfDocument> output() async {
      for (var tries = 0; ; tries++) {
        try {
          return await PdfDocument.openData(
            await File(printer.output).readAsBytes(),
          );
        } on Object {
          if (tries == 50) rethrow;
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
      }
    }

    Future<PrintJob?> start(String sample) => startWindowsPrint(
      'test_assets/$sample',
      jobName: sample,
      currentPage: 2,
    );

    test('prints the pages chosen', () async {
      ranges = [2, 3, 5, 5];
      final job = (await start('field-guide-120.pdf'))!;
      expect(job.pageCount, 3);
      await job.done;
      expect(job.printed.value, 3);
      expect(calls.first.arguments, ['field-guide-120.pdf', 120, 2, false]);
      expect((calls.last.arguments as List).last, isTrue);
      final printed = await output();
      expect(printed.pages, hasLength(3));
      await printed.dispose();
    });

    test(
      'prints form fields, also those without a look of their own',
      () async {
        await (await start('tricky-form.pdf'))!.done;
        final printed = await output();
        final page = printed.pages.first;
        final image = (await page.render(
          width: page.width.round(),
          height: page.height.round(),
          backgroundColor: 0xFFFFFFFF,
        ))!;
        // The list and the choice under it, which only fields draw.
        final dark = Iterable.generate(image.width * image.height).where((i) {
          final down = i ~/ image.width / image.height;
          return down > 0.28 && down < 0.45 && image.pixels[i * 4 + 1] < 128;
        });
        expect(dark.length, greaterThan(200));
        image.dispose();
        await printed.dispose();
      },
    );

    test('Cancel drops the job', () async {
      final job = (await start('field-guide-120.pdf'))!;
      job.printed.addListener(job.cancel);
      await job.done;
      expect(job.printed.value, 1);
      expect(calls.last.method, 'endPrint');
      expect((calls.last.arguments as List).last, isFalse);
    });

    test('nothing is printed when the dialog is cancelled', () async {
      ranges = null;
      expect(await start('field-guide-120.pdf'), isNull);
      expect(calls.single.method, 'startPrint');
    });
  }, skip: away);
}
