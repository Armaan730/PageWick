import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/storage/tables.dart';
import '../opening/open_document.dart';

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
  });

  final int pageCount;
  final int pageNumber;
  final ScrollMode mode;
  final ReaderFit fit;
  final bool barsVisible;

  /// In one-page mode a page is always fitted whole, like turning a book page.
  ReaderFit get effectiveFit =>
      mode == ScrollMode.paged ? ReaderFit.page : fit;

  ReaderState copyWith({
    int? pageNumber,
    ScrollMode? mode,
    ReaderFit? fit,
    bool? barsVisible,
  }) => ReaderState(
    pageCount: pageCount,
    pageNumber: pageNumber ?? this.pageNumber,
    mode: mode ?? this.mode,
    fit: fit ?? this.fit,
    barsVisible: barsVisible ?? this.barsVisible,
  );
}

/// Reader state for one open document. The `PdfViewer` reports page changes
/// here; the bars and menus read from here.
class ReaderController extends Notifier<ReaderState> {
  ReaderController(this.document);

  final OpenedDocument document;

  @override
  ReaderState build() => ReaderState(pageCount: document.pdf.pageCount);

  void setPage(int pageNumber) {
    final page = pageNumber.clamp(1, state.pageCount);
    if (page != state.pageNumber) state = state.copyWith(pageNumber: page);
  }

  void setMode(ScrollMode mode) => state = state.copyWith(mode: mode);

  void setFit(ReaderFit fit) => state = state.copyWith(fit: fit);

  void toggleBars() => state = state.copyWith(barsVisible: !state.barsVisible);
}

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
