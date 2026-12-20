import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:pdfrx/pdfrx.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../app/action_message.dart';
import '../../app/theme/tokens.dart';
import '../../core/storage/database.dart';
import '../../core/storage/tables.dart';
import '../../core/util/logger.dart';
import '../../l10n/app_localizations.dart';
import '../../core/pdf/pdf_service.dart';
import '../../core/saving/document_saver.dart';
import '../annotations/annotated_copy.dart';
import '../annotations/annotation_geometry.dart';
import '../annotations/annotation_history.dart';
import '../annotations/annotation_list.dart';
import '../annotations/annotations_exporter.dart';
import '../annotations/annotations_panel.dart';
import '../annotations/annotations_repository.dart';
import '../annotations/ink.dart';
import '../annotations/ink_input.dart';
import '../annotations/note_editor.dart';
import '../annotations/notes.dart';
import '../annotations/pen.dart';
import '../annotations/selection.dart';
import '../annotations/text_marks.dart';
import '../bookmarks/bookmarks_controller.dart';
import '../combine/combine_screen.dart';
import '../earlier_versions/earlier_versions_screen.dart';
import '../library/library_repository.dart';
import '../library/thumbnail_cache.dart';
import '../ocr/ocr_job.dart';
import '../ocr/ocr_progress_card.dart';
import '../ocr/ocr_repository.dart';
import '../ocr/recognised_page.dart';
import '../ocr/recognised_text_page.dart';
import '../ocr/searchable_copy.dart';
import '../opening/open_document.dart';
import '../opening/open_document_screen.dart';
import '../organise/organise_pages_screen.dart';
import '../outline/outline_sheet.dart';
import '../search/reader_search_bar.dart';
import '../search/search_status.dart';
import '../settings/keep_screen_on_provider.dart';
import '../settings/reading_defaults_provider.dart';
import '../sign/draw_signature_screen.dart';
import '../sign/pick_stamp_sheet.dart';
import '../sign/signature_store.dart';
import '../sign/signed_copy.dart';
import '../sign/signed_sheet.dart';
import '../sign/signing.dart';
import '../sign/signing_bars.dart';
import '../sign/signing_layer.dart';
import '../sign/stamps.dart';
import '../split/extract_pages_screen.dart';
import '../thumbnails/thumbnails_screen.dart';
import 'document_info_sheet.dart';
import 'document_printer.dart';
import 'draw_tools.dart';
import 'go_to_page_dialog.dart';
import 'page_export.dart';
import 'page_layouts.dart';
import 'page_rail.dart';
import 'reader_bars.dart';
import 'reader_controller.dart';
import 'reader_menu.dart';
import 'reader_viewer.dart';

/// The reader. Its parts are separate widgets so that a page change only
/// rebuilds the page counter, never the `PdfViewer` (PLAN.md, rule 5).
class ReaderScreen extends ConsumerStatefulWidget {
  const ReaderScreen({
    super.key,
    required this.document,
    this.startWith = ReaderStart.read,
  });

  final OpenedDocument document;

  /// A tool to open once the first page is on screen (Tools on Home).
  final ReaderStart startWith;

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
  late final List<PdfPage> _originalPages;

  /// Scanned pages whose text has been recognised, as pages that have its text
  /// (`RecognisedTextPage`), by page number. Made once each, so that
  /// putting them in doesn't change the other pages.
  final _textPages = <int, PdfPage>{};

  /// Pages already looked up, with or without text.
  final _recognisedPages = <int>{};

  /// One lookup at a time; another is made afterwards if asked for.
  Future<void>? _textLoad;
  bool _textLoadAgain = false;

  /// Page [page] as the reader shows it: with its recognised text, if any,
  /// turned by the view rotation's [turns].
  PdfPage _pageAt(int page, int turns) =>
      (_textPages[page] ?? _originalPages[page - 1]).rotatedBy(
        PdfPageRotation.values[turns],
      );

  /// Gives the pages recognised since the last time their text.
  void _loadRecognisedText() {
    if (_textLoad != null) {
      _textLoadAgain = true;
      return;
    }
    _textLoad = () async {
      do {
        _textLoadAgain = false;
        final List<RecognisedPage> pages;
        try {
          pages = await ref
              .read(ocrRepositoryProvider)
              .pagesExcept(widget.document.hash, _recognisedPages);
        } on Object catch (e, stack) {
          _logger.error(e, stack, context: 'recognised text');
          break;
        }
        if (!mounted) return;
        final added = <int>[];
        for (final recognised in pages) {
          _recognisedPages.add(recognised.page);
          if (recognised.lines.isEmpty) continue;
          if (recognised.page > _originalPages.length) continue;
          final page = _originalPages[recognised.page - 1];
          _textPages[recognised.page] = RecognisedTextPage(page, recognised);
          added.add(recognised.page);
        }
        if (added.isNotEmpty) {
          final document = widget.document.pdf.document;
          final turns = ref.read(readerProvider(widget.document)).rotationTurns;
          final shown = List.of(document.pages);
          for (final page in added) {
            shown[page - 1] = _pageAt(page, turns);
          }
          // Changed pages make pdfrx run a search again, jumping to its
          // first match. Run it again here instead, without moving the view.
          final searching = _query.isNotEmpty && _searcher.value != null;
          if (searching) _searcher.value!.resetTextSearch();
          document.pages = shown;
          if (searching) _runSearch(goToFirstMatch: false);
        }
      } while (_textLoadAgain && mounted);
    }().whenComplete(() => _textLoad = null);
  }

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

  /// Strokes the eraser has touched, hidden until the sweep ends and while
  /// they're deleted.
  final _erasing = <int>{};

  /// The strokes touched by the eraser sweep under way; deleted, as one
  /// change, only when the finger lifts.
  final _sweep = <int>{};

  /// The drawing hint shows until the first touch.
  final _drawHint = ValueNotifier<bool>(false);

  /// Read once, in initState: a change can finish after the reader has
  /// closed, when `ref` can no longer be used.
  late final AnnotationsRepository _annotations;

  /// Every change to the annotations goes through here, so it can be undone
  /// while the document is open.
  late final AnnotationHistory _history;

  /// The "… deleted" message with Undo, while it may still be showing; the
  /// reader takes it away when it closes.
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason>? _undoMessage;

  /// Set again whenever the dependencies change (leaving the app and coming
  /// back does that), so not `final`.
  late ScaffoldMessengerState _messenger;

  /// The selection outline's colour, from the theme (read in build: the
  /// painter has no context).
  Color _selectionColour = const Color(0xFF1E6FD9);

  /// Starting a search is one jump: Back returns to where reading was.
  bool _searchJumpRecorded = false;

  /// Recognises the text of scanned pages (`ocr_job.dart`).
  late final OcrJob _ocrJob;

  /// Told when the pages move on screen, for the frame round a signature.
  final _view = _ViewMoves();

  @override
  void initState() {
    super.initState();
    // Before anything swaps pages in (view rotation, recognised text).
    _originalPages = List.of(widget.document.pdf.document.pages);
    if (ref.read(keepScreenOnProvider)) WakelockPlus.enable();
    _zoomToRestore = widget.document.position.zoomRatio;
    // Keeps the reader state alive for this screen and saves the position a
    // second after the page or mode stops changing.
    ref.listenManual(readerProvider(widget.document), (_, state) {
      _latest = state;
      _scheduleSave();
    }, fireImmediately: true);
    _readerNotifier = ref.read(readerProvider(widget.document).notifier);
    _annotations = ref.read(annotationsRepositoryProvider);
    _history = AnnotationHistory(_annotations);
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
      // The selected one was deleted or undone.
      final selected = ref.read(readerProvider(widget.document)).selected;
      if (selected != null && !ids.contains(selected)) _reader.select(null);
      // A viewer that isn't ready yet draws them when it first paints.
      final viewer = _viewerController.value;
      if (viewer != null && viewer.isReady) viewer.invalidate();
    }, fireImmediately: true);
    _viewerController.addListener(_onViewerChanged);
    // Recognising text (from the ⋮ menu): kept going while the reader is
    // open, and its result told when it finishes.
    ref.listenManual(ocrJobProvider(widget.document), (_, progress) {
      if (progress is! OcrDone) return;
      _messenger.showSnackBar(
        SnackBar(
          content: Text(
            ocrResultMessage(AppLocalizations.of(context), progress),
          ),
        ),
      );
      _ocrJob.acknowledge();
    });
    _ocrJob = ref.read(ocrJobProvider(widget.document).notifier);
    // Signatures being placed: kept while the reader is open, and painted on
    // the pages whenever one is added, moved or removed.
    ref.listenManual(signingProvider(widget.document), (_, _) => _repaint());
    // Recognised text: scanned pages are given it as soon as they're read,
    // now or by the job, so text can be selected, copied and searched there.
    ref.listenManual(
      recognisedPageCountProvider(widget.document.hash),
      (_, _) => _loadRecognisedText(),
      fireImmediately: true,
    );
    // After the first page is on screen, so it never delays reading.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _makeThumbnail();
      if (mounted) _start(widget.startWith);
    });
  }

  /// Opens the tool the reader was asked to start with, if any.
  void _start(ReaderStart start) => switch (start) {
    ReaderStart.read => null,
    ReaderStart.organise => _organise(),
    ReaderStart.extract => _extract(),
    ReaderStart.print => _print(),
    ReaderStart.recogniseText => _recogniseText(),
  };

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
  void didChangeDependencies() {
    super.didChangeDependencies();
    _messenger = ScaffoldMessenger.of(context);
  }

  @override
  void dispose() {
    // The Undo on a "… deleted" message would act on a reader that's gone.
    // Taken away after this frame: the messenger can't change while the
    // reader is being taken down.
    if (_undoMessage != null) {
      final messenger = _messenger;
      WidgetsBinding.instance.addPostFrameCallback(
        // Not if the whole app is going (the messenger goes with it).
        (_) {
          if (messenger.mounted) messenger.hideCurrentSnackBar();
        },
      );
    }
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
    _view.dispose();
    _history.dispose();
    // Before the document goes: the page being read is dropped.
    _ocrJob.cancel();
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

  /// The viewer controller the current searcher was made for.
  PdfViewerController? _searcherFor;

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

  SigningController get _signing =>
      ref.read(signingProvider(widget.document).notifier);

  /// Sign (⋮ menu): a signature already saved or today's date from a list,
  /// or a new one drawn when there's none, then a tap puts it on the page.
  Future<void> _sign() async {
    final l10n = AppLocalizations.of(context);
    final document = widget.document;
    if (!document.pdf.allowsChanging) {
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(l10n.signForbiddenTitle),
          content: Text(l10n.signForbiddenBody),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(l10n.dialogOk),
            ),
          ],
        ),
      );
      return;
    }
    final saved = ref.read(savedSignaturesProvider.future);
    var certified = false;
    try {
      certified = await ref
          .read(pdfServiceProvider)
          .hasDigitalSignature(document.path, password: document.password);
    } on Object catch (e, stack) {
      // Only the warning is lost; saving says if the file can't be read.
      _logger.error(e, stack, context: 'look for a digital signature');
    }
    if (!mounted) return;
    if (certified) {
      final go = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(l10n.signCertificateTitle),
          content: Text(l10n.signCertificateBody),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(l10n.cancel),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(l10n.signCertificateGo),
            ),
          ],
        ),
      );
      if (go != true || !mounted) return;
    }
    final none = (await saved).isEmpty;
    if (!mounted) return;
    final drawn = ref.read(signingProvider(document)).unsaved;
    await (none && drawn.isEmpty ? _drawSignature() : _pickStamp());
  }

  /// The list of signatures. Closing it without choosing changes nothing.
  Future<void> _pickStamp() async {
    final choice = await showPickStampSheet(context, document: widget.document);
    if (choice == null || !mounted) return;
    final stamp = choice.stamp;
    stamp == null ? await _drawSignature() : _hold(stamp);
  }

  Future<void> _drawSignature() async {
    final l10n = AppLocalizations.of(context);
    final drawn = await Navigator.of(context).push<DrawnSignature>(
      MaterialPageRoute(builder: (_) => const DrawSignatureScreen()),
    );
    if (drawn == null || !mounted) return;
    final signature = drawn.signature;
    var kept = false;
    if (drawn.keep) {
      try {
        await ref.read(savedSignaturesProvider.notifier).add(signature);
        kept = true;
      } on Object catch (e, stack) {
        _logger.error(e, stack, context: 'keep signature');
        _messenger.showSnackBar(SnackBar(content: Text(l10n.signKeepFailed)));
      }
      if (!mounted) return;
    }
    if (!kept) _signing.remember(signature);
    _hold(SignatureStamp(signature));
  }

  /// Waits for the tap that places [stamp]. With TalkBack, tapping a spot on
  /// the page is hard, so it goes in the middle of the page being read and
  /// is moved from there with TalkBack's actions.
  void _hold(Stamp stamp) {
    _reader.clearForSigning();
    _signing.hold(stamp);
    if (!MediaQuery.accessibleNavigationOf(context)) return;
    final number = ref.read(readerProvider(widget.document)).pageNumber;
    final size = _shownSize(number);
    _signing.place(number, size, size.center(Offset.zero));
  }

  /// Page [number]'s size in points, turned as it's shown.
  Size _shownSize(int number) {
    final page = widget.document.pdf.document.pages[number - 1];
    return Size(page.width, page.height);
  }

  /// A tap while signing: places what's held, or selects the signature
  /// there. [hit] is null between pages.
  void _onSigningTap(PdfPageHitTestResult? hit) {
    final state = ref.read(signingProvider(widget.document));
    if (state.saving) return;
    if (hit == null) {
      if (state.holding == null) _signing.select(null);
      return;
    }
    final number = hit.page.pageNumber;
    final at = hit.offset.toOffset(page: hit.page);
    if (state.holding != null) {
      _signing.place(number, _shownSize(number), at);
      return;
    }
    // The last one put there lies on top. A little slack: a date is low.
    final slack = _shownSize(number).shortestSide * 0.02;
    final index = state.placed.lastIndexWhere(
      (one) => one.page == number && one.rect.inflate(slack).contains(at),
    );
    _signing.select(index < 0 ? null : index);
  }

  /// Where a placed signature is on screen, in the signing layer.
  Rect? _stampOnScreen(PlacedStamp placed) {
    final controller = _viewerController.value;
    if (controller == null || !controller.isReady) return null;
    final layouts = controller.layout.pageLayouts;
    if (placed.page > layouts.length) return null;
    final page = layouts[placed.page - 1];
    final scale = page.width / _shownSize(placed.page).width;
    return Rect.fromPoints(
      controller.documentToLocal(page.topLeft + placed.rect.topLeft * scale),
      controller.documentToLocal(
        page.topLeft + placed.rect.bottomRight * scale,
      ),
    );
  }

  /// Takes one off. After the last one, the list is offered again.
  void _removeStamp(int index) {
    _signing.remove(index);
    if (ref.read(signingProvider(widget.document)).active) return;
    _pickStamp();
  }

  /// Back while signing: first lets go of what's held, then leaves.
  void _backFromSigning() {
    final state = ref.read(signingProvider(widget.document));
    if (state.saving) return;
    if (state.holding != null) return _signing.letGo();
    _leaveSigning();
  }

  /// Back to reading, asking first if something placed would be lost.
  Future<void> _leaveSigning() async {
    final state = ref.read(signingProvider(widget.document));
    if (state.saving) return;
    if (state.placed.isEmpty) return _signing.stop();
    final l10n = AppLocalizations.of(context);
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.signLeaveTitle),
        content: Text(l10n.signLeaveBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.signLeaveStop),
          ),
        ],
      ),
    );
    if (leave == true && mounted) _signing.stop();
  }

  /// Saves the signed copy and says where it is. If that fails, what was
  /// placed stays, so it can be tried again.
  Future<void> _saveSigned() async {
    final document = widget.document;
    final placed = ref.read(signingProvider(document)).placed;
    if (placed.isEmpty || ref.read(signingProvider(document)).saving) return;
    final l10n = AppLocalizations.of(context);
    final messenger = _messenger;
    final saver = ref.read(documentSaverProvider);
    final pdf = ref.read(pdfServiceProvider);
    _signing.setSaving(true);
    String? path;
    String? failed;
    try {
      // The copy takes the reading position along.
      await _flushPosition();
      path = await saveSignedCopy(
        saver: saver,
        pdf: pdf,
        document: document,
        stamps: pdfStampsOf(
          placed,
          (page) => document.pdf.document.pages[page - 1],
        ),
      );
    } on ChangingNotAllowed {
      failed = l10n.signForbiddenBody;
    } catch (e, stack) {
      _logger.error(e, stack, context: 'signed copy');
      failed = e is SaveFailed && e.failure == SaveFailure.noSpace
          ? l10n.saveFailedNoSpace
          : l10n.signFailed;
    }
    if (!mounted) return;
    final saved = path;
    if (saved == null) {
      _signing.setSaving(false);
      messenger.showSnackBar(SnackBar(content: Text(failed!)));
      return;
    }
    _signing.stop();
    final name = p.basename(saved);
    final open = await showSignedSheet(
      context,
      document: document,
      name: name,
      placed: placed,
      onShare: () async {
        try {
          await sharePdf(path: saved, displayName: name);
        } on Object catch (e, stack) {
          _logger.error(e, stack, context: 'share signed copy');
          messenger.showSnackBar(SnackBar(content: Text(l10n.shareFailed)));
        }
      },
    );
    if (open && mounted) await _openSaved(OpenPath(saved));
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

  /// Undoes or redoes one change. Strokes put back may still be hidden as
  /// being erased, and strokes taken out may still be waiting to be saved:
  /// both are settled here, so the page shows what the database has.
  Future<void> _step(
    Future<AnnotationChange?> Function() step, {
    required bool undo,
  }) => _saveAnnotation(() async {
    final change = await step();
    if (change == null) return;
    final restored = undo ? change.before : change.after;
    final removed = {for (final a in undo ? change.after : change.before) a.id};
    _erasing.removeAll(restored.map((a) => a.id));
    _unsavedStrokes.removeWhere((s) => removed.contains(s.id));
    _repaint();
  });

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
            quarterTurns: ref
                .read(readerProvider(widget.document))
                .rotationTurns,
          );
    } on Object catch (e, stack) {
      _logger.error(e, stack, context: 'print');
      messenger.showSnackBar(SnackBar(content: Text(l10n.printFailed)));
    } finally {
      _printing = false;
    }
  }

  /// Organise pages. After saving over the file, the reader makes way for
  /// the saved file, opened afresh; after saving a copy, it offers to open
  /// the copy instead.
  /// Recognises the text on the pages that have none, in the background.
  void _recogniseText() => _quietly(_ocrJob.start());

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
        await _openSaved(row == null ? OpenPath(path) : OpenRecent(row));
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
    await _openSaved(row == null ? OpenPath(path) : OpenRecent(row));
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
  Future<void> _openSaved(OpenRequest request) =>
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => OpenDocumentScreen(
            request: request,
            password: widget.document.password,
          ),
        ),
      );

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
        if (mounted) _openSaved(OpenPath(path));
      },
    );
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
    if (!mounted) return;
    switch (choice) {
      case GoToDest(:final dest):
        await _jump((c) => c.goToDest(dest));
      case GoToBookmark(:final page):
        await _jump((c) => c.goToPage(pageNumber: page));
      case GoToAnnotation(:final entry):
        await _jump((c) => _showArea(c, entry.page, entry.area));
        // Marked text is selected too, so it stands out and its tools are
        // at hand (with TalkBack, the way to reach them). A drawing in the
        // list is many strokes, so it isn't.
        if (mounted && textMarkKinds.contains(entry.kind)) _select(entry.id);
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

  /// True while a copy is being written, so a second tap waits.
  bool _savingCopy = false;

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
    _selectionColour = Theme.of(context).colorScheme.primary;
    ref.listen(
      readerProvider(widget.document).select((s) => s.selected),
      (_, _) => _repaint(),
    );
    // Done (or Back) with a finger still on the page: what it was drawing
    // or erasing is dropped, as when a pinch starts.
    ref.listen(readerProvider(widget.document).select((s) => s.drawing), (
      _,
      drawing,
    ) {
      if (drawing) return;
      _liveStroke = null;
      _onEraseEnd(keep: false);
      _repaint();
    });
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
        for (var page = 1; page <= _originalPages.length; page++)
          _pageAt(page, turns),
      ],
    );
    return _BackStepsThroughJumps(
      document: widget.document,
      onBack: _goBack,
      onCloseSearch: _closeSearch,
      onCancelNote: () => _reader.setPlacingNote(false),
      onStopDrawing: () => _reader.setDrawing(false),
      onDeselect: () => _select(null),
      onLeaveSigning: _backFromSigning,
      child: Scaffold(
        body: Stack(
          children: [
            Positioned.fill(
              child: ReaderViewer(
                document: widget.document,
                documentRef: _documentRef,
                controllerSlot: _viewerController,
                onLinkTap: _onLinkTap,
                onViewChanged: () {
                  _scheduleSave();
                  _view.moved();
                },
                takeZoomToRestore: _takeZoomToRestore,
                paintSearchMatches: _paintSearchMatches,
                paintAnnotations: _paintAnnotations,
                onMarkText: _markText,
                buildPageOverlays: _buildPageOverlays,
                onPageTap: _onPageTap,
                isSigning: () =>
                    ref.read(signingProvider(widget.document)).active,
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
                    onEraseEnd: _onEraseEnd,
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
            Positioned.fill(
              child: SigningLayer(
                document: widget.document,
                view: _view,
                onScreen: _stampOnScreen,
                pageSize: _shownSize,
                insets: EdgeInsets.only(
                  top: ReaderInsets.of(context).top,
                  bottom: ReaderInsets.of(context).bottom,
                ),
                onRemove: _removeStamp,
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
              left: Tokens.space4,
              right: Tokens.space4,
              bottom: ReaderInsets.of(context).bottom + Tokens.space4,
              child: OcrProgressCard(document: widget.document),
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
                  onSave: _saveSigned,
                ),
                child: ReaderBottomBar(
                  document: widget.document,
                  onGoToPage: _goToPage,
                  onShowContents: _showContents,
                  onShowThumbnails: _showThumbnails,
                  onAddNote: _addNote,
                  onDraw: _draw,
                  history: _history,
                  onUndo: _undo,
                  onRedo: _redo,
                  selectionTools: (id) => SelectionTools(
                    documentHash: widget.document.hash,
                    id: id,
                    onColour: _recolour,
                    onComment: _comment,
                    onDelete: _deleteSelected,
                    onDone: () => _select(null),
                  ),
                ),
              ),
            ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: _UnlessSigning(
                document: widget.document,
                signing: SigningTopBar(
                  displayName: widget.document.displayName,
                  onClose: _leaveSigning,
                ),
                child: ReaderTopBar(
                  document: widget.document,
                  onOpenSearch: _openSearch,
                  history: _history,
                  menuActions: ReaderMenuActions(
                    onUndo: _undo,
                    onRedo: _redo,
                    onShowInfo: _showInfo,
                    onRecogniseText: _recogniseText,
                    onSign: _sign,
                    onOrganise: _organise,
                    onExtract: _extract,
                    onCombine: _combine,
                    onEarlierVersions: _earlierVersions,
                    onShare: _share,
                    onPrint: _print,
                    onSavePageImage: _savePageImage,
                    onSaveAnnotated: _saveAnnotatedCopy,
                    onSaveSearchable: _saveSearchableCopy,
                  ),
                  searchBar: ReaderSearchBar(
                    searcher: _searcher,
                    document: widget.document,
                    onRecogniseText: _recogniseText,
                    onQuery: _onSearchQuery,
                    onPrevious: () => _stepMatch(forward: false),
                    onNext: () => _stepMatch(forward: true),
                    onClose: _closeSearch,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Back first steps back from signing, puts the pen away, cancels placing a note, lets go of the
/// selection or closes search, then returns through jumps (to where the
/// reader was before each one), and only then leaves the reader.
class _BackStepsThroughJumps extends ConsumerWidget {
  const _BackStepsThroughJumps({
    required this.document,
    required this.onBack,
    required this.onCloseSearch,
    required this.onCancelNote,
    required this.onStopDrawing,
    required this.onDeselect,
    required this.onLeaveSigning,
    required this.child,
  });

  final OpenedDocument document;
  final VoidCallback onBack;
  final VoidCallback onCloseSearch;
  final VoidCallback onCancelNote;
  final VoidCallback onStopDrawing;
  final VoidCallback onDeselect;
  final VoidCallback onLeaveSigning;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = readerProvider(document);
    final depth = ref.watch(provider.select((s) => s.historyDepth));
    final searching = ref.watch(provider.select((s) => s.searchOpen));
    final placing = ref.watch(provider.select((s) => s.placingNote));
    final drawing = ref.watch(provider.select((s) => s.drawing));
    final selecting = ref.watch(provider.select((s) => s.selected != null));
    final signing = ref.watch(
      signingProvider(document).select((s) => s.active),
    );
    // [child] is the same widget each time, so this rebuild doesn't reach
    // the PdfViewer inside it.
    return PopScope(
      canPop:
          depth == 0 &&
          !searching &&
          !placing &&
          !drawing &&
          !selecting &&
          !signing,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (signing) {
          onLeaveSigning();
        } else if (drawing) {
          onStopDrawing();
        } else if (placing) {
          onCancelNote();
        } else if (selecting) {
          onDeselect();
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

/// Tells the signing layer that the pages moved.
class _ViewMoves extends ChangeNotifier {
  void moved() => notifyListeners();
}

/// One of the reader's bars, or [signing] in its place while signing.
class _UnlessSigning extends ConsumerWidget {
  const _UnlessSigning({
    required this.document,
    required this.signing,
    required this.child,
  });

  final OpenedDocument document;
  final Widget signing;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      ref.watch(signingProvider(document).select((s) => s.active))
      ? signing
      : child;
}

/// A stroke drawn but not yet back from the database.
class _UnsavedStroke {
  _UnsavedStroke(this.page, this.stroke);

  final int page;
  final InkStroke stroke;

  /// Its row, once saved; the database's next update replaces it.
  int? id;
}

/// What the reader does as soon as it opens: just show the document, or go
/// straight to one of its tools (Tools on Home).
enum ReaderStart { read, organise, extract, print, recogniseText }
