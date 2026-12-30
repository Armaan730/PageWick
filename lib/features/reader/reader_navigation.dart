part of 'reader_screen.dart';

/// Moving round the document: jumps and Back, go to page, the page rail,
/// search, the contents sheet and links.
extension _Navigation on _ReaderScreenState {
  /// Whether pages show in pairs right now (see [readerPageLayout]).
  bool get _twoPages =>
      ref.read(twoPagesProvider) && isWideWindow(MediaQuery.sizeOf(context));

  /// Remembers the current place for Back, then runs [go].
  Future<void> _jump(Future<void> Function(PdfViewerController c) go) async {
    final controller = _viewerController.value;
    if (controller == null || !controller.isReady) return;
    final state = ref.read(readerProvider(widget.document));
    _reader.recordJump(
      ReaderJump(
        pageNumber: state.pageNumber,
        viewMatrix: controller.value.clone(),
        layout: state.layoutWith(twoPages: _twoPages),
      ),
    );
    await go(controller);
  }

  /// Back after a jump: return to exactly where the reader was, or to that
  /// page if the layout has changed since (mode, fit, rotation, or pages
  /// in pairs).
  Future<void> _goBack() async {
    final jump = _reader.popJump();
    final controller = _viewerController.value;
    if (jump == null || controller == null) return;
    final now = ref
        .read(readerProvider(widget.document))
        .layoutWith(twoPages: _twoPages);
    if (jump.layout == now) {
      await controller.goTo(jump.viewMatrix);
    } else {
      await _showPage(controller, jump.pageNumber);
    }
  }

  /// Goes to [page]. On Windows the zoom stays as it was set, where pdfrx's
  /// goToPage zooms out to a page's whole width.
  Future<void> _showPage(
    PdfViewerController controller,
    int page, {
    Duration duration = const Duration(milliseconds: 200),
  }) async {
    if (!_ownJumps) {
      return controller.goToPage(pageNumber: page, duration: duration);
    }
    final layout = controller.layout;
    if (page < 1 || page > layout.pageLayouts.length) return;
    final top = layout.pageLayouts[page - 1].top - layout.margin;
    await controller.goToPosition(
      documentOffset: Offset(leftToShow(controller, page), top),
      duration: duration,
    );
    // Near the end, or with several pages in sight, it isn't at the top.
    if (controller.isReady) controller.setCurrentPageNumber(page);
  }

  /// Goes to where a link or a line of the contents points, on Windows
  /// without the zoom it may ask for.
  Future<void> _showDest(PdfViewerController controller, PdfDest dest) async {
    if (!_ownJumps) {
      await controller.goToDest(dest);
      return;
    }
    final layout = controller.layout;
    final page = dest.pageNumber;
    if (page < 1 || page > layout.pageLayouts.length) return;
    // "Stay at the height it had" is read as the foot of the page by pdfrx.
    final noHeight =
        dest.command == PdfDestCommand.xyz &&
        dest.params?.elementAtOrNull(1) == null;
    final to = noHeight ? null : controller.calcMatrixForDest(dest);
    if (to == null) return _showPage(controller, page);
    final area = layout.pageLayouts[page - 1];
    final top = -to.getTranslation().y / to.getMaxScaleOnAxis();
    await controller.goToPosition(
      documentOffset: Offset(
        leftToShow(controller, page),
        top.clamp(area.top - layout.margin, area.bottom),
      ),
      duration: const Duration(milliseconds: 200),
    );
    if (controller.isReady) controller.setCurrentPageNumber(page);
  }

  /// Scrolling on Windows, where any zoom will do (`windowsPageLayout`).
  bool get _ownJumps =>
      onWindows &&
      ref.read(readerProvider(widget.document)).mode == ScrollMode.continuous;

  Future<void> _goToPage() async {
    final page = await showGoToPageDialog(
      context,
      pageCount: widget.document.pdf.pageCount,
    );
    if (page != null) await _jump((c) => c.goToPage(pageNumber: page));
  }

  /// The page rail: one jump per drag (so Back returns to where the drag
  /// began), then straight to each page it reports.
  void _onScrubStart() => _jump((_) async {});

  void _onScrub(int page) {
    final controller = _viewerController.value;
    if (controller == null) return;
    _showPage(controller, page, duration: Duration.zero);
  }

  /// A new viewer hands over its controller from `initState`, in the middle
  /// of a build, when the search bar can't be told; so the searcher is
  /// swapped once that frame is done.
  void _onViewerChanged() {
    _view.moved();
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted) _swapSearcher();
      });
      return;
    }
    _swapSearcher();
  }

  void _swapSearcher() {
    final controller = _viewerController.value;
    if (controller == _searcherFor) return;
    _searcherFor = controller;
    final old = _searcher.value;
    _searcher.value = controller == null
        ? null
        : PdfTextSearcher(controller, onNavigateToMatch: _showMatch);
    old?.dispose();
    // Keep an ongoing search going on the new viewer, without jumping. Its
    // searcher does nothing until the viewer is ready (pdfrx), so wait for
    // its first view.
    if (_query.isNotEmpty && controller != null) _searchWhenReady(controller);
  }

  void _searchWhenReady(PdfViewerController controller) {
    void run() {
      if (!mounted || _viewerController.value != controller) return;
      if (_query.isNotEmpty) _runSearch(goToFirstMatch: false);
    }

    if (controller.isReady) return run();
    var done = false;
    void onChange() {
      if (done || !controller.isReady) return;
      done = true;
      // Not while pdfrx is going through its listeners (it can't take one
      // being removed then).
      scheduleMicrotask(() => controller.removeListener(onChange));
      run();
    }

    controller.addListener(onChange);
  }

  void _openSearch() => _reader.setSearchOpen(true);

  void _closeSearch() {
    _query = '';
    _searchJumpRecorded = false;
    _searcher.value?.resetTextSearch(); // also clears the highlights
    _reader.setSearchOpen(false);
  }

  void _onSearchQuery(String query) {
    _query = query.trim();
    if (_query.isEmpty) {
      _searcher.value?.resetTextSearch();
      return;
    }
    if (!_searchJumpRecorded) {
      _searchJumpRecorded = true;
      _jump((_) async {}); // remembers the reading place for Back
    }
    _runSearch(goToFirstMatch: true);
  }

  /// Search's previous and next. With no match picked yet (the search was
  /// run again without moving the view), they start from the page being
  /// read rather than the document's first match.
  void _stepMatch({required bool forward}) {
    final searcher = _searcher.value;
    if (searcher == null) return;
    if (searcher.currentIndex != null) {
      forward ? searcher.goToNextMatch() : searcher.goToPrevMatch();
      return;
    }
    final index = matchFrom(
      [for (final match in searcher.matches) match.pageNumber],
      ref.read(readerProvider(widget.document)).pageNumber,
      forward: forward,
    );
    if (index != null) searcher.goToMatchOfIndex(index);
  }

  void _runSearch({required bool goToFirstMatch}) {
    _searcher.value?.startTextSearch(
      _query,
      caseInsensitive: true,
      goToFirstMatch: goToFirstMatch,
      // The search bar already waits for typing to stop.
      searchImmediately: true,
      // From where the reader is, wrapping round to the start.
      startPageNumber: ref.read(readerProvider(widget.document)).pageNumber,
      maxResults: maxSearchResults,
    );
  }

  /// Draws the search highlights on each page (yellow; the current match
  /// orange). The viewer calls this; the searcher may be replaced.
  void _paintSearchMatches(Canvas canvas, Rect pageRect, PdfPage page) =>
      _searcher.value?.pageTextMatchPaintCallback(canvas, pageRect, page);

  Future<void> _showThumbnails() async {
    final page = await showThumbnails(
      context,
      document: widget.document.pdf.document,
      currentPage: ref.read(readerProvider(widget.document)).pageNumber,
    );
    if (page != null) await _jump((c) => c.goToPage(pageNumber: page));
  }

  Future<void> _showInfo() async {
    final info = await DocumentInfo.of(widget.document);
    if (mounted) await showDocumentInfoSheet(context, info);
  }

  Future<void> _showContents() async {
    final outline = _outline ??= widget.document.pdf.document.loadOutline();
    final hash = widget.document.hash;
    // Without a table of contents, open on the first tab with something in
    // it: the bookmarks, then the annotations.
    final hasOutline = await outline.then(
      (nodes) => nodes.isNotEmpty,
      onError: (_) => false,
    );
    final hasBookmarks = (await ref.read(bookmarksProvider(hash).future))
        .isNotEmpty;
    final hasAnnotations =
        _textMarks.isNotEmpty || _notes.isNotEmpty || _ink.isNotEmpty;
    if (!mounted) return;
    final choice = await showContentsSheet(
      context,
      document: widget.document,
      outline: outline,
      opened: _openedSections,
      currentPage: ref.read(readerProvider(widget.document)).pageNumber,
      initialTab: hasOutline
          ? ContentsTab.contents
          : hasBookmarks
          ? ContentsTab.bookmarks
          : hasAnnotations
          ? ContentsTab.annotations
          : ContentsTab.contents,
    );
    if (!mounted) return;
    switch (choice) {
      case GoToDest(:final dest):
        await _jump((c) => c.goToDest(dest));
      case GoToBookmark(:final page):
        await _jump((c) => c.goToPage(pageNumber: page));
      case ShowPages():
        await _showThumbnails();
      case GoToAnnotation(:final entry):
        await _showAnnotation(entry);
      case ExportAnnotations(:final format, :final entries):
        await _exportAnnotations(format, entries);
      case null:
        break;
    }
  }

  Future<void> _showAnnotation(AnnotationEntry entry) async {
    await _jump((c) => _showArea(c, entry.page, entry.area));
    // Marked text is selected too, so it stands out and its tools are at
    // hand (with TalkBack, the way to reach them). A drawing in the list is
    // many strokes, so it isn't.
    if (mounted && textMarkKinds.contains(entry.kind)) _select(entry.id);
  }

  /// Shows [area] (PDF coordinates) of [page] in the middle of the screen,
  /// at the zoom the reader has. One page at a time turns to the page first,
  /// and moves on only if the area is still out of view or under a bar.
  /// (pdfrx's goToPage would zoom out to the whole page, and its
  /// ensureVisible counts the space under the bars as in view.)
  Future<void> _showArea(
    PdfViewerController controller,
    int page,
    PdfRect area,
  ) async {
    final paged =
        ref.read(readerProvider(widget.document)).mode == ScrollMode.paged;
    if (paged) await controller.goToPage(pageNumber: page);
    if (!mounted || !controller.isReady) return;
    final target = controller.calcRectForRectInsidePage(
      pageNumber: page,
      rect: area,
    );
    if (paged && _clearView(controller).containsRect(target)) return;
    await controller.goTo(controller.calcMatrixFor(target.center));
  }

  /// The part of the document on screen that no bar covers.
  Rect _clearView(PdfViewerController controller) {
    final bars = ReaderInsets.of(context);
    final zoom = controller.currentZoom;
    final visible = controller.visibleRect;
    return Rect.fromLTRB(
      visible.left,
      visible.top + bars.top / zoom,
      visible.right,
      visible.bottom - bars.bottom / zoom,
    );
  }

  /// Search's previous and next: a match already in clear view stays where
  /// it is; any other is brought to the middle of the screen. (pdfrx's own
  /// scrolls only until the match touches the edge, under a bar.)
  Future<void> _showMatch(
    PdfViewerController controller,
    PdfPageTextRange match,
  ) async {
    if (!mounted) return;
    final target = controller.calcRectForRectInsidePage(
      pageNumber: match.pageNumber,
      rect: match.bounds,
    );
    if (_clearView(controller).containsRect(target)) return;
    await _showArea(controller, match.pageNumber, match.bounds);
  }

  void _onLinkTap(PdfLink link) {
    final dest = link.dest;
    final url = link.url;
    if (dest != null) {
      _jump((c) => _showDest(c, dest));
    } else if (url != null) {
      _openWebLink(url);
    }
  }

  /// Web links leave the app, so ask first (PLAN.md, Phase 3).
  Future<void> _openWebLink(Uri url) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    void cannotOpen() => messenger.showSnackBar(
      SnackBar(
        content: Text(
          onWindows ? l10n.linkCannotOpenWindows : l10n.linkCannotOpen,
        ),
      ),
    );

    if (!isOpenableLink(url)) return cannotOpen();
    final open = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.openLinkTitle),
        content: Text(l10n.openLinkBody(url.toString())),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.openLinkOpen),
          ),
        ],
      ),
    );
    if (open != true) return;
    try {
      if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
        cannotOpen();
      }
    } on PlatformException {
      cannotOpen();
    }
  }
}
