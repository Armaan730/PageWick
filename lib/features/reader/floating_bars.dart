import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../app/parts/floating_dock.dart';
import '../../app/parts/floating_panel.dart';
import '../../app/parts/turning_dock.dart';
import '../../app/parts/pressed_shape.dart';
import '../../app/parts/wick.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';
import '../../l10n/app_localizations.dart';
import '../opening/open_document.dart';
import '../search/search_status.dart';
import 'page_colour_sheet.dart';
import 'reader_controller.dart';

/// The reader's top bar as pills over the page: a round button to leave
/// with, a title or the search box, and more buttons at the end. The page
/// can be touched between them.
class FloatingTopBar extends StatelessWidget {
  const FloatingTopBar({
    super.key,
    this.leading = const BackButton(),
    this.title,
    this.field,
    this.status,
    this.actions = const [],
  });

  final Widget leading;
  final String? title;

  /// Fills the bar instead of a title.
  final Widget? field;

  /// A pill of its own at the end: "2 added".
  final String? status;
  final List<Widget> actions;

  static const _pill = 52.0;

  /// Without the status bar above it.
  static const height = Tokens.space2 + _pill + Tokens.space3;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final backdrop = PageWickDecor.of(context).readerBackdrop;
    final icons = theme.brightness == Brightness.light
        ? Brightness.dark
        : Brightness.light;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: icons,
        statusBarBrightness: theme.brightness,
      ),
      child: Stack(
        children: [
          // Pages scroll by under the clock and the battery, which have to
          // stay readable on any page colour.
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: const [0.3, 1],
                    colors: [
                      backdrop.withValues(alpha: 0.94),
                      backdrop.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            bottom: false,
            minimum: const EdgeInsets.symmetric(horizontal: Tokens.space3),
            child: Padding(
              padding: const EdgeInsets.only(
                top: Tokens.space2,
                bottom: Tokens.space3,
              ),
              child: IconButtonTheme(
                data: IconButtonThemeData(
                  style: IconButton.styleFrom(
                    foregroundColor: theme.colorScheme.onSurface,
                  ),
                ),
                child: SizedBox(
                  height: _pill,
                  child: Row(
                    children: [
                      FloatingPanel(
                        child: SizedBox.square(
                          dimension: _pill,
                          child: leading,
                        ),
                      ),
                      const SizedBox(width: Tokens.space2),
                      Expanded(
                        child: switch (field) {
                          final field? => FloatingPanel(
                            child: SizedBox(height: _pill, child: field),
                          ),
                          null => Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: _Title(title ?? ''),
                          ),
                        },
                      ),
                      if (status case final status?) ...[
                        const SizedBox(width: Tokens.space2),
                        _Status(status),
                      ],
                      if (actions.isNotEmpty) ...[
                        const SizedBox(width: Tokens.space2),
                        FloatingPanel(
                          child: SizedBox(
                            height: _pill,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const SizedBox(width: 2),
                                ...actions,
                                const SizedBox(width: 2),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Status extends StatelessWidget {
  const _Status(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.tertiaryContainer,
      elevation: 4,
      shape: const StadiumBorder(),
      child: SizedBox(
        height: FloatingTopBar._pill,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Center(
            widthFactor: 1,
            child: Semantics(
              liveRegion: true,
              child: Text(
                text,
                textScaler: MediaQuery.textScalerOf(context)
                    .clamp(maxScaleFactor: 1.34),
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: scheme.onTertiaryContainer,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Title extends StatelessWidget {
  const _Title(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => FloatingPanel(
    child: Container(
      constraints: const BoxConstraints(minHeight: FloatingTopBar._pill),
      padding: const EdgeInsets.symmetric(horizontal: 18),
      child: Center(
        widthFactor: 1,
        child: Semantics(
          header: true,
          namesRoute: true,
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            // As far as an AppBar lets its title grow.
            textScaler: MediaQuery.textScalerOf(context)
                .clamp(maxScaleFactor: 1.34),
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
        ),
      ),
    ),
  );
}

/// The dock while reading: Contents, Pages, the page number over the wick,
/// Note and Colour, with Draw beside it.
class ReadingDock extends StatelessWidget {
  const ReadingDock({
    super.key,
    this.dockKey,
    required this.document,
    required this.onGoToPage,
    required this.onShowContents,
    required this.onShowThumbnails,
    required this.onAddNote,
    required this.onDraw,
  });

  /// Shared by the reader's docks ([TurningDock]).
  final GlobalKey? dockKey;
  final OpenedDocument document;
  final VoidCallback onGoToPage;
  final VoidCallback onShowContents;
  final VoidCallback onShowThumbnails;
  final VoidCallback onAddNote;
  final VoidCallback onDraw;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return TurningDock(
      key: dockKey,
      label: l10n.readerToolsLabel,
      tools: [
        DockTool(
          icon: const Icon(Icons.toc),
          label: l10n.contentsTitle,
          onPressed: onShowContents,
        ),
        DockTool(
          icon: const Icon(Icons.grid_view),
          label: l10n.pagesTitle,
          onPressed: onShowThumbnails,
        ),
        _PageNumber(document: document, onTap: onGoToPage),
        _NoteTool(document: document, onPressed: onAddNote),
        const _ColourTool(),
      ],
      button: MainButton(
        icon: Icons.draw_outlined,
        label: l10n.drawStart,
        name: MainButtonName.under,
        onPressed: onDraw,
      ),
    );
  }
}

/// "14 / 37" over the wick. Tapping it opens Go to page. Rebuilds on page
/// changes, but only itself.
class _PageNumber extends ConsumerWidget {
  const _PageNumber({required this.document, required this.onTap});

  final OpenedDocument document;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final decor = PageWickDecor.of(context);
    final page = ref.watch(
      readerProvider(document).select((s) => s.pageNumber),
    );
    final count = document.pdf.pageCount;
    return Tooltip(
      message: l10n.goToPageTitle,
      child: TextButton(
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 52),
          padding: const EdgeInsets.symmetric(horizontal: Tokens.space1),
          foregroundColor: decor.onBar,
          animationDuration: pressDuration(context),
        ).copyWith(shape: pressedShape(BorderRadius.circular(26))),
        onPressed: onTap,
        child: Semantics(
          // "Page 12 of 240", not "12 slash 240".
          label: l10n.pageOfCount(page, count),
          excludeSemantics: true,
          child: SizedBox(
            width: 52,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    l10n.pageIndicator(page, count),
                    textScaler: MediaQuery.textScalerOf(context)
                        .clamp(maxScaleFactor: maxDockNameScale),
                    style: const TextStyle(
                      fontSize: 14,
                      height: 16 / 14,
                      letterSpacing: 0,
                      fontWeight: FontWeight.w700,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                Wick(
                  value: count == 0 ? 0 : page / count,
                  colour: decor.barMark,
                  track: decor.onBar.withValues(alpha: 0.3),
                  small: true,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Starts placing a sticky note, or cancels it. On while the reader waits
/// for the tap that places the note.
class _NoteTool extends ConsumerWidget {
  const _NoteTool({required this.document, required this.onPressed});

  final OpenedDocument document;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = readerProvider(document);
    final placing = ref.watch(provider.select((s) => s.placingNote));
    return DockTool(
      icon: Icon(placing ? Icons.sticky_note_2 : Icons.sticky_note_2_outlined),
      label: AppLocalizations.of(context).noteTitle,
      chosen: placing,
      onPressed: placing
          ? () => ref.read(provider.notifier).setPlacingNote(false)
          : onPressed,
    );
  }
}

/// Opens the page colours over the dock, and is on while they're open.
class _ColourTool extends StatefulWidget {
  const _ColourTool();

  @override
  State<_ColourTool> createState() => _ColourToolState();
}

class _ColourToolState extends State<_ColourTool> {
  bool _open = false;

  Future<void> _show() async {
    setState(() => _open = true);
    await showAboveDock<void>(context, builder: (_) => const PageColourPanel());
    if (mounted) setState(() => _open = false);
  }

  @override
  Widget build(BuildContext context) => DockTool(
    icon: const Icon(Icons.contrast),
    label: AppLocalizations.of(context).dockColour,
    chosen: _open,
    onPressed: _show,
  );
}

/// The dock while searching: which match is shown and on which page, then
/// Previous, with Next beside it. Nothing until something is searched for.
class SearchDock extends StatelessWidget {
  const SearchDock({
    super.key,
    this.dockKey,
    required this.searcher,
    required this.onPrevious,
    required this.onNext,
  });

  /// Shared by the reader's docks ([TurningDock]).
  final GlobalKey? dockKey;

  /// The current searcher; replaced when the viewer is rebuilt.
  final ValueListenable<PdfTextSearcher?> searcher;
  final VoidCallback onPrevious;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: searcher,
    builder: (context, searcher, _) => searcher == null
        ? TurningDock.away(key: dockKey)
        : ListenableBuilder(
            listenable: searcher,
            builder: (context, _) {
              final index = searcher.currentIndex;
              final matches = searcher.matches;
              return MatchesDock(
                dockKey: dockKey,
                status: describeSearch(
                  searchable: true,
                  query: switch (searcher.pattern) {
                    final String text => text,
                    _ => '',
                  },
                  isSearching: searcher.isSearching,
                  matchCount: matches.length,
                  currentIndex: index,
                  limitReached: searcher.isResultLimitReached,
                ),
                page: index == null || index >= matches.length
                    ? null
                    : matches[index].pageNumber,
                onPrevious: onPrevious,
                onNext: onNext,
              );
            },
          ),
  );
}

/// What [SearchDock] shows for [status]; [page] is where the match is.
class MatchesDock extends StatelessWidget {
  const MatchesDock({
    super.key,
    this.dockKey,
    required this.status,
    required this.page,
    required this.onPrevious,
    required this.onNext,
  });

  final GlobalKey? dockKey;
  final SearchStatus status;
  final int? page;
  final VoidCallback onPrevious;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final (label, canStep) = switch (status) {
      SearchIdle() || SearchUnavailable() => (null, false),
      SearchRunning() => (l10n.searchRunning, false),
      SearchNoMatches() => (l10n.searchNoMatches, false),
      SearchMatches(:final current, :final total, :final more) => (
        more
            ? l10n.searchPositionMore(current, total)
            : l10n.searchPosition(current, total),
        total > 1,
      ),
      SearchFound(:final total, :final more) => (
        more ? l10n.searchFoundMore(total) : l10n.searchFound(total),
        true,
      ),
    };
    if (label == null) return TurningDock.away(key: dockKey);
    final scaler = MediaQuery.textScalerOf(context)
        .clamp(maxScaleFactor: maxDockNameScale);
    return TurningDock(
      key: dockKey,
      label: l10n.matchesLabel,
      tools: [
        Padding(
          padding: const EdgeInsetsDirectional.only(start: 14, end: 10),
          child: MergeSemantics(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    textScaler: scaler,
                    style: TextStyle(
                      fontSize: 18,
                      height: 22 / 18,
                      fontWeight: FontWeight.w700,
                      color: PageWickDecor.of(context).onBar,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  if (page case final page?)
                    Text(
                      l10n.searchOnPage(page),
                      textScaler: scaler,
                      style: TextStyle(
                        fontSize: 13,
                        height: 17 / 13,
                        color: PageWickDecor.of(context).onBar,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        DockTool(
          icon: const Icon(Icons.keyboard_arrow_up),
          label: l10n.dockPrevious,
          onPressed: canStep ? onPrevious : null,
        ),
      ],
      button: MainButton(
        icon: Icons.keyboard_arrow_down,
        label: l10n.dockNext,
        name: MainButtonName.under,
        onPressed: canStep ? onNext : null,
      ),
    );
  }
}
