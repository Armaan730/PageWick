import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';
import '../../core/storage/tables.dart';
import '../../l10n/app_localizations.dart';
import '../annotations/annotation_history.dart';
import '../annotations/annotations_repository.dart';
import '../bookmarks/bookmarks_controller.dart';
import '../earlier_versions/earlier_versions_screen.dart';
import '../opening/open_document.dart';
import '../ocr/ocr_job.dart';
import '../settings/reading_defaults_provider.dart';
import 'draw_tools.dart';
import 'page_colour_sheet.dart';
import 'page_layouts.dart';
import 'page_rail.dart';
import 'reader_controller.dart';
import 'reading_progress_line.dart';

/// How much of the screen the reader's bars cover, top and bottom.
///
/// Read from the window, not MediaQuery: MediaQuery's padding changes when
/// the bars hide (full screen), and every PdfViewer rebuild relays it out.
class ReaderInsets {
  const ReaderInsets(this.top, this.bottom);

  final double top;
  final double bottom;

  static ReaderInsets of(BuildContext context) {
    final view = View.of(context);
    final ratio = view.devicePixelRatio;
    return ReaderInsets(
      view.viewPadding.top / ratio + kToolbarHeight,
      view.viewPadding.bottom / ratio + ReaderBottomBar.height,
    );
  }
}

/// Slides a bar off its edge when the reader goes full screen.
class _SlidingBar extends StatelessWidget {
  const _SlidingBar({
    required this.visible,
    required this.hiddenOffset,
    required this.child,
  });

  final bool visible;
  final Offset hiddenOffset;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return IgnorePointer(
      ignoring: !visible,
      child: AnimatedSlide(
        offset: visible ? Offset.zero : hiddenOffset,
        duration: still ? Duration.zero : Tokens.barSlide,
        curve: Easing.standard,
        child: child,
      ),
    );
  }
}

/// File name, search and the ⋮ menu. Slides up in full screen.
class ReaderTopBar extends ConsumerWidget {
  const ReaderTopBar({
    super.key,
    required this.document,
    required this.onShowInfo,
    required this.onShare,
    required this.onSavePageImage,
    this.onSaveAnnotated,
    this.onSaveSearchable,
    required this.onPrint,
    required this.onOrganise,
    required this.onExtract,
    required this.onCombine,
    this.onEarlierVersions,
    this.onRecogniseText,
    required this.onOpenSearch,
    required this.history,
    required this.onUndo,
    required this.onRedo,
    required this.searchBar,
  });

  final OpenedDocument document;
  final VoidCallback onShowInfo;
  final VoidCallback onShare;
  final VoidCallback onSavePageImage;

  /// Shown only when the document has annotations.
  final VoidCallback? onSaveAnnotated;

  /// Shown only for a scanned PDF with recognised text.
  final VoidCallback? onSaveSearchable;
  final VoidCallback onPrint;
  final VoidCallback onOrganise;
  final VoidCallback onExtract;
  final VoidCallback onCombine;

  /// Shown only when the file has earlier versions.
  final VoidCallback? onEarlierVersions;

  /// Shown only for a scanned document with pages left to read.
  final VoidCallback? onRecogniseText;
  final VoidCallback onOpenSearch;

  /// Changes to the annotations, for Undo and Redo in the ⋮ menu.
  final AnnotationHistory history;
  final VoidCallback onUndo;
  final VoidCallback onRedo;

  /// Shown instead of the title and buttons while searching.
  final Widget searchBar;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = readerProvider(document);
    final visible = ref.watch(provider.select((s) => s.barsVisible));
    final searching = ref.watch(provider.select((s) => s.searchOpen));
    final decor = PageWickDecor.of(context);
    return _SlidingBar(
      visible: visible,
      hiddenOffset: const Offset(0, -1),
      child: AppBar(
        backgroundColor: decor.barBackground,
        foregroundColor: decor.onBar,
        automaticallyImplyLeading: !searching,
        titleSpacing: searching ? 0 : null,
        title: searching
            ? searchBar
            : Text(
                document.displayName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: decor.documentTitle.copyWith(
                  fontSize: 18,
                  color: decor.onBar,
                ),
              ),
        actions: searching
            ? null
            : [
                _BookmarkButton(document: document),
                IconButton(
                  icon: const Icon(Icons.search),
                  tooltip: AppLocalizations.of(context).searchTooltip,
                  onPressed: onOpenSearch,
                ),
                _MoreButton(
                  document: document,
                  onShowInfo: onShowInfo,
                  onShare: onShare,
                  onSavePageImage: onSavePageImage,
                  onSaveAnnotated: onSaveAnnotated,
                  onSaveSearchable: onSaveSearchable,
                  onPrint: onPrint,
                  onOrganise: onOrganise,
                  onExtract: onExtract,
                  onCombine: onCombine,
                  onEarlierVersions: onEarlierVersions,
                  onRecogniseText: onRecogniseText,
                  history: history,
                  onUndo: onUndo,
                  onRedo: onRedo,
                ),
              ],
      ),
    );
  }
}

/// Bookmarks the page being read, or removes its bookmark. Filled in brass
/// while the page is bookmarked.
class _BookmarkButton extends ConsumerWidget {
  const _BookmarkButton({required this.document});

  final OpenedDocument document;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final page = ref.watch(
      readerProvider(document).select((s) => s.pageNumber),
    );
    final provider = bookmarksProvider(document.hash);
    final marked = ref.watch(
      provider.select((pages) => pages.value?.contains(page) ?? false),
    );
    return IconButton(
      isSelected: marked,
      icon: const Icon(Icons.bookmark_border),
      selectedIcon: Icon(
        Icons.bookmark,
        color: PageWickDecor.of(context).barMark,
      ),
      tooltip: marked ? l10n.bookmarkRemove : l10n.bookmarkAdd,
      onPressed: () => ref.read(provider.notifier).toggle(page),
    );
  }
}

/// Contents, pages, the page counter and page colour, with the reading
/// progress drawn along its top edge. Slides down in full screen.
class ReaderBottomBar extends ConsumerWidget {
  const ReaderBottomBar({
    super.key,
    required this.document,
    required this.onGoToPage,
    required this.onShowContents,
    required this.onShowThumbnails,
    required this.onAddNote,
    required this.onDraw,
    required this.history,
    required this.onUndo,
    required this.onRedo,
    required this.selectionTools,
  });

  /// The progress line plus the row of buttons (without the system's
  /// navigation bar below it).
  static const height = _ProgressLine.height + 56;

  /// Each side of the bar: the gap and three 48 dp buttons (the right side
  /// has three; the left is kept as wide so the page number stays centred).
  static const _sideWidth = Tokens.space1 + 48.0 * 3;

  final OpenedDocument document;
  final VoidCallback onGoToPage;
  final VoidCallback onShowContents;
  final VoidCallback onShowThumbnails;
  final VoidCallback onAddNote;
  final VoidCallback onDraw;

  /// Changes to the annotations, for Undo and Redo while drawing.
  final AnnotationHistory history;
  final VoidCallback onUndo;
  final VoidCallback onRedo;

  /// The row shown while the annotation [id] is selected.
  final Widget Function(int id) selectionTools;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final decor = PageWickDecor.of(context);
    final visible = ref.watch(
      readerProvider(document).select((s) => s.barsVisible),
    );
    // While drawing, the row holds the pen's tools instead; while an
    // annotation is selected, what can be done to it.
    final drawing = ref.watch(
      readerProvider(document).select((s) => s.drawing),
    );
    final selected = ref.watch(
      readerProvider(document).select((s) => s.selected),
    );
    return _SlidingBar(
      visible: visible,
      hiddenOffset: const Offset(0, 1),
      child: Material(
        color: decor.barBackground,
        child: SafeArea(
          top: false,
          child: IconButtonTheme(
            data: IconButtonThemeData(
              style: IconButton.styleFrom(
                foregroundColor: decor.onBar,
                disabledForegroundColor: decor.onBar.withValues(alpha: 0.38),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _ProgressLine(document: document),
                SizedBox(
                  height: height - _ProgressLine.height,
                  child: drawing
                      ? DrawTools(
                          history: history,
                          onUndo: onUndo,
                          onRedo: onRedo,
                          onDone: () => ref
                              .read(readerProvider(document).notifier)
                              .setDrawing(false),
                        )
                      : selected != null
                      ? selectionTools(selected)
                      : Stack(
                          alignment: Alignment.center,
                          children: [
                            Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const SizedBox(width: Tokens.space1),
                                  IconButton(
                                    icon: const Icon(Icons.toc),
                                    tooltip: l10n.contentsTooltip,
                                    onPressed: onShowContents,
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.grid_view),
                                    tooltip: l10n.pagesTooltip,
                                    onPressed: onShowThumbnails,
                                  ),
                                ],
                              ),
                            ),
                            // Centred, but never under the buttons on either side:
                            // at 200% text on a narrow phone "1000 / 1000" would
                            // reach them, so then it shrinks to fit instead.
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: _sideWidth,
                              ),
                              child: Center(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: _PageIndicator(
                                    document: document,
                                    onTap: onGoToPage,
                                  ),
                                ),
                              ),
                            ),
                            Align(
                              alignment: AlignmentDirectional.centerEnd,
                              child: Padding(
                                padding: const EdgeInsetsDirectional.only(
                                  end: Tokens.space1,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      icon: const Icon(Icons.draw_outlined),
                                      tooltip: l10n.drawStart,
                                      onPressed: onDraw,
                                    ),
                                    _AddNoteButton(
                                      document: document,
                                      onPressed: onAddNote,
                                    ),
                                    IconButton(
                                      icon: const Icon(Icons.contrast),
                                      tooltip: l10n.pageColourTitle,
                                      onPressed: () =>
                                          showPageColourSheet(context),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// How far through the document the reader is: the same brass line as in
/// Recent. Rebuilds on page changes, but only itself.
class _ProgressLine extends ConsumerWidget {
  const _ProgressLine({required this.document});

  static const height = ReadingProgressLine.height;

  final OpenedDocument document;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final decor = PageWickDecor.of(context);
    final page = ref.watch(
      readerProvider(document).select((s) => s.pageNumber),
    );
    final count = document.pdf.pageCount;
    return ReadingProgressLine(
      progress: count == 0 ? 0 : page / count,
      fill: decor.barMark,
      track: decor.onBar.withValues(alpha: 0.16),
    );
  }
}

/// "12 / 240". Tapping it opens Go to page.
class _PageIndicator extends ConsumerWidget {
  const _PageIndicator({required this.document, required this.onTap});

  final OpenedDocument document;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final decor = PageWickDecor.of(context);
    final page = ref.watch(
      readerProvider(document).select((s) => s.pageNumber),
    );
    return Tooltip(
      message: l10n.goToPageTitle,
      child: TextButton(
        style: TextButton.styleFrom(
          foregroundColor: decor.onBar,
          minimumSize: const Size(88, 48),
          textStyle: Theme.of(context).textTheme.titleSmall
              ?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
        ),
        onPressed: onTap,
        child: Text(
          l10n.pageIndicator(page, document.pdf.pageCount),
          // "Page 12 of 240", not "12 slash 240".
          semanticsLabel: l10n.pageOfCount(page, document.pdf.pageCount),
        ),
      ),
    );
  }
}

/// The page rail, fed with the current page and whether the bars show.
/// Rebuilds on page changes, but only itself.
class ReaderRail extends ConsumerWidget {
  const ReaderRail({
    super.key,
    required this.document,
    required this.onScrubStart,
    required this.onScrub,
  });

  final OpenedDocument document;
  final VoidCallback onScrubStart;
  final ValueChanged<int> onScrub;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = readerProvider(document);
    final page = ref.watch(provider.select((s) => s.pageNumber));
    final bars = ref.watch(provider.select((s) => s.barsVisible));
    final filter = ref.watch(pageColourProvider).filter;
    return PageRail(
      pageCount: document.pdf.pageCount,
      pageNumber: page,
      barsVisible: bars,
      onScrubStart: onScrubStart,
      onScrub: onScrub,
      preview: (context, page) {
        Widget preview = PdfPageView(
          document: document.pdf.document,
          pageNumber: page,
          // Small and quick: it changes as fast as the finger moves.
          maximumDpi: 36,
          backgroundColor: Colors.white,
        );
        if (filter != null) {
          preview = ColorFiltered(colorFilter: filter, child: preview);
        }
        return preview;
      },
    );
  }
}

/// Undo and Redo, view options, rotation, sharing, printing and document
/// info, behind one ⋮ button so the top bar stays uncluttered on narrow
/// phones.
class _MoreButton extends ConsumerWidget {
  const _MoreButton({
    required this.document,
    required this.onShowInfo,
    required this.onShare,
    required this.onSavePageImage,
    this.onSaveAnnotated,
    this.onSaveSearchable,
    required this.onPrint,
    required this.onOrganise,
    required this.onExtract,
    required this.onCombine,
    this.onEarlierVersions,
    this.onRecogniseText,
    required this.history,
    required this.onUndo,
    required this.onRedo,
  });

  final OpenedDocument document;
  final VoidCallback onShowInfo;
  final VoidCallback onShare;
  final VoidCallback onSavePageImage;

  /// Shown only when the document has annotations.
  final VoidCallback? onSaveAnnotated;

  /// Shown only for a scanned PDF with recognised text.
  final VoidCallback? onSaveSearchable;
  final VoidCallback onPrint;
  final VoidCallback onOrganise;
  final VoidCallback onExtract;
  final VoidCallback onCombine;

  /// Shown only when the file has earlier versions.
  final VoidCallback? onEarlierVersions;

  /// Shown only for a scanned document with pages left to read.
  final VoidCallback? onRecogniseText;
  final AnnotationHistory history;
  final VoidCallback onUndo;
  final VoidCallback onRedo;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final provider = readerProvider(document);
    final state = ref.watch(provider);
    final controller = ref.read(provider.notifier);
    final continuous = state.mode == ScrollMode.continuous;
    final hasEarlierVersions =
        ref.watch(hasEarlierVersionsProvider(document.path)).value ?? false;
    final canRecognise = canRecogniseText(ref, document);
    final canSaveSearchable = canSaveSearchableCopy(ref, document);
    final hasAnnotations = ref.watch(
      annotationsProvider(document.hash)
          .select((annotations) => annotations.value?.isNotEmpty ?? false),
    );
    return PopupMenuButton<VoidCallback>(
      icon: const Icon(Icons.more_vert),
      tooltip: l10n.moreTooltip,
      onSelected: (action) => action(),
      itemBuilder: (_) => [
        // Only once something has been changed in this document.
        if (history.canUndo || history.canRedo) ...[
          PopupMenuItem(
            value: onUndo,
            enabled: history.canUndo,
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              enabled: history.canUndo,
              leading: const Icon(Icons.undo),
              title: Text(l10n.undo),
            ),
          ),
          PopupMenuItem(
            value: onRedo,
            enabled: history.canRedo,
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              enabled: history.canRedo,
              leading: const Icon(Icons.redo),
              title: Text(l10n.redo),
            ),
          ),
          const PopupMenuDivider(),
        ],
        CheckedPopupMenuItem(
          value: () => controller.setMode(ScrollMode.continuous),
          checked: continuous,
          child: Text(l10n.modeContinuous),
        ),
        CheckedPopupMenuItem(
          value: () => controller.setMode(ScrollMode.paged),
          checked: !continuous,
          child: Text(l10n.modePaged),
        ),
        const PopupMenuDivider(),
        CheckedPopupMenuItem(
          value: () => controller.setFit(ReaderFit.width),
          checked: state.effectiveFit == ReaderFit.width,
          // One-page mode always shows the whole page.
          enabled: continuous,
          child: Text(l10n.fitWidth),
        ),
        CheckedPopupMenuItem(
          value: () => controller.setFit(ReaderFit.page),
          checked: state.effectiveFit == ReaderFit.page,
          enabled: continuous,
          child: Text(l10n.fitPage),
        ),
        const PopupMenuDivider(),
        // Only offered while the screen is turned sideways, where it applies;
        // Settings has it at any time.
        if (isWideWindow(MediaQuery.sizeOf(context)))
          CheckedPopupMenuItem(
            value: () => ref
                .read(twoPagesProvider.notifier)
                .set(!ref.read(twoPagesProvider)),
            checked: ref.watch(twoPagesProvider),
            child: Text(l10n.twoPagesMenu),
          ),
        PopupMenuItem(
          value: controller.rotateClockwise,
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.rotate_right),
            title: Text(l10n.rotateView),
          ),
        ),
        const PopupMenuDivider(),
        if ((onRecogniseText, canRecognise) case (final recognise?, true))
          PopupMenuItem(
            value: recognise,
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.document_scanner_outlined),
              title: Text(l10n.ocrMenu),
            ),
          ),
        PopupMenuItem(
          value: onOrganise,
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.dashboard_customize_outlined),
            title: Text(l10n.organiseMenu),
          ),
        ),
        PopupMenuItem(
          value: onExtract,
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.call_split),
            title: Text(l10n.extractMenu),
          ),
        ),
        PopupMenuItem(
          value: onCombine,
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.library_add_outlined),
            title: Text(l10n.combineMenu),
          ),
        ),
        if ((onEarlierVersions, hasEarlierVersions) case (final open?, true))
          PopupMenuItem(
            value: open,
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.history),
              title: Text(l10n.earlierVersionsMenu),
            ),
          ),
        const PopupMenuDivider(),
        PopupMenuItem(
          value: onShare,
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.share_outlined),
            title: Text(l10n.sharePdf),
          ),
        ),
        PopupMenuItem(
          value: onSavePageImage,
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.image_outlined),
            title: Text(l10n.savePageImage),
          ),
        ),
        if ((onSaveAnnotated, hasAnnotations) case (final save?, true))
          PopupMenuItem(
            value: save,
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.border_color_outlined),
              title: Text(l10n.annotatedCopyMenu),
            ),
          ),
        if ((onSaveSearchable, canSaveSearchable) case (final save?, true))
          PopupMenuItem(
            value: save,
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.find_in_page_outlined),
              title: Text(l10n.searchableCopyMenu),
            ),
          ),
        PopupMenuItem(
          value: onPrint,
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.print_outlined),
            title: Text(l10n.printDocument),
          ),
        ),
        const PopupMenuDivider(),
        PopupMenuItem(
          value: onShowInfo,
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.info_outline),
            title: Text(l10n.documentInfo),
          ),
        ),
      ],
    );
  }
}

/// Starts placing a sticky note, or cancels it. Highlighted while the reader
/// waits for the tap that places the note.
class _AddNoteButton extends ConsumerWidget {
  const _AddNoteButton({required this.document, required this.onPressed});

  final OpenedDocument document;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final provider = readerProvider(document);
    final placing = ref.watch(provider.select((s) => s.placingNote));
    return IconButton(
      isSelected: placing,
      icon: const Icon(Icons.sticky_note_2_outlined),
      selectedIcon: Icon(
        Icons.sticky_note_2,
        color: PageWickDecor.of(context).barMark,
      ),
      tooltip: placing ? l10n.notePlaceCancel : l10n.noteAdd,
      onPressed: placing
          ? () => ref.read(provider.notifier).setPlacingNote(false)
          : onPressed,
    );
  }
}

/// "Tap where the note goes", above the bottom bar while a note is being
/// placed, with a button to cancel.
class ReaderNoteHint extends ConsumerWidget {
  const ReaderNoteHint({super.key, required this.document});

  final OpenedDocument document;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final provider = readerProvider(document);
    final placing = ref.watch(provider.select((s) => s.placingNote));
    if (!placing) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Material(
        color: scheme.inverseSurface,
        shape: const StadiumBorder(),
        elevation: 3,
        child: Padding(
          padding: const EdgeInsetsDirectional.only(start: Tokens.space4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  l10n.notePlaceHint,
                  style: TextStyle(color: scheme.onInverseSurface),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close),
                color: scheme.onInverseSurface,
                tooltip: l10n.notePlaceCancel,
                onPressed: () =>
                    ref.read(provider.notifier).setPlacingNote(false),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Draw with one finger. Scroll and zoom with two.", above the bottom bar
/// when the pen comes out, until the first touch.
class ReaderDrawHint extends ConsumerWidget {
  const ReaderDrawHint({
    super.key,
    required this.document,
    required this.untouched,
  });

  final OpenedDocument document;
  final ValueListenable<bool> untouched;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final drawing = ref.watch(
      readerProvider(document).select((s) => s.drawing),
    );
    if (!drawing) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return ValueListenableBuilder(
      valueListenable: untouched,
      builder: (context, show, _) => !show
          ? const SizedBox.shrink()
          : Center(
              child: Material(
                color: scheme.inverseSurface,
                shape: const StadiumBorder(),
                elevation: 3,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: Tokens.space4,
                    vertical: Tokens.space3,
                  ),
                  child: Text(
                    AppLocalizations.of(context).drawHint,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: scheme.onInverseSurface),
                  ),
                ),
              ),
            ),
    );
  }
}
