import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../app/parts/windows_parts.dart';
import '../../app/theme/tokens.dart';
import '../../app/windows_icons.dart';
import '../../core/storage/tables.dart';
import '../../l10n/app_localizations.dart';
import '../annotations/annotation_list.dart';
import '../annotations/annotations_panel.dart' show AnnotationExportFormat;
import '../annotations/annotations_repository.dart';
import '../annotations/mark_colours.dart';
import '../bookmarks/bookmarks_controller.dart';
import '../opening/open_document.dart';
import '../outline/outline_list.dart';
import '../outline/page_picture.dart';
import '../search/search_status.dart';
import 'reader_controller.dart';

/// The lists beside the pages in the Windows reader. They stay open while
/// reading, so they follow the page being read.

/// The lists on the left, as tabs.
enum WindowsSide { contents, bookmarks, pages }

/// How tall a line of a list is, with the text size set in Windows.
double _lineHeight(BuildContext context, double height) =>
    math.max(height, MediaQuery.textScalerOf(context).scale(height));

/// Scrolls [list] so that line [index] of lines [extent] high is in sight.
void _reveal(ScrollController list, int index, double extent) {
  if (index < 0 || !list.hasClients) return;
  final position = list.position;
  final top = index * extent;
  final view = position.viewportDimension;
  if (top >= position.pixels && top + extent <= position.pixels + view) return;
  list.jumpTo((top - view * 0.3).clamp(0, position.maxScrollExtent));
}

/// A line of a list, on the chosen colour with the accent bar while it's
/// [chosen].
class _Line extends StatelessWidget {
  const _Line({required this.chosen, required this.onTap, required this.child});

  final bool chosen;
  final VoidCallback? onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return MergeSemantics(
      child: Semantics(
        button: onTap != null,
        selected: chosen,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 1),
          child: Material(
            color: chosen ? scheme.primaryContainer : Colors.transparent,
            borderRadius: BorderRadius.circular(4),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: ChosenMark(
                chosen: chosen,
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: child,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Something said where a list would be.
class _Empty extends StatelessWidget {
  const _Empty(this.text, {this.button});

  final String text;
  final Widget? button;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.all(12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 12,
      children: [
        Text(
          text,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        ?button,
      ],
    ),
  );
}

/// Contents, Bookmarks and Pages.
class WindowsSidePanel extends ConsumerWidget {
  const WindowsSidePanel({
    super.key,
    required this.document,
    required this.side,
    required this.onSide,
    required this.outline,
    required this.opened,
    required this.onDest,
    required this.onPage,
  });

  final OpenedDocument document;
  final WindowsSide side;
  final ValueChanged<WindowsSide> onSide;

  /// Null until it's read.
  final List<PdfOutlineNode>? outline;

  /// See [OutlineList.opened].
  final Set<PdfOutlineNode> opened;
  final ValueChanged<PdfDest> onDest;
  final ValueChanged<int> onPage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final page = ref.watch(
      readerProvider(document).select((s) => s.pageNumber),
    );
    final outline = this.outline;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Tabs(
          names: {
            WindowsSide.contents: l10n.contentsTitle,
            WindowsSide.bookmarks: l10n.bookmarksTitle,
            WindowsSide.pages: l10n.pagesTitle,
          },
          chosen: side,
          onChosen: onSide,
        ),
        const SizedBox(height: 4),
        Expanded(
          child: switch (side) {
            WindowsSide.contents when outline == null => const Center(
              child: CircularProgressIndicator(),
            ),
            WindowsSide.contents when outline!.isEmpty => _Empty(
              l10n.contentsEmpty,
              button: OutlinedButton(
                onPressed: () => onSide(WindowsSide.pages),
                child: Text(l10n.contentsShowPages),
              ),
            ),
            WindowsSide.contents => _Contents(
              nodes: outline!,
              page: page,
              opened: opened,
              onDest: onDest,
            ),
            WindowsSide.bookmarks => _Bookmarks(
              document: document,
              outline: outline ?? const [],
              page: page,
              onPage: onPage,
            ),
            WindowsSide.pages => LayoutBuilder(
              builder: (context, constraints) => _Pages(
                document: document,
                page: page,
                width: constraints.maxWidth,
                onPage: onPage,
              ),
            ),
          },
        ),
      ],
    );
  }
}

/// Names side by side, the chosen one with an accent line under it.
class _Tabs extends StatelessWidget {
  const _Tabs({
    required this.names,
    required this.chosen,
    required this.onChosen,
  });

  final Map<WindowsSide, String> names;
  final WindowsSide chosen;
  final ValueChanged<WindowsSide> onChosen;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerStart,
      child: Row(
        children: [
          for (final MapEntry(key: side, value: name) in names.entries)
            MergeSemantics(
              child: Semantics(
                selected: side == chosen,
                inMutuallyExclusiveGroup: true,
                child: TextButton(
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 36),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    foregroundColor: side == chosen
                        ? scheme.onSurface
                        : scheme.onSurfaceVariant,
                  ),
                  onPressed: () => onChosen(side),
                  child: IntrinsicWidth(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 3,
                      children: [
                        Text(
                          name,
                          style: TextStyle(
                            fontWeight: side == chosen ? FontWeight.w600 : null,
                          ),
                        ),
                        Container(
                          height: 3,
                          decoration: BoxDecoration(
                            color: side == chosen ? scheme.primary : null,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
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

typedef _Entry = ({PdfOutlineNode node, int depth});

/// The table of contents as a tree, with the section being read chosen, and
/// a box to find a section in a long one.
class _Contents extends StatefulWidget {
  const _Contents({
    required this.nodes,
    required this.page,
    required this.opened,
    required this.onDest,
  });

  final List<PdfOutlineNode> nodes;
  final int page;
  final Set<PdfOutlineNode> opened;
  final ValueChanged<PdfDest> onDest;

  /// As on Android (`ContentsTabs.findAbove`).
  static const findAbove = 20;

  @override
  State<_Contents> createState() => _ContentsState();
}

class _ContentsState extends State<_Contents> {
  final _scroll = ScrollController();
  final _find = TextEditingController();
  late List<PdfOutlineNode> _path = outlinePathTo(widget.nodes, widget.page);

  /// The chapter that was being read starts open; it isn't kept, as it's
  /// another one next time.
  late final _open = Set<PdfOutlineNode>.identity()
    ..addAll(widget.opened)
    ..addAll(_path);
  late final _searchable = outlineLength(widget.nodes) > _Contents.findAbove;

  @override
  void initState() {
    super.initState();
    _showHere();
  }

  @override
  void didUpdateWidget(_Contents old) {
    super.didUpdateWidget(old);
    if (old.page == widget.page) return;
    final path = outlinePathTo(widget.nodes, widget.page);
    if (identical(path.lastOrNull, _path.lastOrNull)) return;
    _path = path;
    _showHere();
  }

  @override
  void dispose() {
    _scroll.dispose();
    _find.dispose();
    super.dispose();
  }

  void _showHere() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!mounted || _find.text.trim().isNotEmpty) return;
    final here = _here;
    _reveal(
      _scroll,
      _shown().toList().indexWhere((e) => identical(e.node, here)),
      _extent,
    );
  });

  double get _extent => _lineHeight(context, 34);

  /// The section being read, or the closed one it's folded away in.
  PdfOutlineNode? get _here {
    for (final node in _path) {
      if (identical(node, _path.last) || !_open.contains(node)) return node;
    }
    return null;
  }

  Iterable<_Entry> _shown([List<PdfOutlineNode>? nodes, int depth = 0]) sync* {
    for (final node in nodes ?? widget.nodes) {
      yield (node: node, depth: depth);
      if (_open.contains(node)) yield* _shown(node.children, depth + 1);
    }
  }

  /// Every section with [words] in its name, closed chapters' too.
  Iterable<_Entry> _found(List<PdfOutlineNode> nodes, String words) sync* {
    for (final node in nodes) {
      if (node.dest != null && node.title.toLowerCase().contains(words)) {
        yield (node: node, depth: 0);
      }
      yield* _found(node.children, words);
    }
  }

  void _toggle(PdfOutlineNode node) => setState(() {
    if (_open.remove(node)) {
      widget.opened.remove(node);
    } else {
      _open.add(node);
      widget.opened.add(node);
    }
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final words = _find.text.trim().toLowerCase();
    final finding = words.isNotEmpty;
    final entries = (finding ? _found(widget.nodes, words) : _shown()).toList();
    final here = _here;
    // Without any arrows, no room for them.
    final flat = finding || widget.nodes.every((n) => n.children.isEmpty);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_searchable)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: TextField(
              controller: _find,
              onChanged: (_) => setState(() {}),
              style: const TextStyle(fontSize: 14, height: 20 / 14),
              decoration: windowsTextBox(
                context,
                hint: l10n.contentsFind,
                suffix: finding
                    ? _ClearButton(
                        tooltip: l10n.contentsFindStop,
                        onPressed: () => setState(_find.clear),
                      )
                    : null,
              ),
            ),
          ),
        if (finding && entries.isEmpty) _Empty(l10n.contentsFound(0)),
        Expanded(
          child: ListView.builder(
            controller: _scroll,
            padding: const EdgeInsets.only(bottom: 8),
            itemExtent: _extent,
            itemCount: entries.length,
            itemBuilder: (context, i) {
              final (:node, :depth) = entries[i];
              final open = _open.contains(node);
              final page = node.dest?.pageNumber;
              final parent = node.children.isNotEmpty;
              return _Line(
                chosen: !finding && identical(node, here),
                // Entries without a destination only group their sections.
                onTap: node.dest != null
                    ? () => widget.onDest(node.dest!)
                    : parent
                    ? () => _toggle(node)
                    : null,
                child: Row(
                  children: [
                    SizedBox(width: flat ? 12 : 4 + 16.0 * math.min(depth, 6)),
                    if (!flat)
                      parent
                          ? IconButton(
                              icon: Icon(
                                open
                                    ? WindowsIcons.chevronDown
                                    : WindowsIcons.chevronRight,
                                size: 14,
                                color: scheme.onSurfaceVariant,
                              ),
                              style: IconButton.styleFrom(
                                minimumSize: const Size.square(28),
                                padding: const EdgeInsets.all(4),
                              ),
                              tooltip: open
                                  ? l10n.contentsCollapse
                                  : l10n.contentsExpand,
                              onPressed: () => _toggle(node),
                            )
                          : const SizedBox(width: 28),
                    Expanded(
                      child: Text(
                        node.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (page != null)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: Text(
                          '$page',
                          style: TextStyle(
                            fontSize: 12,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// The ✕ in a text box.
class _ClearButton extends StatelessWidget {
  const _ClearButton({required this.tooltip, required this.onPressed});

  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    icon: const Icon(WindowsIcons.clear, size: 12),
    style: IconButton.styleFrom(minimumSize: const Size(28, 24)),
    tooltip: tooltip,
    onPressed: onPressed,
  );
}

/// The bookmarked pages, each with a small picture and the section it's in.
class _Bookmarks extends ConsumerWidget {
  const _Bookmarks({
    required this.document,
    required this.outline,
    required this.page,
    required this.onPage,
  });

  final OpenedDocument document;
  final List<PdfOutlineNode> outline;
  final int page;
  final ValueChanged<int> onPage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final provider = bookmarksProvider(document.hash);
    final pages = ref.watch(provider).value;
    if (pages == null) return const Center(child: CircularProgressIndicator());
    if (pages.isEmpty) return _Empty(l10n.readerNoBookmarks);
    final pdf = document.pdf.document;
    const picture = Size(36, 48);
    return ListView(
      padding: const EdgeInsets.only(bottom: 8),
      children: [
        for (final marked in pages)
          Stack(
            alignment: AlignmentDirectional.centerEnd,
            children: [
              _Line(
                chosen: marked == page,
                onTap: () => onPage(marked),
                child: Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(12, 6, 44, 6),
                  child: Row(
                    spacing: 12,
                    children: [
                      // One restored from a backup may be past the end.
                      if (marked <= pdf.pages.length)
                        PagePicture(
                          document: pdf,
                          pageNumber: marked,
                          size: picture,
                        )
                      else
                        SizedBox.fromSize(size: picture),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(l10n.bookmarkPage(marked)),
                            if (outlinePathTo(outline, marked).lastOrNull?.title
                                case final section?)
                              Text(
                                section,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 4),
                child: IconButton(
                  icon: const Icon(WindowsIcons.clear, size: 14),
                  tooltip: l10n.bookmarkRemove,
                  onPressed: () => ref.read(provider.notifier).remove(marked),
                ),
              ),
            ],
          ),
      ],
    );
  }
}

/// Small pictures of every page, two beside each other.
class _Pages extends StatefulWidget {
  const _Pages({
    required this.document,
    required this.page,
    required this.width,
    required this.onPage,
  });

  final OpenedDocument document;
  final int page;
  final double width;
  final ValueChanged<int> onPage;

  @override
  State<_Pages> createState() => _PagesState();
}

class _PagesState extends State<_Pages> {
  static const _gap = 8.0;

  double get _tile => (widget.width - _gap - 2 * _gap) / 2;

  double get _extent => _tile * 1.36 + _lineHeight(context, 24) + _gap;

  // The current page's row is at the top, so it's in sight at once.
  late final ScrollController _scroll;
  bool _made = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_made) return;
    _made = true;
    _scroll = ScrollController(
      initialScrollOffset: (widget.page - 1) ~/ 2 * _extent,
    );
  }

  @override
  void didUpdateWidget(_Pages old) {
    super.didUpdateWidget(old);
    if (old.page == widget.page) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _reveal(_scroll, (widget.page - 1) ~/ 2, _extent);
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final count = widget.document.pdf.pageCount;
    // Builds only the pages in sight.
    return GridView.builder(
      controller: _scroll,
      padding: const EdgeInsets.symmetric(horizontal: _gap),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: _gap,
        mainAxisExtent: _extent,
      ),
      itemCount: count,
      itemBuilder: (context, i) {
        final page = i + 1;
        final here = page == widget.page;
        return MergeSemantics(
          child: Semantics(
            button: true,
            selected: here,
            child: InkWell(
              onTap: () => widget.onPage(page),
              borderRadius: BorderRadius.circular(4),
              child: Column(
                children: [
                  Container(
                    height: _tile * 1.36,
                    alignment: Alignment.center,
                    padding: const EdgeInsets.all(4),
                    child: Container(
                      foregroundDecoration: here
                          ? BoxDecoration(
                              border: Border.all(
                                color: scheme.primary,
                                width: 2,
                              ),
                              borderRadius: BorderRadius.circular(
                                Tokens.space2,
                              ),
                            )
                          : null,
                      child: _FittedPage(document: widget.document, page: page),
                    ),
                  ),
                  SizedBox(
                    height: _lineHeight(context, 24),
                    child: Text(
                      '$page',
                      semanticsLabel: l10n.pageOfCount(page, count),
                      style: TextStyle(
                        fontSize: 12,
                        height: 16 / 12,
                        fontWeight: here ? FontWeight.w600 : null,
                        color: here
                            ? scheme.onSurface
                            : scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// A picture of [page] as large as fits, and no larger than the page's shape.
class _FittedPage extends StatelessWidget {
  const _FittedPage({required this.document, required this.page});

  final OpenedDocument document;
  final int page;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final pdf = document.pdf.document;
      final of = pdf.pages[page - 1];
      return PagePicture(
        document: pdf,
        pageNumber: page,
        size: applyBoxFit(
          BoxFit.contain,
          Size(of.width, of.height),
          constraints.biggest,
        ).destination,
      );
    },
  );
}

/// Find: the box, how many matches there are with Previous and Next, and a
/// list of them.
class WindowsFindPanel extends ConsumerWidget {
  const WindowsFindPanel({
    super.key,
    required this.box,
    required this.searcher,
    required this.onPrevious,
    required this.onNext,
    required this.onMatch,
    required this.onClose,
  });

  /// The text box (`ReaderSearchBar`).
  final Widget box;

  /// Replaced with the viewer; null until there's one.
  final ValueListenable<PdfTextSearcher?> searcher;
  final VoidCallback onPrevious;
  final VoidCallback onNext;

  /// Goes to a match, by its place in the list.
  final ValueChanged<int> onMatch;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _PanelTitle(
          l10n.readerFindTitle,
          buttons: [
            IconButton(
              icon: const Icon(WindowsIcons.clear, size: 14),
              tooltip: l10n.searchClose,
              onPressed: onClose,
            ),
          ],
        ),
        box,
        const SizedBox(height: 4),
        Expanded(
          child: ValueListenableBuilder(
            valueListenable: searcher,
            builder: (context, searcher, _) => searcher == null
                ? const SizedBox.shrink()
                : ListenableBuilder(
                    listenable: searcher,
                    builder: (context, _) => WindowsMatches(
                      status: describeSearch(
                        // The box says so when there's nothing to search.
                        searchable: true,
                        query: searcher.pattern?.toString() ?? '',
                        isSearching: searcher.isSearching,
                        matchCount: searcher.matches.length,
                        currentIndex: searcher.currentIndex,
                        limitReached: searcher.isResultLimitReached,
                      ),
                      matches: searcher.matches,
                      current: searcher.currentIndex,
                      onPrevious: onPrevious,
                      onNext: onNext,
                      onMatch: onMatch,
                    ),
                  ),
          ),
        ),
      ],
    );
  }
}

/// The matches of a search, under Find's box.
class WindowsMatches extends StatefulWidget {
  const WindowsMatches({
    super.key,
    required this.status,
    required this.matches,
    required this.current,
    required this.onPrevious,
    required this.onNext,
    required this.onMatch,
  });

  final SearchStatus status;
  final List<PdfPageTextRange> matches;
  final int? current;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final ValueChanged<int> onMatch;

  @override
  State<WindowsMatches> createState() => _WindowsMatchesState();
}

class _WindowsMatchesState extends State<WindowsMatches> {
  final _scroll = ScrollController();

  double get _extent => _lineHeight(context, 60) + 16;

  @override
  void didUpdateWidget(WindowsMatches old) {
    super.didUpdateWidget(old);
    final current = widget.current;
    if (current == null || current == old.current) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _reveal(_scroll, current, _extent);
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final said = switch (widget.status) {
      SearchIdle() || SearchUnavailable() => null,
      SearchRunning() => l10n.searchRunning,
      SearchNoMatches() => l10n.searchNoMatches,
      SearchMatches(:final current, :final total, more: false) =>
        l10n.searchPosition(current, total),
      SearchMatches(:final current, :final total) => l10n.searchPositionMore(
        current,
        total,
      ),
      SearchFound(:final total, more: false) => l10n.searchFound(total),
      SearchFound(:final total) => l10n.searchFoundMore(total),
    };
    if (said == null) return const SizedBox.shrink();
    final some = widget.matches.isNotEmpty;
    return Column(
      children: [
        Row(
          children: [
            const SizedBox(width: 10),
            Expanded(
              child: Semantics(
                liveRegion: true,
                child: Text(
                  said,
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
              ),
            ),
            IconButton(
              icon: const Icon(WindowsIcons.chevronUp, size: 16),
              tooltip: l10n.readerPreviousMatch,
              onPressed: some ? widget.onPrevious : null,
            ),
            IconButton(
              icon: const Icon(WindowsIcons.chevronDown, size: 16),
              tooltip: l10n.readerNextMatch,
              onPressed: some ? widget.onNext : null,
            ),
          ],
        ),
        Expanded(
          child: ListView.builder(
            controller: _scroll,
            padding: const EdgeInsets.only(bottom: 8),
            itemExtent: _extent,
            itemCount: widget.matches.length,
            itemBuilder: (context, i) {
              final match = widget.matches[i];
              final (:before, :found, :after) = matchInContext(
                match.pageText.fullText,
                match.start,
                match.end,
              );
              return _Line(
                chosen: i == widget.current,
                onTap: () => widget.onMatch(i),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(text: before),
                            TextSpan(
                              text: found,
                              style: const TextStyle(
                                // As it's marked on the page.
                                backgroundColor: Color(0xFFFFE680),
                                color: Colors.black,
                              ),
                            ),
                            TextSpan(text: after),
                          ],
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(height: 20 / 14),
                      ),
                      Text(
                        l10n.bookmarkPage(match.pageNumber),
                        style: TextStyle(
                          fontSize: 12,
                          height: 18 / 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// The name of a panel, and its buttons.
class _PanelTitle extends StatelessWidget {
  const _PanelTitle(this.text, {required this.buttons});

  final String text;
  final List<Widget> buttons;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.only(start: 6),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 40),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                text,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          ),
          ...buttons,
        ],
      ),
    ),
  );
}

/// The highlights, notes and drawings, on the right.
class WindowsAnnotations extends ConsumerStatefulWidget {
  const WindowsAnnotations({
    super.key,
    required this.document,
    required this.onSelect,
    required this.onExport,
  });

  final OpenedDocument document;
  final ValueChanged<AnnotationEntry> onSelect;

  /// Exports the ones shown.
  final void Function(AnnotationExportFormat, List<AnnotationEntry>) onExport;

  @override
  ConsumerState<WindowsAnnotations> createState() => _WindowsAnnotationsState();
}

class _WindowsAnnotationsState extends ConsumerState<WindowsAnnotations> {
  /// The kind or the colour (by name) shown; null for all.
  Object? _only;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final rows = ref.watch(annotationsProvider(widget.document.hash)).value;
    final all = rows == null ? null : annotationEntries(rows);
    // Notes all have the same colour, which can't be changed.
    String? colourOf(AnnotationEntry e) =>
        e.kind == AnnotationKind.note ? null : colourName(l10n, Color(e.color));
    bool shows(AnnotationEntry e, Object only) =>
        e.kind == only || colourOf(e) == only;
    // One whose last mark was deleted: show them all again.
    final only = _only;
    final filter = only != null && (all?.any((e) => shows(e, only)) ?? false)
        ? only
        : null;
    final shown = [
      for (final e in all ?? const <AnnotationEntry>[])
        if (filter == null || shows(e, filter)) e,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _PanelTitle(
          l10n.annotationsTitle,
          buttons: [
            if (all != null && all.isNotEmpty) ...[
              _filterButton(l10n, all, filter, colourOf),
              _exportButton(l10n, shown),
            ],
          ],
        ),
        Expanded(
          child: all == null
              ? const Center(child: CircularProgressIndicator())
              : all.isEmpty
              ? _Empty(l10n.readerNoAnnotations)
              : ListView.separated(
                  padding: const EdgeInsets.only(bottom: 8),
                  itemCount: shown.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 6),
                  itemBuilder: (context, i) => _AnnotationCard(
                    entry: shown[i],
                    onTap: () => widget.onSelect(shown[i]),
                  ),
                ),
        ),
      ],
    );
  }

  Widget _filterButton(
    AppLocalizations l10n,
    List<AnnotationEntry> all,
    Object? filter,
    String? Function(AnnotationEntry) colourOf,
  ) {
    final kinds = [
      for (final kind in AnnotationKind.values)
        if (all.any((e) => e.kind == kind)) kind,
    ];
    final colours = <String, Color>{
      for (final e in all) ?colourOf(e): Color(e.color),
    };
    MenuItemButton item(Object? only, String name, [Color? colour]) =>
        MenuItemButton(
          leadingIcon: SizedBox(
            width: 20,
            child: only == filter
                ? const Icon(WindowsIcons.check, size: 16)
                : null,
          ),
          trailingIcon: colour == null ? null : _Dot(colour),
          onPressed: () => setState(() => _only = only),
          child: Semantics(selected: only == filter, child: Text(name)),
        );
    return MenuAnchor(
      menuChildren: [
        item(null, l10n.annotationsFilterAll),
        for (final kind in kinds)
          item(kind, switch (kind) {
            AnnotationKind.highlight => l10n.annotationsFilterHighlights,
            AnnotationKind.underline => l10n.annotationsFilterUnderlines,
            AnnotationKind.strikeout => l10n.annotationsFilterStrikeouts,
            AnnotationKind.note => l10n.annotationsFilterNotes,
            AnnotationKind.ink => l10n.annotationsFilterDrawings,
          }),
        if (colours.length > 1) ...[
          const Divider(height: 9),
          for (final MapEntry(key: name, value: colour) in colours.entries)
            item(name, name, colour),
        ],
      ],
      builder: (context, menu, _) => IconButton(
        isSelected: filter != null,
        icon: const Icon(WindowsIcons.filter, size: 18),
        tooltip: l10n.readerFilter,
        onPressed: () => menu.isOpen ? menu.close() : menu.open(),
      ),
    );
  }

  Widget _exportButton(AppLocalizations l10n, List<AnnotationEntry> shown) {
    MenuItemButton item(
      IconData icon,
      String name,
      AnnotationExportFormat format,
    ) => MenuItemButton(
      leadingIcon: Icon(icon),
      onPressed: () => widget.onExport(format, shown),
      child: Text(name),
    );
    return MenuAnchor(
      menuChildren: [
        item(
          WindowsIcons.download,
          l10n.annotationsSaveMarkdown,
          AnnotationExportFormat.markdown,
        ),
        item(
          WindowsIcons.share,
          l10n.annotationsShareText,
          AnnotationExportFormat.text,
        ),
        item(
          WindowsIcons.pdf,
          l10n.annotatedCopyMenu,
          AnnotationExportFormat.pdf,
        ),
      ],
      builder: (context, menu, _) => IconButton(
        icon: const Icon(WindowsIcons.download, size: 18),
        tooltip: l10n.annotationsExport,
        onPressed: () => menu.isOpen ? menu.close() : menu.open(),
      ),
    );
  }
}

class _AnnotationCard extends StatelessWidget {
  const _AnnotationCard({required this.entry, required this.onTap});

  final AnnotationEntry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final AnnotationEntry(:quote, :note) = entry;
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: WindowsCard(
          onTap: onTap,
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 10,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: _Dot(Color(entry.color)),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 2,
                  children: [
                    if (quote != null)
                      Text(
                        quoted(l10n, quote),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                      ),
                    if (note != null)
                      Text(
                        note,
                        maxLines: 4,
                        overflow: TextOverflow.ellipsis,
                        style: quote == null
                            ? null
                            : TextStyle(color: scheme.onSurfaceVariant),
                      ),
                    Text(
                      l10n.readerAnnotationWhere(
                        annotationKindName(l10n, entry.kind),
                        entry.page,
                      ),
                      style: TextStyle(
                        fontSize: 12,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot(this.colour);

  final Color colour;

  @override
  Widget build(BuildContext context) => Container(
    width: 12,
    height: 12,
    decoration: BoxDecoration(
      color: colour,
      shape: BoxShape.circle,
      border: Border.all(color: Theme.of(context).colorScheme.outline),
    ),
  );
}
