part of 'reader_screen.dart';

/// Highlights and other marks, the pen, sticky notes, selecting a mark,
/// and undo. Every change goes through [AnnotationHistory].
extension _Annotating on _ReaderScreenState {
  /// Highlights and other text marks, then pen strokes on top, then the
  /// outline round the selected one.
  void _paintAnnotations(Canvas canvas, Rect pageRect, PdfPage page) {
    final number = page.pageNumber;
    final pageColour = ref.read(pageColourProvider);
    final marks = _textMarks[number];
    if (marks != null) {
      paintTextMarks(canvas, pageRect, page, marks, pageColour: pageColour);
    }
    final live = _liveStroke;
    final strokes = [
      for (final stroke in _ink[number] ?? const <InkStroke>[])
        if (!_erasing.contains(stroke.id)) stroke,
      for (final unsaved in _unsavedStrokes)
        if (unsaved.page == number) unsaved.stroke,
      if (live != null && live.$1 == number) live.$2,
    ];
    if (strokes.isNotEmpty) {
      paintInk(canvas, pageRect, page, strokes, pageColour: pageColour);
    }
    paintStamps(
      canvas,
      pageRect,
      Size(page.width, page.height),
      ref
          .read(signingProvider(widget.document))
          .placed
          .where((placed) => placed.page == number),
      pageColour: pageColour,
    );
    final selected = ref.read(readerProvider(widget.document)).selected;
    if (selected == null) return;
    final bounds = selectionBounds(
      selected,
      marks: marks ?? const [],
      strokes: _ink[number] ?? const [],
    );
    if (bounds == null) return;
    paintSelectionOutline(
      canvas,
      bounds.toRectInDocument(page: page, pageRect: pageRect),
      colour: _selectionColour,
      zoom: _viewerController.value?.currentZoom ?? 1,
    );
  }

  void _repaint() {
    // A change can finish after the reader has closed.
    if (!mounted) return;
    final viewer = _viewerController.value;
    if (viewer != null && viewer.isReady) viewer.invalidate();
  }

  /// Takes out the pen.
  void _draw() {
    _drawHint.value = true;
    _penOptions.value = false;
    _history.startEdit();
    _reader.setDrawing(true);
    // They open from the pen's dock, so once it's there.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _penOptions.value = true;
    });
  }

  /// The ✕ while drawing or while a mark is selected: takes back what was
  /// changed since, asking first, and goes back to reading. (Done and Back
  /// keep it.)
  Future<void> _cancelEdit() async {
    final drawing = ref.read(readerProvider(widget.document)).drawing;
    if (_history.edited) {
      final l10n = AppLocalizations.of(context);
      final discard = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(
            drawing ? l10n.signDiscardDrawing : l10n.organiseDiscardTitle,
          ),
          content: Text(
            drawing ? l10n.drawDiscardBody : l10n.annotationDiscardBody,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(
                drawing ? l10n.drawKeepDrawing : l10n.annotationKeepEditing,
              ),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(l10n.formDiscard),
            ),
          ],
        ),
      );
      if (discard != true || !mounted) return;
    }
    drawing ? _reader.setDrawing(false) : _select(null);
    await _saveAnnotation(
      () => _history.undoEdit((change) => _settle(change, undone: true)),
    );
  }

  void _onDrawing(int page, InkStroke? stroke) {
    _liveStroke = stroke == null ? null : (page, stroke);
    _repaint();
  }

  /// Saves a finished stroke, with fewer points where the line is straight
  /// enough that nobody would see the difference.
  Future<void> _onDrawn(int page, InkStroke stroke) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final unsaved = _UnsavedStroke(page, stroke);
    _unsavedStrokes.add(unsaved);
    _liveStroke = null;
    _repaint();
    try {
      final ids = await _history.add(
        () async => [
          await _annotations.addInk(
            widget.document.hash,
            page: page,
            width: stroke.width,
            points: simplifyStroke(stroke.points, 0.25),
            color: stroke.color.toARGB32(),
            at: DateTime.now(),
          ),
        ],
      );
      unsaved.id = ids.single;
      // Usually the database's update comes after this, and removes it
      // (see initState); if it came first, it's drawn from [_ink] already.
      if (_ink[page]?.any((s) => s.id == unsaved.id) ?? false) {
        _unsavedStrokes.remove(unsaved);
      }
    } on Object catch (e, stack) {
      _logger.error(e, stack, context: 'save stroke');
      _unsavedStrokes.remove(unsaved);
      _repaint();
      messenger.showSnackBar(SnackBar(content: Text(l10n.markFailed)));
    }
  }

  /// Hides every stroke the eraser touches, until the sweep ends.
  void _onErase(int page, PdfPoint point, double radius) {
    final touched = [
      for (final stroke in _ink[page] ?? const <InkStroke>[])
        if (stroke.id != null &&
            !_erasing.contains(stroke.id) &&
            strokeTouches(stroke, point, radius))
          stroke.id!,
    ];
    if (touched.isEmpty) return;
    _sweep.addAll(touched);
    _erasing.addAll(touched);
    _repaint();
  }

  /// Deletes what the sweep touched, or (when it was the start of a pinch)
  /// shows it again.
  void _onEraseEnd({required bool keep}) {
    final sweep = _sweep.toList();
    _sweep.clear();
    if (sweep.isEmpty) return;
    void showAgain() {
      _erasing.removeAll(sweep);
      _repaint();
    }

    if (!keep) return showAgain();
    _saveAnnotation(() async {
      try {
        await _history.change(sweep, () => _annotations.deleteAll(sweep));
      } on Object {
        showAgain();
        rethrow;
      }
    });
  }

  /// Saves the selected text as a highlight, underline or strikethrough,
  /// one row per page it covers. With [comment], the comment editor opens
  /// first: the mark is saved with the comment on its first row, as one
  /// step to undo, and nothing is saved if the editor is cancelled.
  Future<void> _markText(
    PdfTextSelectionDelegate selection,
    AnnotationKind kind, {
    bool comment = false,
  }) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final ranges = await selection.getSelectedTextRanges();
      // The text is kept for the annotations list, which shows and exports
      // it, so only when the PDF allows copying.
      final keepText = widget.document.pdf.allowsCopying;
      final pieces = [
        for (final range in ranges)
          MarkedText(
            page: range.pageNumber,
            lines: textLinesOf(range),
            quote: keepText ? range.text : null,
          ),
      ];
      await selection.clearTextSelection();
      // Nothing to draw (only spaces were selected): no mark, and no comment
      // written for nothing.
      if (pieces.every((piece) => piece.lines.isEmpty)) return;
      String? text;
      if (comment) {
        if (!mounted) return;
        final edit = await showNoteEditor(context, comment: true);
        if (!mounted || edit is! NoteSaved) return;
        text = edit.text;
      }
      await _history.add(() async {
        final at = DateTime.now();
        final ids = await _annotations.addTextMark(
          widget.document.hash,
          kind: kind,
          color: defaultMarkColor(kind).toARGB32(),
          pieces: pieces,
          at: at,
        );
        if (text != null && ids.isNotEmpty) {
          await _annotations.setNote(ids.first, text, at: at);
        }
        return ids;
      });
    } on Object catch (e, stack) {
      _logger.error(e, stack, context: 'mark text');
      messenger.showSnackBar(SnackBar(content: Text(l10n.markFailed)));
    }
  }

  /// The sticky notes of one page, as icons on it.
  List<Widget> _buildPageOverlays(
    BuildContext context,
    Rect pageRect,
    PdfPage page,
  ) {
    // Filling in a form: its fields instead.
    final form = _formState;
    if (form.active) {
      return formFieldOverlays(
        page,
        pageRect,
        document: widget.document,
        fields: form.fields,
        onTap: _onFormFieldTap,
      );
    }
    final notes = _notes[page.pageNumber];
    if (notes == null) return const [];
    return noteIcons(page, pageRect, notes, onOpen: _openNote);
  }

  /// Add note: wait for a tap that says where. With TalkBack, tapping a spot
  /// on the page is hard, so the note goes in the top corner of the page
  /// being read instead, and can be read and changed from there.
  void _addNote() {
    if (MediaQuery.accessibleNavigationOf(context)) {
      final number = ref.read(readerProvider(widget.document)).pageNumber;
      final page = widget.document.pdf.document.pages[number - 1];
      _newNote(number, cornerNotePoint(page));
      return;
    }
    _reader.setPlacingNote(true);
  }

  /// A tap on a page while placing a note puts it there. Otherwise a tap
  /// on a highlight, underline, strikethrough or pen stroke selects it, and
  /// a tap anywhere else lets go of the selection.
  bool _onPageTap(Offset documentPosition, PdfViewerController controller) {
    final state = ref.read(readerProvider(widget.document));
    if (state.drawing) return false;
    final hit = controller.getPdfPageHitTestResult(
      documentPosition,
      useDocumentLayoutCoordinates: true,
    );
    if (_formState.active) {
      _onFormTap(hit, controller);
      return true;
    }
    if (ref.read(signingProvider(widget.document)).active) {
      _onSigningTap(hit);
      return true;
    }
    if (state.placingNote) {
      // Between pages: keep waiting for a tap on one.
      if (hit == null) return true;
      _reader.setPlacingNote(false);
      _newNote(hit.page.pageNumber, hit.offset);
      return true;
    }
    final id = hit == null ? null : _annotationAt(hit.page, hit.offset);
    if (id != null) {
      _select(id);
      return true;
    }
    if (state.selected != null) {
      _select(null);
      return true;
    }
    return false;
  }

  /// The mark or stroke at [point] on [page], if any.
  int? _annotationAt(PdfPage page, PdfPoint point) {
    final controller = _viewerController.value;
    final index = page.pageNumber - 1;
    final layouts = controller?.layout.pageLayouts;
    if (controller == null || layouts == null || index >= layouts.length) {
      return null;
    }
    // A fingertip's slack on screen, in the page's points.
    final pointsPerPixel =
        page.width / layouts[index].width / controller.currentZoom;
    return annotationAt(
      point,
      marks: _textMarks[page.pageNumber] ?? const [],
      strokes: [
        for (final stroke in _ink[page.pageNumber] ?? const <InkStroke>[])
          if (!_erasing.contains(stroke.id)) stroke,
      ],
      reach: selectReach * pointsPerPixel,
    );
  }

  void _select(int? id) {
    final selected = ref.read(readerProvider(widget.document)).selected;
    if (id != null && id != selected) _history.startEdit();
    _reader.select(id);
    _repaint();
  }

  /// Gives the selected mark or stroke a new colour.
  Future<void> _recolour(Annotation row, Color colour) => _saveAnnotation(
    () => _history.change(
      [row.id],
      () => _annotations.setColor(
        [row.id],
        colour.toARGB32(),
        at: DateTime.now(),
      ),
    ),
  );

  /// Adds, changes or removes the comment on marked text.
  Future<void> _comment(Annotation row) async {
    final note = row.note?.trim();
    final edit = await showNoteEditor(
      context,
      text: note == null || note.isEmpty ? null : note,
      comment: true,
    );
    if (!mounted) return;
    final String? text;
    switch (edit) {
      case NoteSaved(text: final saved):
        text = saved;
      case NoteDeleted():
        text = null; // takes the comment off
      case null:
        return;
    }
    await _saveAnnotation(
      () => _history.change([
        row.id,
      ], () => _annotations.setNote(row.id, text, at: DateTime.now())),
    );
  }

  /// Deletes the selected mark or stroke, with Undo on the message.
  Future<void> _deleteSelected(Annotation row) async {
    _select(null);
    await _delete(row.id, row.kind);
  }

  Future<void> _delete(int id, AnnotationKind kind) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    var deleted = false;
    await _saveAnnotation(() async {
      await _history.change([id], () => _annotations.delete(id));
      deleted = true;
    });
    if (!deleted || !mounted) return;
    final message = showActionMessage(
      messenger,
      text: l10n.annotationDeleted(annotationKindName(l10n, kind)),
      label: l10n.undo,
      // Never on a reader that has closed (see dispose).
      onPressed: () {
        if (mounted) _undo();
      },
    );
    _undoMessage = message;
    message.closed.whenComplete(() {
      if (identical(_undoMessage, message)) _undoMessage = null;
    });
  }

  void _undo() {
    if (mounted) _step(_history.undo, undo: true);
  }

  void _redo() {
    if (mounted) _step(_history.redo, undo: false);
  }

  /// Undoes or redoes one change.
  Future<void> _step(
    Future<AnnotationChange?> Function() step, {
    required bool undo,
  }) => _saveAnnotation(() async {
    final change = await step();
    if (change != null) _settle(change, undone: undo);
  });

  /// After an undo or redo: strokes put back may still be hidden as being
  /// erased, and strokes taken out may still be waiting to be saved. Both
  /// are settled here, so the page shows what the database has.
  void _settle(AnnotationChange change, {required bool undone}) {
    final restored = undone ? change.before : change.after;
    final removed = {
      for (final a in undone ? change.after : change.before) a.id,
    };
    _erasing.removeAll(restored.map((a) => a.id));
    _unsavedStrokes.removeWhere((s) => removed.contains(s.id));
    _repaint();
  }

  Future<void> _newNote(int page, PdfPoint point) async {
    final edit = await showNoteEditor(context);
    if (edit is! NoteSaved || !mounted) return;
    await _saveAnnotation(
      () => _history.add(
        () async => [
          await _annotations.addNote(
            widget.document.hash,
            page: page,
            point: point,
            text: edit.text,
            color: defaultNoteColor.toARGB32(),
            at: DateTime.now(),
          ),
        ],
      ),
    );
  }

  Future<void> _openNote(NoteMark note) async {
    if (ref.read(signingProvider(widget.document)).active) return;
    final edit = await showNoteEditor(context, text: note.text);
    if (!mounted) return;
    switch (edit) {
      case NoteSaved(:final text):
        await _saveAnnotation(
          () => _history.change([
            note.id,
          ], () => _annotations.setNote(note.id, text, at: DateTime.now())),
        );
      case NoteDeleted():
        await _delete(note.id, AnnotationKind.note);
      case null:
        break;
    }
  }

  /// Runs a change to the annotations, saying so if it fails. Called while
  /// the reader is open; the change itself may finish after it has closed,
  /// so what's needed from the context is read first.
  Future<void> _saveAnnotation(Future<void> Function() change) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await change();
    } on Object catch (e, stack) {
      _logger.error(e, stack, context: 'annotations');
      messenger.showSnackBar(SnackBar(content: Text(l10n.markFailed)));
    }
  }
}
