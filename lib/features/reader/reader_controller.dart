import 'package:flutter/widgets.dart' show Matrix4;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/storage/tables.dart';
import '../opening/open_document.dart';
import '../settings/reading_defaults_provider.dart';

enum ReaderFit {
  /// Pages fill the screen's width (continuous mode only).
  width,

  /// The whole page is visible.
  page,
}

/// What the reader shows. Only small values, so widgets can `select` the one
/// they need instead of rebuilding on every change (PLAN.md, rule 5).
class ReaderState {
  const ReaderState({
    required this.pageCount,
    this.pageNumber = 1,
    this.mode = ScrollMode.continuous,
    this.fit = ReaderFit.width,
    this.barsVisible = true,
    this.rotationTurns = 0,
    this.historyDepth = 0,
    this.searchOpen = false,
    this.placingNote = false,
    this.drawing = false,
    this.marking = false,
    this.selected,
  });

  final int pageCount;
  final int pageNumber;
  final ScrollMode mode;
  final ReaderFit fit;
  final bool barsVisible;

  /// View-only rotation in quarter turns clockwise (0 to 3). Never saved
  /// into the file.
  final int rotationTurns;

  /// How many jumps Back can undo before it leaves the reader.
  final int historyDepth;

  /// The top bar shows the search field instead of the title.
  final bool searchOpen;

  /// The next tap on a page places a sticky note there.
  final bool placingNote;

  /// The pen is out: a finger on the page draws (or erases), two scroll.
  final bool drawing;

  /// Highlight is on (the Windows toolbar): text is highlighted as soon as
  /// it's selected.
  final bool marking;

  /// The annotation tapped to change it (its id); the bottom bar holds
  /// what can be done to it.
  final int? selected;

  /// Everything that changes where pages sit on screen. A saved scroll
  /// position is only valid for the layout it was saved in. [twoPages]
  /// depends on the window's shape, so the screen supplies it.
  ReaderLayout layoutWith({required bool twoPages}) =>
      (mode, effectiveFit, rotationTurns, twoPages);

  /// In one-page mode a page is always fitted whole, like turning a book page.
  ReaderFit get effectiveFit => mode == ScrollMode.paged ? ReaderFit.page : fit;

  ReaderState copyWith({
    int? pageNumber,
    ScrollMode? mode,
    ReaderFit? fit,
    bool? barsVisible,
    int? rotationTurns,
    int? historyDepth,
    bool? searchOpen,
    bool? placingNote,
    bool? drawing,
    bool? marking,
    Object? selected = _keep,
  }) => ReaderState(
    pageCount: pageCount,
    pageNumber: pageNumber ?? this.pageNumber,
    mode: mode ?? this.mode,
    fit: fit ?? this.fit,
    barsVisible: barsVisible ?? this.barsVisible,
    rotationTurns: rotationTurns ?? this.rotationTurns,
    historyDepth: historyDepth ?? this.historyDepth,
    searchOpen: searchOpen ?? this.searchOpen,
    placingNote: placingNote ?? this.placingNote,
    drawing: drawing ?? this.drawing,
    marking: marking ?? this.marking,
    selected: identical(selected, _keep) ? this.selected : selected as int?,
  );

  static const _keep = Object();
}

typedef ReaderLayout = (ScrollMode, ReaderFit, int, bool);

/// Where the reader was just before a jump (link, contents, go to page),
/// so Back can return there.
class ReaderJump {
  const ReaderJump({
    required this.pageNumber,
    required this.viewMatrix,
    required this.layout,
  });

  final int pageNumber;

  /// The viewer's exact scroll and zoom; valid only in [layout].
  final Matrix4 viewMatrix;
  final ReaderLayout layout;
}

/// Reader state for one open document. The `PdfViewer` reports page changes
/// here; the bars and menus read from here.
class ReaderController extends Notifier<ReaderState> {
  ReaderController(this.document);

  final OpenedDocument document;

  @override
  ReaderState build() => ReaderState(
    pageCount: document.pdf.pageCount,
    pageNumber: document.position.page,
    // The document's own saved mode wins; otherwise the user's default.
    mode: document.position.mode ?? ref.read(defaultModeProvider),
    fit: ref.read(defaultFitWidthProvider) ? ReaderFit.width : ReaderFit.page,
  );

  /// The current zoom relative to the fit (1.0 = fitted). Kept outside
  /// [state] on purpose: it changes on every frame of a pinch, and nothing
  /// on screen shows it. Saved with the reading position.
  late double zoomRatio = document.position.zoomRatio ?? 1.0;

  void setPage(int pageNumber) {
    final page = pageNumber.clamp(1, state.pageCount);
    if (page != state.pageNumber) state = state.copyWith(pageNumber: page);
  }

  void setMode(ScrollMode mode) => state = state.copyWith(mode: mode);

  void setFit(ReaderFit fit) => state = state.copyWith(fit: fit);

  void toggleBars() => state = state.copyWith(barsVisible: !state.barsVisible);

  /// Puts the other tools away and shows the bars, for signing (which has
  /// bars of its own in their place).
  void clearForSigning() => state = state.copyWith(
    barsVisible: true,
    searchOpen: false,
    placingNote: false,
    drawing: false,
    marking: false,
    selected: null,
  );

  void setSearchOpen(bool open) =>
      state = state.copyWith(searchOpen: open, barsVisible: true);

  /// Starts or stops waiting for a tap that places a note. The bars stay, so
  /// the hint and its Cancel button can be seen.
  void setPlacingNote(bool placing) => state = state.copyWith(
    placingNote: placing,
    drawing: placing ? false : null,
    marking: placing ? false : null,
    selected: placing ? null : ReaderState._keep,
    barsVisible: placing ? true : null,
  );

  /// Takes out or puts away the pen. The bars stay while drawing: they hold
  /// the pen's tools, and a tap on the page draws a dot rather than hiding
  /// them.
  void setDrawing(bool drawing) => state = state.copyWith(
    drawing: drawing,
    placingNote: drawing ? false : null,
    marking: drawing ? false : null,
    selected: drawing ? null : ReaderState._keep,
    barsVisible: drawing ? true : null,
  );

  /// Turns Highlight on or off.
  void setMarking(bool marking) => state = state.copyWith(
    marking: marking,
    placingNote: marking ? false : null,
    drawing: marking ? false : null,
    selected: marking ? null : ReaderState._keep,
  );

  /// Selects annotation [id] (null to let go). The bars show while one is
  /// selected: the bottom one holds what can be done to it.
  void select(int? id) => state = state.copyWith(
    selected: id,
    barsVisible: id != null ? true : null,
  );

  void rotateClockwise() =>
      state = state.copyWith(rotationTurns: (state.rotationTurns + 1) % 4);

  static const maxHistory = 50;
  final _history = <ReaderJump>[];

  /// Remembers [from] before a jump. The oldest entries drop off after
  /// [maxHistory] jumps.
  void recordJump(ReaderJump from) {
    _history.add(from);
    if (_history.length > maxHistory) _history.removeAt(0);
    state = state.copyWith(historyDepth: _history.length);
  }

  /// The most recent place to go back to, or null when there is none.
  ReaderJump? popJump() {
    if (_history.isEmpty) return null;
    final jump = _history.removeLast();
    state = state.copyWith(historyDepth: _history.length);
    return jump;
  }
}

/// Search stops after this many matches and shows "1000+" (PLAN.md:
/// capped at maxResults).
const maxSearchResults = 1000;

/// Links PageWick hands to another app. Anything else (javascript:, file:,
/// intent: …) is ignored: a PDF is untrusted input (PLAN.md, rule 11).
bool isOpenableLink(Uri url) =>
    const {'http', 'https', 'mailto'}.contains(url.scheme.toLowerCase());

/// One controller per open document; disposed when its reader closes.
final readerProvider = NotifierProvider.autoDispose
    .family<ReaderController, ReaderState, OpenedDocument>(
      ReaderController.new,
    );

/// Parses what the user typed into the go-to-page box: a page number from
/// 1 to [pageCount], or null when it isn't one.
int? parsePageNumber(String input, int pageCount) {
  final page = int.tryParse(input.trim());
  return page != null && page >= 1 && page <= pageCount ? page : null;
}
