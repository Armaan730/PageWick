part of 'reader_screen.dart';

/// The reader on Windows: its toolbar and lists ([WindowsReader]) round the
/// pages, the zoom in percent, and the keyboard.
extension _Windows on _ReaderScreenState {
  Widget _buildWindows(BuildContext context) => FocusScope(
    autofocus: true,
    onKeyEvent: _onScopeKey,
    child: Scaffold(
      body: WindowsReader(
        document: widget.document,
        history: _history,
        zoom: _zoomPercent,
        fitsWidth: _fitsWidth,
        loadOutline: () =>
            _outline ??= widget.document.pdf.document.loadOutline(),
        openedSections: _openedSections,
        onDest: (dest) => _jump((c) => _showDest(c, dest)),
        onPage: _jumpToPage,
        onAnnotation: _showAnnotation,
        onExport: _exportAnnotations,
        actions: WindowsReaderActions(
          onGoToPage: _jumpToPage,
          onZoom: _stepZoom,
          onFit: _toggleFit,
          onHighlight: _highlight,
          onNote: _toggleNote,
          onDraw: _draw,
          onFind: _toggleSearch,
          onCancelEdit: _cancelEdit,
          onDone: _doneEditing,
          onColour: _recolour,
          onComment: _comment,
          onDelete: _deleteSelected,
          onAddSignature: _addSignature,
          onAddDate: _addDate,
          onStopSigning: _leaveSigning,
          onSaveSigned: _saveSigned,
          onStopForm: _leaveForm,
          onSaveForm: _saveFilled,
          menu: _menuActions,
        ),
        findPanel: WindowsFindPanel(
          box: ReaderSearchBar(
            document: widget.document,
            focus: _findFocus,
            onRecogniseText: _recogniseText,
            onQuery: _onSearchQuery,
            onNext: () => _stepMatch(forward: true),
          ),
          searcher: _searcher,
          onPrevious: () => _stepMatch(forward: false),
          onNext: () => _stepMatch(forward: true),
          onMatch: (index) => _searcher.value?.goToMatchOfIndex(index),
          onClose: _endFind,
        ),
        pages: Listener(
          // The mouse's own Back button, as Alt+Left.
          onPointerDown: (event) {
            if (event.buttons == kBackMouseButton) _goBack();
          },
          child: _windowsPages(),
        ),
      ),
    ),
  );

  /// The viewer and what lies over it. Hints and the panels for typing are
  /// at the bottom; the tools are all in the toolbar.
  Widget _windowsPages() => Stack(
    children: [
      Positioned.fill(child: _viewer(onKey: _onPagesKey)),
      Positioned.fill(child: _inkLayer()),
      Positioned(
        top: Tokens.space1,
        bottom: Tokens.space1,
        right: 0,
        width: WindowsScrollBar.width,
        child: Consumer(
          builder: (context, ref, _) {
            final mode = ref.watch(
              readerProvider(widget.document).select((s) => s.mode),
            );
            // Pages turned one at a time aren't scrolled.
            if (mode == ScrollMode.paged) return const SizedBox.shrink();
            return WindowsScrollBar(
              controller: _viewerController,
              view: _view,
              onDragStart: _onScrubStart,
            );
          },
        ),
      ),
      Positioned.fill(child: _signingLayer(EdgeInsets.zero)),
      Positioned(
        left: Tokens.space4,
        right: Tokens.space4,
        bottom: Tokens.space4,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: Tokens.space2,
          children: [
            OcrProgressCard(document: widget.document),
            FormCard(document: widget.document, onFill: _fillIn),
            ReaderNoteHint(document: widget.document),
            _ToolHint(document: widget.document, untouched: _drawHint),
          ],
        ),
      ),
      Positioned(
        left: 0,
        right: 0,
        bottom: 0,
        child: _UnlessSigning(
          document: widget.document,
          signing: SigningBottomBar(
            document: widget.document,
            onPick: _pickStamp,
            onAdd: _addSignature,
            onDate: _addDate,
            onSave: _saveSigned,
          ),
          typing: TypeOnPageBar(
            document: widget.document,
            onSave: _saveSigned,
            onPanelSize: _onFormPanelSize,
          ),
          filling: FormBottomBar(
            document: widget.document,
            onSave: _saveFilled,
            onPanelSize: _onFormPanelSize,
          ),
          child: const SizedBox.shrink(),
        ),
      ),
    ],
  );

  // ---- its tab --------------------------------------------------------------

  /// A tool chosen in the library for this PDF, which is already open.
  void _startFromTab(ReaderStart start) {
    if (_formState.active ||
        ref.read(signingProvider(widget.document)).active) {
      return;
    }
    _reader.setDrawing(false);
    _start(start);
  }

  bool _isUnsaved() {
    final form = _formState;
    final signing = ref.read(signingProvider(widget.document));
    return form.changed ||
        form.saving ||
        signing.placed.isNotEmpty ||
        signing.saving;
  }

  /// Before the tab closes: asks about what isn't saved. False to stay.
  Future<bool> _mayLeave() async {
    if (_formState.active) await _leaveForm();
    if (!mounted) return true;
    SigningState signing() => ref.read(signingProvider(widget.document));
    if (signing().active) await _leaveSigning();
    return !mounted || !(_formState.active || signing().active);
  }

  // ---- the toolbar ----------------------------------------------------------

  void _jumpToPage(int page) {
    _jump((c) => _showPage(c, page));
    _focusPages();
  }

  /// So that the arrow keys scroll the pages again.
  void _focusPages() {
    final viewer = _viewerController.value;
    if (viewer != null && viewer.isReady) viewer.requestFocus();
  }

  /// Highlights the text that's selected; without any, turns Highlight on
  /// (or off), and text is highlighted as it's selected.
  void _highlight() {
    final viewer = _viewerController.value;
    if (viewer != null && viewer.isReady) {
      final selection = viewer.textSelectionDelegate;
      if (selection.hasSelectedText) {
        _markText(selection, AnnotationKind.highlight);
        return;
      }
    }
    final marking = ref.read(readerProvider(widget.document)).marking;
    _reader.setMarking(!marking);
    _repaint();
  }

  void _toggleNote() {
    final placing = ref.read(readerProvider(widget.document)).placingNote;
    placing ? _reader.setPlacingNote(false) : _addNote();
  }

  void _toggleSearch() {
    final open = ref.read(readerProvider(widget.document)).searchOpen;
    open ? _endFind() : _openSearch();
  }

  void _endFind() {
    _closeSearch();
    _focusPages();
  }

  /// Done: keeps what was drawn or changed.
  void _doneEditing() => ref.read(readerProvider(widget.document)).drawing
      ? _reader.setDrawing(false)
      : _select(null);

  // ---- zoom -----------------------------------------------------------------

  /// The page's zoom for the toolbar, after every move of the view.
  void _updateZoom() {
    // The viewer can move its pages in the middle of a frame, when the
    // toolbar can't be told.
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted) _updateZoom();
      });
      return;
    }
    final viewer = _viewerController.value;
    if (viewer == null || !viewer.isReady) return;
    _zoomPercent.value = zoomPercent(viewer, _pageRead);
    final wide = fitWidthZoom(viewer, viewer.viewSize);
    _fitsWidth.value = (viewer.currentZoom / wide - 1).abs() < 0.005;
  }

  PdfPage get _pageRead {
    final number = ref.read(readerProvider(widget.document)).pageNumber;
    return widget.document.pdf.document.pages[number - 1];
  }

  void _stepZoom({required bool up}) {
    final viewer = _viewerController.value;
    if (viewer == null || !viewer.isReady) return;
    _zoomTo(nextZoomPercent(zoomPercent(viewer, _pageRead), up: up));
  }

  void _zoomTo(int percent) {
    final viewer = _viewerController.value;
    if (viewer == null || !viewer.isReady) return;
    _setZoom(viewer, zoomForPercent(viewer, _pageRead, percent));
  }

  /// Zooms round the middle of the view. At once: the steps are small, and
  /// a second click counts from where the first one went.
  void _setZoom(PdfViewerController viewer, double zoom) {
    final view = viewer.viewSize;
    viewer.zoomOnLocalPosition(
      localPosition: view.center(Offset.zero),
      newZoom: zoom.clamp(viewer.minScale, viewer.maxScale),
      duration: Duration.zero,
    );
  }

  /// The whole width of the pages, or the whole page if they have that.
  Future<void> _toggleFit() async {
    final viewer = _viewerController.value;
    if (viewer == null || !viewer.isReady) return;
    final view = viewer.viewSize;
    if (!_fitsWidth.value) return _setZoom(viewer, fitWidthZoom(viewer, view));
    final page = _pageRead.pageNumber;
    _setZoom(viewer, fitPageZoom(viewer, view));
    await _showPage(viewer, page, duration: Duration.zero);
  }

  // ---- the keyboard -----------------------------------------------------------

  /// Keys that nothing in the reader took. With the pages in focus they come
  /// through [_onPagesKey] first.
  KeyEventResult _onScopeKey(FocusNode _, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    return _onReaderKey(event.logicalKey, onPages: false)
        ? KeyEventResult.handled
        : KeyEventResult.ignored;
  }

  bool _onPagesKey(LogicalKeyboardKey key, {required bool onPages}) =>
      _onReaderKey(key, onPages: onPages);

  bool _onReaderKey(LogicalKeyboardKey key, {required bool onPages}) {
    final keyboard = HardwareKeyboard.instance;
    final control = keyboard.isControlPressed;
    final typing = isTyping;
    if (control && key == LogicalKeyboardKey.keyF) {
      _find();
      return true;
    }
    if (key == LogicalKeyboardKey.escape) return _escape(typing: typing);
    if (typing) return false;
    if (keyboard.isAltPressed) {
      if (key != LogicalKeyboardKey.arrowLeft) return false;
      _goBack();
      return true;
    }
    if (control) return _onControlKey(key, shift: keyboard.isShiftPressed);
    final viewer = _viewerController.value;
    if (viewer == null || !viewer.isReady) return false;
    switch (key) {
      case LogicalKeyboardKey.home:
        _jumpToPage(1);
      case LogicalKeyboardKey.end:
        _jumpToPage(widget.document.pdf.pageCount);
      case LogicalKeyboardKey.pageDown:
        _turn(viewer, forward: true);
      case LogicalKeyboardKey.pageUp:
        _turn(viewer, forward: false);
      // Elsewhere it presses the button in focus.
      case LogicalKeyboardKey.space when onPages:
        _turn(viewer, forward: !keyboard.isShiftPressed);
      default:
        return false;
    }
    return true;
  }

  bool _onControlKey(LogicalKeyboardKey key, {required bool shift}) {
    switch (key) {
      case LogicalKeyboardKey.keyZ:
        _undoKey(redo: shift);
      case LogicalKeyboardKey.keyY:
        _undoKey(redo: true);
      case LogicalKeyboardKey.keyP:
        _printKey();
      case LogicalKeyboardKey.equal ||
          LogicalKeyboardKey.add ||
          LogicalKeyboardKey.numpadAdd:
        _stepZoom(up: true);
      case LogicalKeyboardKey.minus || LogicalKeyboardKey.numpadSubtract:
        _stepZoom(up: false);
      case LogicalKeyboardKey.digit0 || LogicalKeyboardKey.numpad0:
        _zoomTo(100);
      default:
        return false;
    }
    return true;
  }

  /// Not while a form or a signature has the toolbar: what's being filled in
  /// isn't in the file yet.
  void _printKey() {
    if (_formState.active ||
        ref.read(signingProvider(widget.document)).active) {
      return;
    }
    unawaited(_print());
  }

  void _undoKey({required bool redo}) {
    if (_formState.active) {
      if (!redo && _formState.canUndo && !_formState.saving) _forms.undo();
      return;
    }
    if (ref.read(signingProvider(widget.document)).active) return;
    if (redo ? _history.canRedo : _history.canUndo) redo ? _redo() : _undo();
  }

  /// Ctrl+F: opens Find, or goes back to its box.
  void _find() {
    if (_formState.active ||
        ref.read(signingProvider(widget.document)).active) {
      return;
    }
    final reader = ref.read(readerProvider(widget.document));
    if (reader.searchOpen) return _findFocus.requestFocus();
    // Its button isn't there either then.
    if (!reader.drawing && reader.selected == null) _openSearch();
  }

  /// A step out of what's being done; never out of the reader.
  bool _escape({required bool typing}) {
    final reader = ref.read(readerProvider(widget.document));
    final viewer = _viewerController.value;
    if (_formState.active) {
      _backFromForm();
    } else if (ref.read(signingProvider(widget.document)).active) {
      _backFromSigning();
    } else if (reader.drawing) {
      _reader.setDrawing(false);
    } else if (reader.placingNote) {
      _reader.setPlacingNote(false);
    } else if (reader.marking) {
      _reader.setMarking(false);
    } else if (reader.selected != null) {
      _select(null);
    } else if (viewer != null &&
        viewer.isReady &&
        viewer.textSelectionDelegate.hasSelectedText) {
      viewer.textSelectionDelegate.clearTextSelection();
    } else if (reader.searchOpen) {
      _endFind();
    } else if (typing) {
      _focusPages();
    } else {
      return false;
    }
    return true;
  }

  /// Page Up, Page Down and Space: nearly as far as is in sight, or a page
  /// when they're read one at a time.
  void _turn(PdfViewerController viewer, {required bool forward}) {
    final reader = ref.read(readerProvider(widget.document));
    if (reader.mode == ScrollMode.paged) {
      final viewed = viewer.layout.spreadIndexOf(reader.pageNumber);
      var page = reader.pageNumber;
      // To the next page that isn't beside this one.
      do {
        page += forward ? 1 : -1;
      } while (page >= 1 &&
          page <= reader.pageCount &&
          viewed >= 0 &&
          viewer.layout.spreadIndexOf(page) == viewed);
      if (page < 1 || page > reader.pageCount) return;
      viewer.goToPage(pageNumber: page);
      return;
    }
    final visible = viewer.visibleRect;
    final far = visible.height * (forward ? 0.9 : -0.9);
    viewer.goToPosition(
      documentOffset: visible.topLeft.translate(0, far),
      duration: const Duration(milliseconds: 120),
    );
  }
}

/// How to use the tool that's on: Highlight, or the pen until it's used.
class _ToolHint extends ConsumerWidget {
  const _ToolHint({required this.document, required this.untouched});

  final OpenedDocument document;
  final ValueListenable<bool> untouched;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final provider = readerProvider(document);
    final (marking, drawing) = ref.watch(
      provider.select((s) => (s.marking, s.drawing)),
    );
    if (marking) {
      return DockHint(
        l10n.readerMarkHint,
        onCancel: () => ref.read(provider.notifier).setMarking(false),
      );
    }
    if (!drawing) return const SizedBox.shrink();
    return ValueListenableBuilder(
      valueListenable: untouched,
      builder: (context, show, _) =>
          show ? DockHint(l10n.readerDrawHint) : const SizedBox.shrink(),
    );
  }
}
