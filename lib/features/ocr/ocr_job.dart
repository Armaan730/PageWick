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
  const OcrIdle({this.left});

  /// How many pages are still unread, when the job has been through the
  /// document since it was opened; otherwise null.
  final int? left;
}

/// Reading page [done] + 1 of [total]. [total] is 0 while working out which
/// pages need reading.
final class OcrRunning extends OcrProgress {
  const OcrRunning(this.done, this.total);

  final int done;
  final int total;
}

/// Finished: [read] pages were read, text was found on [withText] of them,
/// and [failed] couldn't be read; [left] are still unread, the failed ones
/// among them, or null when it stopped before knowing. [cancelled] when the user stopped it,
/// [gaveUp] when it stopped because page after page failed.
final class OcrDone extends OcrProgress {
  const OcrDone({
    required this.read,
    required this.withText,
    required this.failed,
    this.left,
    this.cancelled = false,
    this.gaveUp = false,
  });

  final int read;
  final int withText;
  final int failed;
  final int? left;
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
    if (state case OcrDone(:final left)) state = OcrIdle(left: left);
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
          left: pages.length - read,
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
            left: pages.length - read,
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
            left: pages.length - read,
            gaveUp: true,
          );
        }
      }
    }
    _finish(read: read, withText: withText, failed: failed, left: failed);
  }

  void _finish({
    int read = 0,
    int withText = 0,
    int failed = 0,
    int? left,
    bool cancelled = false,
    bool gaveUp = false,
  }) {
    if (!ref.mounted) return;
    state = OcrDone(
      read: read,
      withText: withText,
      failed: failed,
      left: left,
      cancelled: cancelled,
      gaveUp: gaveUp,
    );
  }
}

final ocrJobProvider = NotifierProvider.autoDispose
    .family<OcrJob, OcrProgress, OpenedDocument>(OcrJob.new);

/// Whether a page of a document has nothing to search or copy: no text of
/// its own, and not read by the job yet. Checked again when pages are read.
final pageNeedsReadingProvider = FutureProvider.autoDispose
    .family<bool, (OpenedDocument, int)>((ref, key) async {
      final (document, page) = key;
      ref.watch(recognisedPageCountProvider(document.hash));
      final read = await ref
          .watch(ocrRepositoryProvider)
          .recognisedPages(document.hash);
      if (read.contains(page)) return false;
      return !await ref
          .watch(pdfServiceProvider)
          .pageHasText(document.pdf.document, page);
    });

/// Whether the reader offers *Recognise text* for [document], with page
/// [page] in view: a recogniser on this phone, pages left to read, and not
/// reading them already.
///
/// Which pages of a PDF need reading is only known once the job has looked
/// at them all. Before that, a scanned PDF (no text found when it was
/// opened) is offered it until every page is read, and one that has text is
/// offered it on a page without any.
bool canRecogniseText(WidgetRef ref, OpenedDocument document, int page) {
  if (ref.watch(ocrAvailableProvider).value != true) return false;
  final progress = ref.watch(ocrJobProvider(document));
  if (progress is OcrRunning) return false;
  if (progress case OcrIdle(:final left?)) return left > 0;
  if (document.pdf.hasTextLayer) {
    return ref.watch(pageNeedsReadingProvider((document, page))).value ?? false;
  }
  final read = ref.watch(recognisedPageCountProvider(document.hash)).value ?? 0;
  return read < document.pdf.pageCount;
}

/// Whether the reader offers *Save a searchable copy* for [document]: text
/// was found on some of its pages, and it isn't reading more just now.
bool canSaveSearchableCopy(WidgetRef ref, OpenedDocument document) {
  if (ref.watch(ocrJobProvider(document)) is OcrRunning) return false;
  final found = ref.watch(recognisedTextCountProvider(document.hash)).value;
  return (found ?? 0) > 0;
}
