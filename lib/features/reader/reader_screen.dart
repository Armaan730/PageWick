import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../app/theme/page_colour.dart';
import '../../app/theme/tokens.dart';
import '../../core/storage/tables.dart';
import '../../core/util/logger.dart';
import '../../l10n/app_localizations.dart';
import '../../core/pdf/pdf_service.dart';
import '../annotations/annotation_geometry.dart';
import '../annotations/annotation_list.dart';
import '../annotations/annotations_exporter.dart';
import '../annotations/annotations_panel.dart';
import '../annotations/annotations_repository.dart';
import '../annotations/ink.dart';
import '../annotations/ink_input.dart';
import '../annotations/note_editor.dart';
import '../annotations/notes.dart';
import '../annotations/pen.dart';
import '../annotations/text_marks.dart';
import '../bookmarks/bookmarks_controller.dart';
import '../library/library_repository.dart';
import '../library/thumbnail_cache.dart';
import '../opening/open_document.dart';
import '../outline/outline_sheet.dart';
import '../search/reader_search_bar.dart';
import '../settings/keep_screen_on_provider.dart';
import '../settings/reading_defaults_provider.dart';
import '../thumbnails/thumbnails_screen.dart';
import 'document_info_sheet.dart';
import 'document_printer.dart';
import 'go_to_page_dialog.dart';
import 'page_export.dart';
import 'page_layouts.dart';
import 'page_rail.dart';
import 'reader_bars.dart';
import 'reader_controller.dart';
import 'reader_viewer.dart';

/// The reader. Its parts are separate widgets so that a page change only
/// rebuilds the page counter, never the `PdfViewer` (PLAN.md, rule 5).
class ReaderScreen extends ConsumerStatefulWidget {
  const ReaderScreen({super.key, required this.document});

  final OpenedDocument document;

  @override
  ConsumerState<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends ConsumerState<ReaderScreen> {
  // The document was opened by the pipeline; this screen owns it from now on
  // and disposes it, so the ref must not dispose it too.
  late final _documentRef = PdfDocumentRefDirect(
    widget.document.pdf.document,
    autoDispose: false,
  );

  /// The controller of the viewer currently on screen. A new viewer (and
  /// controller) is made when the mode or fit changes; see [_Viewer].
  final _viewerController = ValueNotifier<PdfViewerController?>(null);

  /// The pages as stored in the file. View rotation always starts from
  /// these, so rotating four times returns exactly to them.
  late final List<PdfPage> _originalPages = List.of(
    widget.document.pdf.document.pages,
  );

  /// Loaded the first time the contents are opened.
  Future<List<PdfOutlineNode>>? _outline;

  ReaderController get _reader =>
      ref.read(readerProvider(widget.document).notifier);

  // Captured up front: `ref` can't be used in dispose(), where the position
  // is saved one last time.
  late final LibraryRepository _library = ref.read(libraryRepositoryProvider);
  late final AppLogger _logger = ref.read(loggerProvider);
  late final ReaderController _readerNotifier;
  late ReaderState _latest;

  Timer? _saveTimer;
  late final AppLifecycleListener _lifecycle;

  /// The saved zoom, restored once by the first viewer.
  double? _zoomToRestore;

  /// Search runs on the viewer's controller, so a new viewer (after a mode,
  /// fit or rotation change) gets a new searcher; see [_onViewerChanged].
  final _searcher = ValueNotifier<PdfTextSearcher?>(null);
  String _query = '';

  /// The highlights, underlines and strikethroughs, by page.
  Map<int, List<TextMark>> _textMarks = const {};

  /// The sticky notes, by page.
  Map<int, List<NoteMark>> _notes = const {};

  /// The pen strokes, by page.
  Map<int, List<InkStroke>> _ink = const {};

  /// The stroke being drawn, and on which page.
  (int, InkStroke)? _liveStroke;

  /// Strokes drawn but not yet back from the database: still drawn, so they
  /// don't blink out while they're saved.
  final _unsavedStrokes = <_UnsavedStroke>[];

  /// Strokes the eraser has touched, hidden while they're deleted.
  final _erasing = <int>{};

  /// The drawing hint shows until the first touch.
  final _drawHint = ValueNotifier<bool>(false);

  /// Starting a search is one jump: Back returns to where reading was.
  bool _searchJumpRecorded = false;

  @override
  void initState() {
    super.initState();
    if (ref.read(keepScreenOnProvider)) WakelockPlus.enable();
    _zoomToRestore = widget.document.position.zoomRatio;
    // Keeps the reader state alive for this screen and saves the position a
    // second after the page or mode stops changing.
    ref.listenManual(readerProvider(widget.document), (_, state) {
      _latest = state;
      _scheduleSave();
    }, fireImmediately: true);
    _readerNotifier = ref.read(readerProvider(widget.document).notifier);
    // Going to the background may be the last chance before Android kills
    // the app, so save at once.
    _lifecycle = AppLifecycleListener(onHide: _saveNow);
    _quietly(_library.setReading(widget.document.hash));
    // Highlights and other marks, redrawn whenever they change.
    ref.listenManual(annotationsProvider(widget.document.hash), (_, next) {
      final annotations = next.value;
      if (annotations == null) return;
      _textMarks = textMarksByPage(annotations);
      _notes = notesByPage(annotations);
      _ink = inkByPage(annotations);
      // Saved strokes are now in [_ink]; erased ones are gone from it.
      final ids = {for (final a in annotations) a.id};
      _unsavedStrokes.removeWhere((s) => ids.contains(s.id));
      _erasing.retainAll(ids);
      // A viewer that isn't ready yet draws them when it first paints.
      final viewer = _viewerController.value;
      if (viewer != null && viewer.isReady) viewer.invalidate();
    }, fireImmediately: true);
    _viewerController.addListener(_onViewerChanged);
    // After the first page is on screen, so it never delays reading.
    WidgetsBinding.instance.addPostFrameCallback((_) => _makeThumbnail());
  }

  /// Saves a small picture of page 1 for the Recent list, once per document.
  void _makeThumbnail() {
    final cache = ref.read(thumbnailCacheProvider);
    final pdf = ref.read(pdfServiceProvider);
    final hash = widget.document.hash;
    _quietly(() async {
      if (!cache.has(hash)) {
        final png = await pdf.renderThumbnailPng(widget.document.pdf.document);
        if (png == null || !mounted) return;
        await cache.save(hash, png);
      }
      await _library.setThumbPath(hash, cache.fileFor(hash).path);
    }());
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _saveNow();
    // Leaving the reader on purpose: don't reopen this file on next start.
    _quietly(_library.clearReading());
    WakelockPlus.disable();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    _viewerController.removeListener(_onViewerChanged);
    _viewerController.dispose();
    _searcher.value?.dispose();
    _searcher.dispose();
    _drawHint.dispose();
    widget.document.pdf.document.dispose();
    super.dispose();
  }

  void _scheduleSave() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(seconds: 1), _saveNow);
  }

  void _saveNow() {
    _saveTimer?.cancel();
    _saveTimer = null;
    _quietly(
      _library.saveReadingPosition(
        widget.document.hash,
        page: _latest.pageNumber,
        zoomRatio: _readerNotifier.zoomRatio,
        mode: _latest.mode,
      ),
    );
  }

  /// Saving is best effort: a failure is logged, never shown.
  void _quietly(Future<void> work) => work.catchError(
    (Object e, StackTrace stack) => _logger.error(e, stack, context: 'reader'),
  );

  double? _takeZoomToRestore() {
    final zoom = _zoomToRestore;
    _zoomToRestore = null;
    return zoom;
  }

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
      await controller.goToPage(pageNumber: jump.pageNumber);
    }
  }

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

  void _onScrub(int page) => _viewerController.value?.goToPage(
    pageNumber: page,
    duration: Duration.zero,
  );

  void _onViewerChanged() {
    final controller = _viewerController.value;
    final old = _searcher.value;
    _searcher.value = controller == null ? null : PdfTextSearcher(controller);
    old?.dispose();
    // Keep an ongoing search going on the new viewer, without jumping.
    if (_query.isNotEmpty) _runSearch(goToFirstMatch: false);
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

  void _runSearch({required bool goToFirstMatch}) {
    if (!widget.document.pdf.hasTextLayer) return;
    _searcher.value?.startTextSearch(
      _query,
      caseInsensitive: true,
      goToFirstMatch: goToFirstMatch,
      // From where the reader is, wrapping round to the start.
      startPageNumber: ref.read(readerProvider(widget.document)).pageNumber,
      maxResults: maxSearchResults,
    );
  }

  /// Highlights and other text marks, then pen strokes on top.
  void _paintAnnotations(Canvas canvas, Rect pageRect, PdfPage page) {
    final number = page.pageNumber;
    final pageColour = ref.read(pageColourProvider);
    final marks = _textMarks[number];
    if (marks != null) {
      paintTextMarks(
        canvas,
        pageRect,
        page,
        marks,
        night: pageColour == PageColour.night,
      );
    }
    final live = _liveStroke;
    final strokes = [
      for (final stroke in _ink[number] ?? const <InkStroke>[])
        if (!_erasing.contains(stroke.id)) stroke,
      for (final unsaved in _unsavedStrokes)
        if (unsaved.page == number) unsaved.stroke,
      if (live != null && live.$1 == number) live.$2,
    ];
    if (strokes.isEmpty) return;
    paintInk(canvas, pageRect, page, strokes, pageColour: pageColour);
  }

  void _repaint() {
    final viewer = _viewerController.value;
    if (viewer != null && viewer.isReady) viewer.invalidate();
  }

  /// Takes out the pen.
  void _draw() {
    _drawHint.value = true;
    _reader.setDrawing(true);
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
      unsaved.id = await ref
          .read(annotationsRepositoryProvider)
          .addInk(
            widget.document.hash,
            page: page,
            width: stroke.width,
            points: simplifyStroke(stroke.points, 0.25),
            color: stroke.color.toARGB32(),
            at: DateTime.now(),
          );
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

  /// Deletes every stroke the eraser touches.
  void _onErase(int page, PdfPoint point, double radius) {
    final touched = [
      for (final stroke in _ink[page] ?? const <InkStroke>[])
        if (stroke.id != null &&
            !_erasing.contains(stroke.id) &&
            strokeTouches(stroke, point, radius))
          stroke.id!,
    ];
    if (touched.isEmpty) return;
    _erasing.addAll(touched);
    _repaint();
    _saveAnnotation(
      () => ref.read(annotationsRepositoryProvider).deleteAll(touched),
    );
  }

  /// Saves the selected text as a highlight, underline or strikethrough,
  /// one row per page it covers.
  Future<void> _markText(
    PdfTextSelectionDelegate selection,
    AnnotationKind kind,
  ) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final ranges = await selection.getSelectedTextRanges();
      // The text is kept for the annotations list, which shows and exports
      // it, so only when the PDF allows copying.
      final keepText = selection.isCopyAllowed;
      final pieces = [
        for (final range in ranges)
          MarkedText(
            page: range.pageNumber,
            lines: mergeLineRects(
              range.enumerateFragmentBoundingRects().map((f) => f.bounds),
            ),
            quote: keepText ? range.text : null,
          ),
      ];
      await selection.clearTextSelection();
      await ref
          .read(annotationsRepositoryProvider)
          .addTextMark(
            widget.document.hash,
            kind: kind,
            color: defaultMarkColor(kind).toARGB32(),
            pieces: pieces,
            at: DateTime.now(),
          );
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

  /// A tap on a page while placing a note puts it there.
  bool _onPageTap(Offset documentPosition, PdfViewerController controller) {
    if (!ref.read(readerProvider(widget.document)).placingNote) return false;
    final hit = controller.getPdfPageHitTestResult(
      documentPosition,
      useDocumentLayoutCoordinates: true,
    );
    // Between pages: keep waiting for a tap on one.
    if (hit == null) return true;
    _reader.setPlacingNote(false);
    _newNote(hit.page.pageNumber, hit.offset);
    return true;
  }

  Future<void> _newNote(int page, PdfPoint point) async {
    final edit = await showNoteEditor(context);
    if (edit is! NoteSaved) return;
    await _saveAnnotation(
      () => ref
          .read(annotationsRepositoryProvider)
          .addNote(
            widget.document.hash,
            page: page,
            point: point,
            text: edit.text,
            color: defaultNoteColor.toARGB32(),
            at: DateTime.now(),
          ),
    );
  }

  Future<void> _openNote(NoteMark note) async {
    final edit = await showNoteEditor(context, text: note.text);
    final annotations = ref.read(annotationsRepositoryProvider);
    switch (edit) {
      case NoteSaved(:final text):
        await _saveAnnotation(
          () => annotations.setNote(note.id, text, at: DateTime.now()),
        );
      case NoteDeleted():
        await _saveAnnotation(() => annotations.delete(note.id));
      case null:
        break;
    }
  }

  /// Runs a change to the annotations, saying so if it fails.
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

  /// True while a print copy is being written, so a second tap waits.
  bool _printing = false;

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
    try {
      await ref
          .read(documentPrinterProvider)
          .print(
            widget.document,
            rotated:
                ref.read(readerProvider(widget.document)).rotationTurns != 0,
          );
    } on Object catch (e, stack) {
      _logger.error(e, stack, context: 'print');
      messenger.showSnackBar(SnackBar(content: Text(l10n.printFailed)));
    } finally {
      _printing = false;
    }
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
      outline: outline,
      documentHash: hash,
      initialTab: hasOutline
          ? ContentsTab.contents
          : hasBookmarks
          ? ContentsTab.bookmarks
          : hasAnnotations
          ? ContentsTab.annotations
          : ContentsTab.contents,
    );
    switch (choice) {
      case GoToDest(:final dest):
        await _jump((c) => c.goToDest(dest));
      case GoToBookmark(:final page):
        await _jump((c) => c.goToPage(pageNumber: page));
      case GoToAnnotation(:final page, :final area):
        await _jump((c) => _showArea(c, page, area));
      case ExportAnnotations(:final format, :final entries):
        await _exportAnnotations(format, entries);
      case null:
        break;
    }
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
    final bars = ReaderInsets.of(context);
    final zoom = controller.currentZoom;
    final visible = controller.visibleRect;
    final clear = Rect.fromLTRB(
      visible.left,
      visible.top + bars.top / zoom,
      visible.right,
      visible.bottom - bars.bottom / zoom,
    );
    if (paged && clear.containsRect(target)) return;
    await controller.goTo(controller.calcMatrixFor(target.center));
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
    }
  }

  void _onLinkTap(PdfLink link) {
    final dest = link.dest;
    final url = link.url;
    if (dest != null) {
      _jump((c) => c.goToDest(dest));
    } else if (url != null) {
      _openWebLink(url);
    }
  }

  /// Web links leave the app, so ask first (PLAN.md, Phase 3).
  Future<void> _openWebLink(Uri url) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    void cannotOpen() =>
        messenger.showSnackBar(SnackBar(content: Text(l10n.linkCannotOpen)));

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

  @override
  Widget build(BuildContext context) {
    // Full screen while the bars are hidden. `listen` reacts without
    // rebuilding this widget.
    ref.listen(
      readerProvider(widget.document).select((s) => s.barsVisible),
      (_, visible) => SystemChrome.setEnabledSystemUIMode(
        visible ? SystemUiMode.edgeToEdge : SystemUiMode.immersiveSticky,
      ),
    );
    // View-only rotation: swap in rotated copies of the original pages.
    // Nothing is written to the file.
    ref.listen(
      readerProvider(widget.document).select((s) => s.rotationTurns),
      (_, turns) => widget.document.pdf.document.pages = [
        for (final page in _originalPages)
          page.rotatedBy(PdfPageRotation.values[turns]),
      ],
    );
    return _BackStepsThroughJumps(
      document: widget.document,
      onBack: _goBack,
      onCloseSearch: _closeSearch,
      onCancelNote: () => _reader.setPlacingNote(false),
      onStopDrawing: () => _reader.setDrawing(false),
      child: Scaffold(
        body: Stack(
          children: [
            Positioned.fill(
              child: ReaderViewer(
                document: widget.document,
                documentRef: _documentRef,
                controllerSlot: _viewerController,
                onLinkTap: _onLinkTap,
                onViewChanged: _scheduleSave,
                takeZoomToRestore: _takeZoomToRestore,
                paintSearchMatches: _paintSearchMatches,
                paintAnnotations: _paintAnnotations,
                onMarkText: _markText,
                buildPageOverlays: _buildPageOverlays,
                onPageTap: _onPageTap,
              ),
            ),
            // While drawing, every touch on the pages comes here. Positioned
            // outside the Consumer: a bare SizedBox.shrink here would be the
            // Stack's only unpositioned child and shrink it to nothing.
            Positioned.fill(
              child: Consumer(
                builder: (context, ref, _) {
                  final drawing = ref.watch(
                    readerProvider(widget.document).select((s) => s.drawing),
                  );
                  if (!drawing) return const SizedBox.shrink();
                  return InkInputLayer(
                    controller: _viewerController,
                    pen: ref.watch(penProvider),
                    onDrawing: _onDrawing,
                    onDrawn: _onDrawn,
                    onErase: _onErase,
                    onTouch: () => _drawHint.value = false,
                  );
                },
              ),
            ),
            Positioned(
              top: ReaderInsets.of(context).top + Tokens.space2,
              bottom: ReaderInsets.of(context).bottom + Tokens.space2,
              right: 0,
              width: PageRail.width,
              child: ReaderRail(
                document: widget.document,
                onScrubStart: _onScrubStart,
                onScrub: _onScrub,
              ),
            ),
            Positioned(
              left: Tokens.space4,
              right: Tokens.space4,
              bottom: ReaderInsets.of(context).bottom + Tokens.space4,
              child: ReaderNoteHint(document: widget.document),
            ),
            Positioned(
              left: Tokens.space4,
              right: Tokens.space4,
              bottom: ReaderInsets.of(context).bottom + Tokens.space4,
              child: ReaderDrawHint(
                document: widget.document,
                untouched: _drawHint,
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: ReaderBottomBar(
                document: widget.document,
                onGoToPage: _goToPage,
                onShowContents: _showContents,
                onShowThumbnails: _showThumbnails,
                onAddNote: _addNote,
                onDraw: _draw,
              ),
            ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: ReaderTopBar(
                document: widget.document,
                onShowInfo: _showInfo,
                onShare: _share,
                onSavePageImage: _savePageImage,
                onPrint: _print,
                onOpenSearch: _openSearch,
                searchBar: ReaderSearchBar(
                  searcher: _searcher,
                  hasTextLayer: widget.document.pdf.hasTextLayer,
                  onQuery: _onSearchQuery,
                  onPrevious: () => _searcher.value?.goToPrevMatch(),
                  onNext: () => _searcher.value?.goToNextMatch(),
                  onClose: _closeSearch,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Back first puts the pen away, cancels placing a note or closes search, then returns through
/// jumps (to where the reader was before each one), and only then leaves the
/// reader.
class _BackStepsThroughJumps extends ConsumerWidget {
  const _BackStepsThroughJumps({
    required this.document,
    required this.onBack,
    required this.onCloseSearch,
    required this.onCancelNote,
    required this.onStopDrawing,
    required this.child,
  });

  final OpenedDocument document;
  final VoidCallback onBack;
  final VoidCallback onCloseSearch;
  final VoidCallback onCancelNote;
  final VoidCallback onStopDrawing;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = readerProvider(document);
    final depth = ref.watch(provider.select((s) => s.historyDepth));
    final searching = ref.watch(provider.select((s) => s.searchOpen));
    final placing = ref.watch(provider.select((s) => s.placingNote));
    final drawing = ref.watch(provider.select((s) => s.drawing));
    // [child] is the same widget each time, so this rebuild doesn't reach
    // the PdfViewer inside it.
    return PopScope(
      canPop: depth == 0 && !searching && !placing && !drawing,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (drawing) {
          onStopDrawing();
        } else if (placing) {
          onCancelNote();
        } else if (searching) {
          onCloseSearch();
        } else {
          onBack();
        }
      },
      child: child,
    );
  }
}

/// A stroke drawn but not yet back from the database.
class _UnsavedStroke {
  _UnsavedStroke(this.page, this.stroke);

  final int page;
  final InkStroke stroke;

  /// Its row, once saved; the database's next update replaces it.
  int? id;
}
