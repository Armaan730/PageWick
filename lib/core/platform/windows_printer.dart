import 'dart:async';
import 'dart:math';

import 'package:flutter/services.dart';

import '../pdf/page_printer.dart';
import 'print_job.dart';

const _window = MethodChannel('pagewick/window');

/// Shows Windows' print dialog for the PDF at [path] and prints what the
/// user chose, page by page. Null if they changed their mind. The window
/// starts and ends the job (`printing.cpp`), and PDFium draws the pages.
///
/// Throws [PlatformException] if the dialog can't be shown or the printer
/// doesn't take the job.
Future<PrintJob?> startWindowsPrint(
  String path, {
  required String jobName,
  required int currentPage,
}) async {
  final pdf = await PrintablePdf.open(path);
  PrintJob? job;
  try {
    final started = await _window.invokeListMethod<Object>('startPrint', [
      jobName,
      pdf.pageCount,
      currentPage,
      pdf.landscape,
    ]);
    if (started == null) return null;
    final printer = started[0] as int;
    final pages = pagesToPrint(started[1] as List<int>, pdf.pageCount);
    job = PrintJob(pages.length);
    unawaited(job.run(() => _print(job!, pdf, printer, pages)));
    return job;
  } finally {
    if (job == null) await pdf.close();
  }
}

Future<void> _print(
  PrintJob job,
  PrintablePdf pdf,
  int printer,
  List<int> pages,
) async {
  var finished = false;
  try {
    for (final page in pages) {
      if (job.cancelled) return;
      await pdf.printPage(page, printer);
      job.printed.value++;
    }
    finished = !job.cancelled;
  } finally {
    await pdf.close();
    // Throws if the finished job can't be sent.
    await _window.invokeMethod<void>('endPrint', [printer, finished]);
  }
}

/// The pages (from 1) in [ranges]: the first and last page of each, as the
/// print dialog gives them. None means every page.
List<int> pagesToPrint(List<int> ranges, int pageCount) {
  if (ranges.isEmpty) return [for (var i = 1; i <= pageCount; i++) i];
  return [
    for (var i = 0; i + 1 < ranges.length; i += 2)
      for (
        var page = max(1, min(ranges[i], ranges[i + 1]));
        page <= min(pageCount, max(ranges[i], ranges[i + 1]));
        page++
      )
        page,
  ];
}
