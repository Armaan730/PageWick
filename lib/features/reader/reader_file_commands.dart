part of 'reader_screen.dart';

/// The ⋮ menu's commands that share, print or save the file, or open a
/// page tool on it.
extension _FileCommands on _ReaderScreenState {
  Future<void> _share() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await sharePdf(
        path: widget.document.path,
        displayName: widget.document.displayName,
      );
    } on Object catch (e, stack) {
      _logger.error(e, stack, context: 'share pdf');
      messenger.showSnackBar(SnackBar(content: Text(l10n.shareFailed)));
    }
  }

  /// The page being read, as shown (rotation included), in its own colours.
  Future<void> _savePageImage() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final page = ref.read(readerProvider(widget.document)).pageNumber;
    String? saved;
    try {
      saved = await ref
          .read(pageImageSaverProvider)
          .save(
            widget.document.pdf.document,
            displayName: widget.document.displayName,
            page: page,
          );
    } on Object catch (e, stack) {
      _logger.error(e, stack, context: 'save page image');
    }
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          saved != null ? l10n.pageImageSaved(saved) : l10n.pageImageFailed,
        ),
      ),
    );
  }

  /// Prints the document as shown (rotation included).
  Future<void> _print() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    if (!widget.document.pdf.allowsPrinting) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.printNotAllowed)));
      return;
    }
    if (_printing) return;
    _printing = true;
    PrintJob? job;
    try {
      final reader = ref.read(readerProvider(widget.document));
      job = await ref
          .read(documentPrinterProvider)
          .print(
            widget.document,
            quarterTurns: reader.rotationTurns,
            currentPage: reader.pageNumber,
          );
      if (job == null) return;
      if (mounted) unawaited(showPrintingDialog(context, job));
      await job.done;
    } on Object catch (e, stack) {
      _logger.error(e, stack, context: 'print');
      messenger.showSnackBar(
        SnackBar(
          content: Text(job == null ? l10n.printFailed : l10n.printStopped),
        ),
      );
    } finally {
      _printing = false;
    }
  }

  /// Recognises the text on the pages that have none, in the background.
  void _recogniseText() => _quietly(_ocrJob.start());

  /// Organise pages. After saving over the file, the reader makes way for
  /// the saved file, opened afresh; after saving a copy, it offers to open
  /// the copy instead.
  Future<void> _organise() async {
    // Saving gives the file a new hash: a page read after that would be
    // kept under the old one. Starting again carries on.
    _ocrJob.cancel();
    final l10n = AppLocalizations.of(context);
    final navigator = Navigator.of(context);
    final messenger = _messenger;
    await _flushPosition();
    if (!mounted) return;
    final result = await navigator.push<OrganiseResult>(
      MaterialPageRoute(
        builder: (_) => OrganisePagesScreen(document: widget.document),
      ),
    );
    if (!mounted || result == null) return;
    switch (result) {
      case OrganiseSaved(:final path, :final hash):
        messenger.showSnackBar(SnackBar(content: Text(l10n.organiseSaved)));
        // The version it replaced is now an earlier version.
        ref.invalidate(earlierVersionsProvider);
        // As a Recent document, so an imported copy stays one.
        final row = hash == null ? null : await _library.findByHash(hash);
        if (!mounted) return;
        _openSaved(row == null ? OpenPath(path) : OpenRecent(row));
      case OrganiseCopied(:final path):
        _offerToOpen([path]);
    }
  }

  /// Extract or split pages into new PDFs; the document stays as it is.
  Future<void> _extract() async {
    final navigator = Navigator.of(context);
    await _flushPosition();
    if (!mounted) return;
    final saved = await navigator.push<List<String>>(
      MaterialPageRoute(
        builder: (_) => ExtractPagesScreen(document: widget.document),
      ),
    );
    if (mounted && saved != null && saved.isNotEmpty) _offerToOpen(saved);
  }

  /// Save a smaller copy; the document stays as it is.
  Future<void> _compress() async {
    final l10n = AppLocalizations.of(context);
    final navigator = Navigator.of(context);
    final go = await _despiteCertificate(
      body: l10n.compressCertificateBody,
      go: l10n.compressCertificateGo,
    );
    if (!go) return;
    await _flushPosition();
    if (!mounted) return;
    final result = await navigator.push<CompressResult>(
      MaterialPageRoute(
        builder: (_) => CompressScreen(document: widget.document),
      ),
    );
    if (!mounted) return;
    switch (result) {
      case CompressOpenCopy(:final path):
        _openCopy(path);
      case CompressExtractPages():
        await _extract();
      case null:
    }
  }

  /// Combine this document with others into a new PDF, which opens on top.
  Future<void> _combine() => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => CombineScreen(first: widget.document),
    ),
  );

  /// This file's earlier versions; restoring one opens it in this place.
  Future<void> _earlierVersions() async {
    _ocrJob.cancel(); // As for _organise.
    final l10n = AppLocalizations.of(context);
    final navigator = Navigator.of(context);
    final messenger = _messenger;
    // The version being replaced keeps the latest reading position.
    await _flushPosition();
    if (!mounted) return;
    final path = await navigator.push<String>(
      MaterialPageRoute(
        builder: (_) => EarlierVersionsScreen(path: widget.document.path),
      ),
    );
    if (!mounted || path == null) return;
    messenger.showSnackBar(
      SnackBar(content: Text(l10n.earlierVersionRestored(p.basename(path)))),
    );
    // As a Recent document, so an imported copy stays one.
    final row = await _library.findByPath(path);
    if (!mounted) return;
    _openSaved(row == null ? OpenPath(path) : OpenRecent(row));
  }

  /// Saves the reading position now: copies and saved files take it along,
  /// moved with its page.
  Future<void> _flushPosition() async {
    _saveTimer?.cancel();
    try {
      await _library.saveReadingPosition(
        widget.document.hash,
        page: _latest.pageNumber,
        zoomRatio: _readerNotifier.zoomRatio,
        mode: _latest.mode,
      );
    } catch (e, stack) {
      _logger.error(e, stack, context: 'reader');
    }
  }

  /// Replaces the reader with a file it saved, opened afresh. The file has
  /// this document's password, if it has one.
  void _openSaved(OpenRequest request) => ModalRoute.of(context)!.replaceWith(
    MaterialPageRoute<void>(
      builder: (_) => OpenDocumentScreen(
        request: request,
        password: widget.document.password,
      ),
    ),
  );

  /// Opens a copy just saved at [path]: in the reader's place, or on Windows
  /// in a tab beside it.
  void _openCopy(String path) => onWindows
      ? openDocument(
          context,
          OpenPath(path),
          password: widget.document.password,
        )
      : _openSaved(OpenPath(path));

  /// Says where new PDFs went; one of them can be opened from the message.
  void _offerToOpen(List<String> paths) {
    final l10n = AppLocalizations.of(context);
    if (paths.length > 1) {
      _messenger.showSnackBar(
        SnackBar(content: Text(l10n.extractSavedMany(paths.length))),
      );
      return;
    }
    final path = paths.single;
    showActionMessage(
      _messenger,
      text: l10n.organiseCopySaved(p.basename(path)),
      label: l10n.organiseOpenCopy,
      onPressed: () {
        if (mounted) _openCopy(path);
      },
    );
  }

  Future<void> _exportAnnotations(
    AnnotationExportFormat format,
    List<AnnotationEntry> entries,
  ) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final exporter = ref.read(annotationsExporterProvider);
    final name = widget.document.displayName;
    final now = DateTime.now();
    switch (format) {
      case AnnotationExportFormat.markdown:
        String? saved;
        try {
          saved = await exporter.saveMarkdown(
            entries,
            displayName: name,
            l10n: l10n,
            at: now,
          );
        } on Object catch (e, stack) {
          _logger.error(e, stack, context: 'save annotations');
        }
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              saved != null
                  ? l10n.annotationsSaved(saved)
                  : l10n.annotationsSaveFailed,
            ),
          ),
        );
      case AnnotationExportFormat.text:
        try {
          await exporter.shareText(
            entries,
            displayName: name,
            l10n: l10n,
            at: now,
          );
        } on Object catch (e, stack) {
          _logger.error(e, stack, context: 'share annotations');
          messenger.showSnackBar(
            SnackBar(content: Text(l10n.annotationsShareFailed)),
          );
        }
      case AnnotationExportFormat.pdf:
        await _saveAnnotatedCopy();
    }
  }

  /// Saves a copy in Documents/PageWick with the annotations written into
  /// the PDF, so other apps show them, and offers to open it.
  Future<void> _saveAnnotatedCopy() async {
    final annotations = ref
        .read(annotationsProvider(widget.document.hash))
        .value;
    if (annotations == null || annotations.isEmpty) return;
    final l10n = AppLocalizations.of(context);
    final saver = ref.read(documentSaverProvider);
    final pdf = ref.read(pdfServiceProvider);
    final document = widget.document;
    await _saveCopy(
      saving: l10n.annotatedCopySaving,
      save: () => saveAnnotatedCopy(
        saver: saver,
        pdf: pdf,
        document: document,
        annotations: annotations,
      ),
      failure: (e) => switch (e) {
        AnnotatingNotAllowed() => l10n.annotatedCopyNotAllowed,
        _ => l10n.annotatedCopyFailed,
      },
      what: 'annotated copy',
    );
  }

  /// Saves a copy in Documents/PageWick with the recognised text written in
  /// as invisible text, so other apps can search it, and offers to open it.
  Future<void> _saveSearchableCopy() async {
    final l10n = AppLocalizations.of(context);
    final saver = ref.read(documentSaverProvider);
    final pdf = ref.read(pdfServiceProvider);
    final ocr = ref.read(ocrRepositoryProvider);
    final document = widget.document;
    await _saveCopy(
      saving: l10n.searchableCopySaving,
      save: () => saveSearchableCopy(
        saver: saver,
        pdf: pdf,
        ocr: ocr,
        document: document,
      ),
      failure: (e) => switch (e) {
        ChangingNotAllowed() => l10n.searchableCopyNotAllowed,
        _ => l10n.searchableCopyFailed,
      },
      what: 'searchable copy',
    );
  }

  /// Runs [save], which writes a new PDF and gives its path, saying
  /// [saving] meanwhile, then offers to open the new PDF, or says what went
  /// wrong ([failure] of the error; a full disk is said for every copy).
  /// Everything needed is read before it starts: the reader may be closed
  /// while the copy is written, and the copy is still saved and announced.
  Future<void> _saveCopy({
    required String saving,
    required Future<String> Function() save,
    required String Function(Object error) failure,
    required String what,
  }) async {
    if (_savingCopy) return;
    final l10n = AppLocalizations.of(context);
    final messenger = _messenger;
    _savingCopy = true;
    messenger
      ..removeCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(saving), duration: const Duration(minutes: 5)),
      );
    String? failed;
    String? saved;
    try {
      // The copy takes the reading position along.
      await _flushPosition();
      saved = await save();
    } catch (e, stack) {
      if (e is! AnnotatingNotAllowed && e is! ChangingNotAllowed) {
        _logger.error(e, stack, context: what);
      }
      failed = e is SaveFailed && e.failure == SaveFailure.noSpace
          ? l10n.saveFailedNoSpace
          : failure(e);
    } finally {
      _savingCopy = false;
      // Gone only when the whole app is.
      if (messenger.mounted) messenger.removeCurrentSnackBar();
    }
    if (mounted) {
      if (saved != null) return _offerToOpen([saved]);
    } else if (saved != null && messenger.mounted) {
      // The reader has closed: say where it went, without Open (which would
      // replace a reader that isn't there).
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.organiseCopySaved(p.basename(saved)))),
      );
      return;
    }
    if (failed != null && messenger.mounted) {
      messenger.showSnackBar(SnackBar(content: Text(failed)));
    }
  }
}
