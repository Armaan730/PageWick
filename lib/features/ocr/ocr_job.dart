import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../core/pdf/pdf_service.dart';
import '../../core/platform/ocr_service.dart';
import '../../core/storage/app_storage.dart';
import '../../core/util/logger.dart';
import '../opening/open_document.dart';
import 'ocr_repository.dart';
import 'recognised_page.dart';

/// Where recognising a document's text has got to.
sealed class OcrProgress {
  const OcrProgress();
}

/// Not started, or finished and acknowledged.
final class OcrIdle extends OcrProgress {
  const OcrIdle();
}

/// Reading page [done] + 1 of [total]. [total] is 0 while working out which
/// pages need reading.
final class OcrRunning extends OcrProgress {
  const OcrRunning(this.done, this.total);

  final int done;
  final int total;
}

/// Finished: [read] pages were read, text was found on [withText] of them,
/// and [failed] couldn't be read. [cancelled] when the user stopped it,
/// [gaveUp] when it stopped because page after page failed.
final class OcrDone extends OcrProgress {
  const OcrDone({
    required this.read,
    required this.withText,
    required this.failed,
    this.cancelled = false,
    this.gaveUp = false,
  });

  final int read;
  final int withText;
  final int failed;
  final bool cancelled;
  final bool gaveUp;

  /// Every page had text already, or had been read before.
  bool get nothingToDo => read == 0 && failed == 0 && !cancelled && !gaveUp;
}

/// Recognises the text on the pages of an open document that have none of
/// their own, one page at a time (PLAN.md Phase 12). Pages read before are
/// skipped, so starting again after a cancel carries on where it stopped.
/// Each page is kept as soon as it's read; closing the reader stops the job
/// and keeps what's done.
class OcrJob extends Notifier<OcrProgress> {
  OcrJob(this.document);

  final OpenedDocument document;

  /// Pages failing one after another: the recogniser is broken, not the
  /// pages.
  static const giveUpAfter = 3;

  bool _cancelled = false;

  @override
  OcrProgress build() {
    ref.onDispose(cancel);
    return const OcrIdle();
  }

  void cancel() => _cancelled = true;

  /// Back to [OcrIdle] once the result has been shown.
  void acknowledge() {
    if (state is OcrDone) state = const OcrIdle();
  }

  Future<void> start() async {
    if (state is OcrRunning) return;
    _cancelled = false;
    final pdf = ref.read(pdfServiceProvider);
    final ocr = ref.read(ocrServiceProvider);
    final repository = ref.read(ocrRepositoryProvider);
    final logger = ref.read(loggerProvider);
    final workDir = Directory(
      p.join(ref.read(appStorageDirProvider).path, 'ocr'),
    );
    final pdfDocument = document.pdf.document;
    state = const OcrRunning(0, 0);

    final done = await repository.recognisedPages(document.hash);
    final pages = <int>[];
    for (var page = 1; page <= document.pdf.pageCount; page++) {
      if (_cancelled || !ref.mounted) return _finish(cancelled: true);
      if (done.contains(page)) continue;
      try {
        if (await pdf.pageHasText(pdfDocument, page)) continue;
      } on Object catch (e, stack) {
        // The reader closed under it: the document is gone.
        if (_cancelled || !ref.mounted) return _finish(cancelled: true);
        // PDFium failing on this page: reading it will fail and be counted.
        logger.error(e, stack, context: 'check page $page for text');
      }
      pages.add(page);
    }

    var read = 0;
    var withText = 0;
    var failed = 0;
    var failedInARow = 0;
    for (final page in pages) {
      if (_cancelled || !ref.mounted) {
        return _finish(
          read: read,
          withText: withText,
          failed: failed,
          cancelled: true,
        );
      }
      state = OcrRunning(read + failed, pages.length);
      try {
        final result = await recognisePage(
          pdf: pdf,
          ocr: ocr,
          document: pdfDocument,
          pageNumber: page,
          workDir: workDir,
        );
        await repository.save(
          document.hash,
          result,
          engine: ocr.engine,
          at: DateTime.now(),
        );
        read++;
        if (result.lines.isNotEmpty) withText++;
        failedInARow = 0;
      } on Object catch (e, stack) {
        // The reader closed under it: the document is gone.
        if (_cancelled || !ref.mounted) {
          return _finish(
            read: read,
            withText: withText,
            failed: failed,
            cancelled: true,
          );
        }
        // OcrFailed, or PDFium failing on this page.
        logger.error(e, stack, context: 'recognise page $page');
        failed++;
        if (++failedInARow >= giveUpAfter) {
          return _finish(
            read: read,
            withText: withText,
            failed: failed,
            gaveUp: true,
          );
        }
      }
    }
    _finish(read: read, withText: withText, failed: failed);
  }

  void _finish({
    int read = 0,
    int withText = 0,
    int failed = 0,
    bool cancelled = false,
    bool gaveUp = false,
  }) {
    if (!ref.mounted) return;
    state = OcrDone(
      read: read,
      withText: withText,
      failed: failed,
      cancelled: cancelled,
      gaveUp: gaveUp,
    );
  }
}

final ocrJobProvider = NotifierProvider.autoDispose
    .family<OcrJob, OcrProgress, OpenedDocument>(OcrJob.new);

/// Whether the reader offers *Recognise text* for [document]: a scanned PDF
/// (no text found when it was opened), a recogniser on this phone, pages
/// not read yet, and not reading them already.
bool canRecogniseText(WidgetRef ref, OpenedDocument document) {
  if (document.pdf.hasTextLayer) return false;
  if (ref.watch(ocrAvailableProvider).value != true) return false;
  if (ref.watch(ocrJobProvider(document)) is OcrRunning) return false;
  final read = ref.watch(recognisedPageCountProvider(document.hash)).value ?? 0;
  return read < document.pdf.pageCount;
}

/// Whether the reader offers *Save a searchable copy* for [document]: a
/// scanned PDF with pages read, and not reading more just now.
bool canSaveSearchableCopy(WidgetRef ref, OpenedDocument document) {
  if (document.pdf.hasTextLayer) return false;
  if (ref.watch(ocrJobProvider(document)) is OcrRunning) return false;
  final read = ref.watch(recognisedPageCountProvider(document.hash)).value ?? 0;
  return read > 0;
}
