import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../app/parts/floating_dock.dart' show DockHint, dockHeight;
import '../../app/parts/pop.dart';
import '../../app/theme/tokens.dart';
import '../../core/platform/on_windows.dart';
import '../../l10n/app_localizations.dart';
import '../annotations/annotation_history.dart';
import '../bookmarks/bookmarks_controller.dart';
import '../opening/open_document.dart';
import '../settings/reading_defaults_provider.dart';
import 'draw_tools.dart';
import 'floating_bars.dart';
import 'page_rail.dart';
import 'reader_controller.dart';
import 'reader_menu.dart';

/// How much of the screen the reader's bars cover, top and bottom.
///
/// Read from the window, not MediaQuery: MediaQuery's padding changes when
/// the bars hide (full screen), and every PdfViewer rebuild relays it out.
class ReaderInsets {
  const ReaderInsets(this.top, this.bottom);

  final double top;
  final double bottom;

  static ReaderInsets of(BuildContext context) {
    // Nothing covers the pages there.
    if (onWindows) return const ReaderInsets(0, 0);
    final view = View.of(context);
    final ratio = view.devicePixelRatio;
    final top = view.viewPadding.top / ratio;
    final bottom = view.viewPadding.bottom / ratio;
    // A FloatingDock keeps 12 clear on every side.
    return ReaderInsets(
      top + FloatingTopBar.height,
      math.max(bottom, Tokens.space3) + dockHeight + Tokens.space3,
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

/// File name, search and the ⋮ menu, or, while drawing or while a mark is
/// selected, what's going on and a ✕ to cancel it. Slides up in full screen.
class ReaderTopBar extends ConsumerWidget {
  const ReaderTopBar({
    super.key,
    required this.document,
    required this.onOpenSearch,
    required this.onCloseSearch,
    required this.onCancelEdit,
    required this.history,
    required this.menuActions,
    required this.searchBar,
  });

  final OpenedDocument document;
  final VoidCallback onOpenSearch;
  final VoidCallback onCloseSearch;

  /// Stops drawing, or lets go of the selected mark, without keeping what
  /// was changed.
  final VoidCallback onCancelEdit;

  /// Changes to the annotations, for Undo and Redo in the ⋮ menu.
  final AnnotationHistory history;
  final ReaderMenuActions menuActions;

  /// Shown instead of the title and buttons while searching.
  final Widget searchBar;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = readerProvider(document);
    final visible = ref.watch(provider.select((s) => s.barsVisible));
    final searching = ref.watch(provider.select((s) => s.searchOpen));
    final drawing = ref.watch(provider.select((s) => s.drawing));
    final editing =
        drawing || ref.watch(provider.select((s) => s.selected != null));
    final l10n = AppLocalizations.of(context);
    final closeTooltip = drawing ? l10n.drawCancel : l10n.annotationCancelEdit;
    return _SlidingBar(
      visible: visible,
      hiddenOffset: const Offset(0, -1),
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          // Only hidden, so a search is still there afterwards.
          Visibility(
            visible: !editing,
            maintainState: true,
            child: _pills(context, searching: searching),
          ),
          if (editing)
            FloatingTopBar(
              leading: IconButton(
                icon: const Icon(Icons.close),
                tooltip: closeTooltip,
                onPressed: onCancelEdit,
              ),
              title: drawing
                  ? l10n.drawOnPage(
                      ref.watch(provider.select((s) => s.pageNumber)),
                    )
                  : l10n.annotationEdit,
            ),
        ],
      ),
    );
  }

  Widget _pills(BuildContext context, {required bool searching}) => searching
      ? FloatingTopBar(
          leading: IconButton(
            icon: const BackButtonIcon(),
            tooltip: AppLocalizations.of(context).searchClose,
            onPressed: onCloseSearch,
          ),
          field: searchBar,
        )
      : FloatingTopBar(title: document.displayName, actions: _actions(context));

  List<Widget> _actions(BuildContext context) => [
    _BookmarkButton(document: document),
    IconButton(
      icon: const Icon(Icons.search),
      tooltip: AppLocalizations.of(context).searchTooltip,
      onPressed: onOpenSearch,
    ),
    IconButton(
      icon: const Icon(Icons.more_vert),
      tooltip: AppLocalizations.of(context).moreTooltip,
      onPressed: () => showReaderMenu(
        context,
        document: document,
        history: history,
        actions: menuActions,
      ),
    ),
  ];
}

/// Bookmarks the page being read, or removes its bookmark. Filled in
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
    final loaded = ref.watch(provider.select((pages) => pages.hasValue));
    final marked = ref.watch(
      provider.select((pages) => pages.value?.contains(page) ?? false),
    );
    return IconButton(
      isSelected: marked,
      icon: Pop(
        // Not when another page comes, or the bookmarks have been read.
        key: ValueKey((page, loaded)),
        on: marked,
        child: marked
            ? Icon(
                Icons.bookmark,
                // Honey would hardly show on a pale pill.
                color: Theme.of(context).colorScheme.primary,
              )
            : const Icon(Icons.bookmark_border),
      ),
      tooltip: marked ? l10n.bookmarkRemove : l10n.bookmarkAdd,
      onPressed: () => ref.read(provider.notifier).toggle(page),
    );
  }
}

/// The dock at the bottom: the reading tools, or the tools for drawing, for
/// a selected annotation or for a search. Slides down in full screen.
class ReaderBottomBar extends ConsumerWidget {
  const ReaderBottomBar({
    super.key,
    this.dockKey,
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
    required this.penOptions,
    required this.searchDock,
  });

  /// Given to every dock that takes a turn here, so they change into each
  /// other (`TurningDock`).
  final GlobalKey? dockKey;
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

  /// Whether the pen's colours and widths are open.
  final ValueNotifier<bool> penOptions;

  /// Shown while searching: the matches, with Previous and Next.
  final Widget searchDock;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
    final drawTools = DrawTools(
      dockKey: dockKey,
      history: history,
      optionsOpen: penOptions,
      onUndo: onUndo,
      onRedo: onRedo,
      onDone: () =>
          ref.read(readerProvider(document).notifier).setDrawing(false),
    );

    final searching = ref.watch(
      readerProvider(document).select((s) => s.searchOpen),
    );
    return _SlidingBar(
      visible: visible,
      hiddenOffset: const Offset(0, 1),
      child: drawing
          ? drawTools
          : selected != null
          ? selectionTools(selected)
          : searching
          ? searchDock
          : ReadingDock(
              dockKey: dockKey,
              document: document,
              onGoToPage: onGoToPage,
              onShowContents: onShowContents,
              onShowThumbnails: onShowThumbnails,
              onAddNote: onAddNote,
              onDraw: onDraw,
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
    final pageColour = ref.watch(pageColourProvider);
    final filter = pageColour.filter;
    return PageRail(
      onDarkPages: pageColour.isDark,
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
    if (onWindows) {
      return DockHint(
        l10n.readerNoteHint,
        onCancel: () => ref.read(provider.notifier).setPlacingNote(false),
      );
    }
    final scheme = Theme.of(context).colorScheme;
    return Center(
      heightFactor: 1,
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
