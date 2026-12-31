import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart' show kBackMouseButton;
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:pdfrx/pdfrx.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../app/action_message.dart';
import '../../app/own_screen.dart';
import '../../app/parts/floating_dock.dart' show DockHint;
import '../../app/theme/tokens.dart';
import '../../app/typing.dart';
import '../../core/storage/database.dart';
import '../../core/storage/tables.dart';
import '../../core/util/logger.dart';
import '../../l10n/app_localizations.dart';
import '../../core/pdf/pdf_service.dart';
import '../../core/platform/on_windows.dart';
import '../../core/platform/print_job.dart';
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
import '../compress/compress_screen.dart';
import '../earlier_versions/earlier_versions_screen.dart';
import '../forms/field_looks.dart';
import '../forms/filled_copy.dart';
import '../forms/form_bars.dart';
import '../forms/form_filling.dart';
import '../forms/form_overlays.dart';
import '../forms/type_on_page_bar.dart';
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
import '../sign/signature.dart';
import '../sign/signature_store.dart';
import '../sign/signed_copy.dart';
import '../sign/signed_sheet.dart';
import '../sign/signing.dart';
import '../sign/signing_bars.dart';
import '../sign/signing_layer.dart';
import '../sign/stamps.dart';
import '../split/extract_pages_screen.dart';
import '../tabs/pdf_tabs.dart';
import '../tabs/tabs_window.dart' show pdfTabOf;
import '../thumbnails/thumbnails_screen.dart';
import 'document_info_sheet.dart';
import 'document_printer.dart';
import 'floating_bars.dart';
import 'draw_tools.dart';
import 'go_to_page_dialog.dart';
import 'page_export.dart';
import 'page_layouts.dart';
import 'page_rail.dart';
import 'printing_dialog.dart';
import 'reader_bars.dart';
import 'reader_controller.dart';
import 'reader_menu.dart';
import 'reader_viewer.dart';
import 'windows_panels.dart' show WindowsFindPanel;
import 'windows_reader.dart';
import 'windows_scroll_bar.dart';
import 'windows_toolbar.dart' show WindowsReaderActions;

part 'reader_navigation.dart';
part 'reader_annotating.dart';
part 'reader_signing.dart';
part 'reader_file_commands.dart';
part 'reader_forms.dart';
part 'reader_windows.dart';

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
  late final _documentRef = ownDocumentRef(widget.document.pdf.document);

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

  /// The entries opened in Contents, open again the next time.
  final _openedSections = Set<PdfOutlineNode>.identity();

  ReaderController get _reader =>
      ref.read(readerProvider(widget.document).notifier);

  // Captured up front: `ref` can't be used in dispose(), where the position
  // is saved one last time.
  late final LibraryRepository _library = ref.read(libraryRepositoryProvider);
  late final AppLogger _logger;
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

  /// Whether the pen's colours and widths are open.
  final _penOptions = ValueNotifier<bool>(false);

  /// The page's zoom, and whether the pages are as wide as the window, for
  /// the Windows toolbar (`reader_windows.dart`).
  final _zoomPercent = ValueNotifier<int?>(null);
  final _fitsWidth = ValueNotifier<bool>(false);

  /// Find's box there.
  final _findFocus = FocusNode();

  /// The dock that reading, drawing, a tapped mark and a search share.
  final _dock = GlobalKey();

  /// Its tab on Windows, and what it does for it.
  late final PdfTab? _tab = pdfTabOf(context);
  late final _tabReader = TabReader(
    document: widget.document,
    start: _startFromTab,
    isUnsaved: _isUnsaved,
    mayLeave: _mayLeave,
  );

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

  /// The viewer controller the current searcher was made for
  /// (`reader_navigation.dart`).
  PdfViewerController? _searcherFor;

  /// True while a print copy is being written, so a second tap waits.
  bool _printing = false;

  /// True while a copy is being written, so a second tap waits.
  bool _savingCopy = false;

  /// Reading the PDF's form, started once the first page is on screen
  /// (`reader_forms.dart`).
  Future<void>? _formRead;

  /// *Fill in form* was tapped before the form was read, and is waiting.
  bool _fillInWaiting = false;

  /// The typing panel's size while a field is typed in, and the timer that
  /// brings the field into sight once the panel settles.
  Size _formPanel = Size.zero;
  Timer? _showFieldTimer;

  @override
  void initState() {
    super.initState();
    _logger = ref.read(loggerProvider);
    // Before anything swaps pages in (view rotation, recognised text).
    _originalPages = List.of(widget.document.pdf.document.pages);
    // On Windows it depends on the tab in front (`tabs_window.dart`).
    if (!onWindows && ref.read(keepScreenOnProvider)) WakelockPlus.enable();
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
    _tab?.reader = _tabReader;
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
    // Once the reader is on screen, so none of it delays opening. PDFium
    // draws the first page before it gets to these: the thumbnail has low
    // priority.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _makeThumbnail();
      if (!mounted) return;
      _formRead = _readForm();
      _start(widget.startWith);
    });
    // Filling in a form: the fields' boxes come and go with it.
    ref.listenManual(
      formFillingProvider(widget.document).select((s) => s.active),
      (_, _) => _repaint(),
    );
  }

  /// Opens the tool the reader was asked to start with, if any.
  void _start(ReaderStart start) => switch (start) {
    ReaderStart.read => null,
    ReaderStart.organise => _organise(),
    ReaderStart.extract => _extract(),
    ReaderStart.compress => _compress(),
    ReaderStart.recogniseText => _recogniseText(),
    ReaderStart.sign => _sign(),
    ReaderStart.fillIn => _fillIn(),
  };

  /// Saves a small picture of page 1 for the Recent list, once per document.
  void _makeThumbnail() {
    final cache = ref.read(thumbnailCacheProvider);
    final pdf = ref.read(pdfServiceProvider);
    final hash = widget.document.hash;
    _quietly(() async {
      if (!await cache.isSharp(hash)) {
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
    if (!onWindows) WakelockPlus.disable();
    if (_tab?.reader == _tabReader) _tab?.reader = null;
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    _viewerController.removeListener(_onViewerChanged);
    _viewerController.dispose();
    _searcher.value?.dispose();
    _searcher.dispose();
    _drawHint.dispose();
    _penOptions.dispose();
    _zoomPercent.dispose();
    _fitsWidth.dispose();
    _findFocus.dispose();
    _view.dispose();
    _history.dispose();
    _showFieldTimer?.cancel();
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
    if (onWindows) return _buildWindows(context);
    return _BackStepsThroughJumps(
      document: widget.document,
      onBack: _goBack,
      onCloseSearch: _closeSearch,
      onCancelNote: () => _reader.setPlacingNote(false),
      onStopDrawing: () => _reader.setDrawing(false),
      onDeselect: () => _select(null),
      onLeaveSigning: _backFromSigning,
      onLeaveForm: _backFromForm,
      child: Scaffold(
        body: Stack(
          children: [
            Positioned.fill(child: _viewer()),
            // While drawing, every touch on the pages comes here. Positioned
            // outside the Consumer: a bare SizedBox.shrink here would be the
            // Stack's only unpositioned child and shrink it to nothing.
            Positioned.fill(child: _inkLayer()),
            Positioned(
              top: ReaderInsets.of(context).top + Tokens.space2,
              bottom: ReaderInsets.of(context).bottom + Tokens.space2,
              right: 0,
              width: PageRail.width,
              child: _pageRail(),
            ),
            Positioned.fill(
              child: _signingLayer(
                EdgeInsets.only(
                  top: ReaderInsets.of(context).top,
                  bottom: ReaderInsets.of(context).bottom,
                ),
              ),
            ),
            Positioned(
              left: Tokens.space4,
              right: Tokens.space4,
              bottom: ReaderInsets.of(context).bottom + Tokens.space4,
              // Both can show at once: a note can be placed while pages are
              // being read.
              child: Column(
                mainAxisSize: MainAxisSize.min,
                spacing: Tokens.space2,
                children: [
                  OcrProgressCard(document: widget.document),
                  ReaderNoteHint(document: widget.document),
                ],
              ),
            ),
            // The pen's colours stand over the dock.
            Positioned(
              left: Tokens.space4,
              right: Tokens.space4,
              top: ReaderInsets.of(context).top,
              child: ReaderDrawHint(
                document: widget.document,
                untouched: _drawHint,
              ),
            ),
            Positioned(
              left: Tokens.space4,
              right: Tokens.space4,
              bottom: ReaderInsets.of(context).bottom + Tokens.space4,
              child: FormCard(document: widget.document, onFill: _fillIn),
            ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: _UnlessSigning(
                document: widget.document,
                signing: SigningTopBar(
                  document: widget.document,
                  title: AppLocalizations.of(context).signMenu,
                  closeTooltip: AppLocalizations.of(context).signStop,
                  onClose: _leaveSigning,
                ),
                typing: SigningTopBar(
                  document: widget.document,
                  title: AppLocalizations.of(context).formMenu,
                  closeTooltip: AppLocalizations.of(context).formStop,
                  onClose: _leaveSigning,
                ),
                filling: FormTopBar(
                  document: widget.document,
                  onClose: _leaveForm,
                ),
                child: ReaderTopBar(
                  document: widget.document,
                  onOpenSearch: _openSearch,
                  onCloseSearch: _closeSearch,
                  onCancelEdit: _cancelEdit,
                  history: _history,
                  menuActions: _menuActions,
                  searchBar: ReaderSearchBar(
                    document: widget.document,
                    onRecogniseText: _recogniseText,
                    onQuery: _onSearchQuery,
                  ),
                ),
              ),
            ),
            // After the top bar: on a phone on its side the typing panel stands
            // over that bar's fade.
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
                child: ReaderBottomBar(
                  dockKey: _dock,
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
                    dockKey: _dock,
                    documentHash: widget.document.hash,
                    id: id,
                    onColour: _recolour,
                    onComment: _comment,
                    onDelete: _deleteSelected,
                    onDone: () => _select(null),
                  ),
                  penOptions: _penOptions,
                  searchDock: SearchDock(
                    dockKey: _dock,
                    searcher: _searcher,
                    onPrevious: () => _stepMatch(forward: false),
                    onNext: () => _stepMatch(forward: true),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _viewer({
    bool Function(LogicalKeyboardKey key, {required bool onPages})? onKey,
  }) => ReaderViewer(
    document: widget.document,
    documentRef: _documentRef,
    controllerSlot: _viewerController,
    onLinkTap: _onLinkTap,
    onViewChanged: () {
      _scheduleSave();
      _view.moved();
      if (onWindows) _updateZoom();
    },
    takeZoomToRestore: _takeZoomToRestore,
    paintSearchMatches: _paintSearchMatches,
    paintAnnotations: _paintAnnotations,
    onMarkText: _markText,
    buildPageOverlays: _buildPageOverlays,
    onPageTap: _onPageTap,
    isSigning: () =>
        ref.read(signingProvider(widget.document)).active || _formState.active,
    onKey: onKey,
  );

  Widget _inkLayer() => Consumer(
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
        onTouch: () {
          _drawHint.value = false;
          _penOptions.value = false;
        },
      );
    },
  );

  Widget _pageRail() => ReaderRail(
    document: widget.document,
    onScrubStart: _onScrubStart,
    onScrub: _onScrub,
  );

  Widget _signingLayer(EdgeInsets insets) => SigningLayer(
    document: widget.document,
    view: _view,
    onScreen: _stampOnScreen,
    pageSize: _shownSize,
    insets: insets,
    onRemove: _removeStamp,
  );

  ReaderMenuActions get _menuActions => ReaderMenuActions(
    onUndo: _undo,
    onRedo: _redo,
    onShowInfo: _showInfo,
    onRecogniseText: _recogniseText,
    onFillIn: _fillIn,
    onSign: _sign,
    onOrganise: _organise,
    onExtract: _extract,
    onCombine: _combine,
    onEarlierVersions: _earlierVersions,
    onShare: _share,
    onCompress: _compress,
    onPrint: _print,
    onSavePageImage: _savePageImage,
    onSaveAnnotated: _saveAnnotatedCopy,
    onSaveSearchable: _saveSearchableCopy,
  );
}

/// Back first steps back from filling in a form or signing, puts the pen
/// away, cancels placing a note, lets go of the selection or closes search,
/// then returns through jumps (to where the reader was before each one),
/// and only then leaves the reader.
class _BackStepsThroughJumps extends ConsumerWidget {
  const _BackStepsThroughJumps({
    required this.document,
    required this.onBack,
    required this.onCloseSearch,
    required this.onCancelNote,
    required this.onStopDrawing,
    required this.onDeselect,
    required this.onLeaveSigning,
    required this.onLeaveForm,
    required this.child,
  });

  final OpenedDocument document;
  final VoidCallback onBack;
  final VoidCallback onCloseSearch;
  final VoidCallback onCancelNote;
  final VoidCallback onStopDrawing;
  final VoidCallback onDeselect;
  final VoidCallback onLeaveSigning;
  final VoidCallback onLeaveForm;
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
    final filling = ref.watch(
      formFillingProvider(document).select((s) => s.active),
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
          !signing &&
          !filling,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (filling) {
          onLeaveForm();
        } else if (signing) {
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

/// One of the reader's bars, or another in its place: [signing] while
/// signing, [typing] while typing on a form without fields, [filling] while
/// filling in a form's fields.
class _UnlessSigning extends ConsumerWidget {
  const _UnlessSigning({
    required this.document,
    required this.signing,
    required this.typing,
    required this.filling,
    required this.child,
  });

  final OpenedDocument document;
  final Widget signing;
  final Widget typing;
  final Widget filling;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(formFillingProvider(document).select((s) => s.active))) {
      return filling;
    }
    final (active, typed) = ref.watch(
      signingProvider(document).select((s) => (s.active, s.typing)),
    );
    if (!active) return child;
    return typed ? typing : signing;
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

/// What the reader does as soon as it opens: just show the document, or go
/// straight to one of its tools (Tools on Home).
enum ReaderStart {
  read,
  organise,
  extract,
  compress,
  recogniseText,
  sign,
  fillIn,
}
