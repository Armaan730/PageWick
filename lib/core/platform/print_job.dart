import 'dart:async';

import 'package:flutter/foundation.dart';

/// A PDF PageWick is printing itself, on Windows.
class PrintJob {
  PrintJob(this.pageCount);

  /// How many pages are being printed.
  final int pageCount;

  /// How many of them the printer has.
  final printed = ValueNotifier<int>(0);

  /// Done, cancelled, or completed with what went wrong.
  Future<void> get done => _done.future;
  final _done = Completer<void>();

  bool get cancelled => _cancelled;
  bool _cancelled = false;

  /// Stops after the page that's on its way; the printer drops the job.
  void cancel() => _cancelled = true;

  /// Does the work, [print], and says how it went.
  Future<void> run(Future<void> Function() print) async {
    try {
      await print();
      _done.complete();
    } on Object catch (e, stack) {
      _done.completeError(e, stack);
    }
  }
}
