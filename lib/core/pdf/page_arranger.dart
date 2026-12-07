import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:pdfium_dart/pdfium_dart.dart' as pdfium_bindings;
import 'package:pdfrx/pdfrx.dart';

import 'pdf_service.dart' show PasswordCancelled, PdfDamaged;

/// Writes the PDF at [sourcePath] to [outPath] with its pages rearranged:
/// new page `i + 1` is old page `sources[i]` (1-based) turned `turns[i]`
/// more quarter turns clockwise. Pages can be left out or repeated.
///
/// This calls PDFium directly because pdfrx 0.10.0 drops page moves within
/// one document (docs/gotchas.md). It runs on pdfrx's own PDFium worker, so
/// it never runs at the same time as anything pdfrx does (PDFium isn't
/// thread-safe). Every page that stays keeps its page object, so the table
/// of contents and links still point at it; the security (password) is kept.
///
/// Throws [PasswordCancelled] when [password] doesn't open it,
/// [PdfDamaged] when PDFium can't read it, [FileSystemException] when
/// [outPath] can't be written, and [PdfException] otherwise.
Future<void> arrangePdfPages({
  required String sourcePath,
  required String outPath,
  required List<int> sources,
  required List<int> turns,
  String? password,
}) async {
  assert(sources.length == turns.length && sources.isNotEmpty);
  final failure = await PdfrxEntryFunctions.instance.compute(_arrange, (
    modulePath: Pdfrx.pdfiumModulePath,
    source: sourcePath,
    out: outPath,
    sources: sources,
    turns: turns,
    password: password,
  ));
  if (failure == null) return;
  final (step, code) = failure;
  throw switch (step) {
    // On Windows PDFium keeps its error where Dart's own calls overwrite
    // it, so an unknown error with a password counts as a password one.
    'load' when code == _errPassword || (code == 0 && password != null) =>
      const PasswordCancelled(),
    'load' => PdfDamaged('PDFium error $code'),
    'write' => FileSystemException(
      'Could not write the PDF',
      outPath,
      OSError('', code),
    ),
    _ => PdfException('Arranging pages failed at $step ($code)'),
  };
}

const _errPassword = 4; // FPDF_ERR_PASSWORD
const _noIncremental = 2; // FPDF_NO_INCREMENTAL: keeps the security

typedef _Job = ({
  String? modulePath,
  String source,
  String out,
  List<int> sources,
  List<int> turns,
  String? password,
});

typedef _WriteBlock = Int Function(
  Pointer<pdfium_bindings.FPDF_FILEWRITE>,
  Pointer<Void>,
  UnsignedLong,
);

/// On pdfrx's worker isolate. Returns null when done, else the step that
/// failed and an error code.
(String, int)? _arrange(_Job job) {
  final pdfium = pdfium_bindings.getPdfium(modulePath: job.modulePath);
  return using((arena) {
    final password = job.password;
    final document = pdfium.FPDF_LoadDocument(
      job.source.toNativeUtf8(allocator: arena).cast(),
      password == null
          ? nullptr
          : password.toNativeUtf8(allocator: arena).cast(),
    );
    if (document == nullptr) return ('load', pdfium.FPDF_GetLastError());
    try {
      final count = pdfium.FPDF_GetPageCount(document);
      if (job.sources.any((page) => page < 1 || page > count)) {
        return ('pages', count);
      }

      // Where each new page is in the document right now. The first use of
      // an old page is the page itself; a repeat is a copy added at the end.
      final at = List.filled(job.sources.length, -1);
      final used = <int>{};
      var total = count;
      final one = arena<Int>();
      for (var i = 0; i < at.length; i++) {
        final index = job.sources[i] - 1;
        if (used.add(index)) {
          at[i] = index;
          continue;
        }
        one.value = index;
        if (pdfium.FPDF_ImportPagesByIndex(document, document, one, 1, total) ==
            0) {
          return ('copy', index);
        }
        at[i] = total++;
      }

      // Old pages not used anywhere go, from the last one back.
      for (var index = count - 1; index >= 0; index--) {
        if (used.contains(index)) continue;
        pdfium.FPDFPage_Delete(document, index);
        for (var i = 0; i < at.length; i++) {
          if (at[i] > index) at[i]--;
        }
      }

      // Now every page is a new page: put them all in order.
      final order = arena<Int>(at.length);
      for (var i = 0; i < at.length; i++) {
        order[i] = at[i];
      }
      if (pdfium.FPDF_MovePages(document, order, at.length, 0) == 0) {
        return ('move', at.length);
      }

      for (var i = 0; i < at.length; i++) {
        final turn = job.turns[i] % 4;
        if (turn == 0) continue;
        final page = pdfium.FPDF_LoadPage(document, i);
        if (page == nullptr) return ('turn', i);
        pdfium.FPDFPage_SetRotation(
          page,
          (pdfium.FPDFPage_GetRotation(page) + turn) % 4,
        );
        pdfium.FPDF_ClosePage(page);
      }

      return _save(pdfium, document, job.out, arena);
    } finally {
      pdfium.FPDF_CloseDocument(document);
    }
  });
}

(String, int)? _save(
  pdfium_bindings.PDFium pdfium,
  pdfium_bindings.FPDF_DOCUMENT document,
  String path,
  Arena arena,
) {
  final RandomAccessFile file;
  try {
    file = File(path).openSync(mode: FileMode.write);
  } on FileSystemException catch (e) {
    return ('write', e.osError?.errorCode ?? 0);
  }
  int? writeError;
  int write(
    Pointer<pdfium_bindings.FPDF_FILEWRITE> self,
    Pointer<Void> data,
    int size,
  ) {
    try {
      file.writeFromSync(data.cast<Uint8>().asTypedList(size));
      return 1;
    } on FileSystemException catch (e) {
      writeError = e.osError?.errorCode ?? 0;
      return 0;
    }
  }

  final callable = NativeCallable<_WriteBlock>.isolateLocal(
    write,
    exceptionalReturn: 0,
  );
  try {
    final writer = arena<pdfium_bindings.FPDF_FILEWRITE>();
    writer.ref.version = 1;
    writer.ref.WriteBlock = callable.nativeFunction;
    final saved = pdfium.FPDF_SaveAsCopy(document, writer, _noIncremental);
    if (writeError case final code?) return ('write', code);
    if (saved == 0) return ('save', pdfium.FPDF_GetLastError());
    file.flushSync();
    return null;
  } on FileSystemException catch (e) {
    return ('write', e.osError?.errorCode ?? 0);
  } finally {
    callable.close();
    file.closeSync();
  }
}
