import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../app/parts/floating_panel.dart';
import '../../app/parts/joined_buttons.dart';
import '../../app/parts/large_app_bar.dart' show isShortScreen;
import '../../app/parts/shape_badge.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';
import '../../l10n/app_localizations.dart';
import '../annotations/annotation_list.dart';
import '../annotations/annotations_panel.dart';
import '../bookmarks/bookmarks_list.dart';

/// What the reader should go to, chosen in the contents sheet.
sealed class ContentsChoice {
  const ContentsChoice();
}

/// An entry in the table of contents.
class GoToDest extends ContentsChoice {
  const GoToDest(this.dest);
  final PdfDest dest;
}

/// A bookmarked page.
class GoToBookmark extends ContentsChoice {
  const GoToBookmark(this.page);
  final int page;
}

/// An annotation: show its area on its page.
class GoToAnnotation extends ContentsChoice {
  const GoToAnnotation(this.entry);
  final AnnotationEntry entry;
}

/// Hand out [entries] (the annotations shown in the list) as [format].
class ExportAnnotations extends ContentsChoice {
  const ExportAnnotations(this.format, this.entries);
  final AnnotationExportFormat format;
  final List<AnnotationEntry> entries;
}

/// The tabs of the contents sheet.
enum ContentsTab { contents, bookmarks, annotations }

/// The table of contents, the bookmarks and the annotations, as tabs in a
/// bottom sheet. Returns what was chosen, or null when the sheet is closed.
Future<ContentsChoice?> showContentsSheet(
  BuildContext context, {
  required Future<List<PdfOutlineNode>> outline,
  required String documentHash,
  required int currentPage,
  ContentsTab initialTab = ContentsTab.contents,
}) {
  final floating = PageWickDecor.of(context).floatingBars;
  Widget sheet(BuildContext context) => SizedBox(
    // Tall enough for a long outline; each tab scrolls on its own.
    height:
        MediaQuery.sizeOf(context).height *
        (!floating
            ? 0.7
            : isShortScreen(context)
            ? 1
            : 0.8),
    child: ContentsTabs(
      outline: outline,
      documentHash: documentHash,
      currentPage: currentPage,
      initialTab: initialTab,
      onChoose: (choice) => Navigator.of(context).pop(choice),
    ),
  );
  if (floating) {
    return showFloatingSheet<ContentsChoice>(context, builder: sheet);
  }
  return showModalBottomSheet<ContentsChoice>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: sheet,
  );
}

class ContentsTabs extends StatelessWidget {
  const ContentsTabs({
    super.key,
    required this.outline,
    required this.documentHash,
    required this.currentPage,
    required this.onChoose,
    this.initialTab = ContentsTab.contents,
  });

  final Future<List<PdfOutlineNode>> outline;
  final String documentHash;

  /// The page being read, whose section stands out where bars float.
  final int currentPage;
  final ValueChanged<ContentsChoice> onChoose;
  final ContentsTab initialTab;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final decor = PageWickDecor.of(context);
    final mark = decor.progressFill;
    final labels = [
      l10n.contentsTitle,
      l10n.bookmarksTitle,
      l10n.annotationsTitle,
    ];
    return DefaultTabController(
      length: labels.length,
      initialIndex: initialTab.index,
      child: Column(
        children: [
          // The theme's tabs are drawn for the green frame; these sit on
          // the sheet's paper, so take the paper's colours.
          if (decor.floatingBars)
            _SheetTop(labels: labels)
          else
            LayoutBuilder(
              builder: (context, constraints) {
                // Equal tabs while the names fit; with large text they scroll
                // rather than cut a name off.
                final fit = _labelsFit(context, labels, constraints.maxWidth);
                return TabBar(
                  isScrollable: !fit,
                  tabAlignment: fit ? TabAlignment.fill : TabAlignment.start,
                  labelColor: scheme.onSurface,
                  unselectedLabelColor: scheme.onSurfaceVariant,
                  indicator: UnderlineTabIndicator(
                    borderSide: BorderSide(color: mark, width: 2),
                  ),
                  dividerColor: scheme.outlineVariant,
                  overlayColor: WidgetStatePropertyAll(
                    scheme.onSurface.withValues(alpha: 0.08),
                  ),
                  tabs: [for (final label in labels) Tab(text: label)],
                );
              },
            ),
          Expanded(
            child: TabBarView(
              children: [
                FutureBuilder(
                  future: outline,
                  builder: (context, snapshot) => switch (snapshot) {
                    AsyncSnapshot(:final data?) => OutlineList(
                      nodes: data,
                      currentPage: decor.floatingBars ? currentPage : null,
                      onSelect: (node) => onChoose(GoToDest(node.dest!)),
                    ),
                    // A broken outline is treated like a missing one.
                    AsyncSnapshot(hasError: true) => OutlineList(
                      nodes: const [],
                      onSelect: (_) {},
                    ),
                    _ => const Center(child: CircularProgressIndicator()),
                  },
                ),
                BookmarksList(
                  documentHash: documentHash,
                  onSelect: (page) => onChoose(GoToBookmark(page)),
                ),
                AnnotationsList(
                  documentHash: documentHash,
                  onSelect: (entry) => onChoose(GoToAnnotation(entry)),
                  onExport: (format, entries) =>
                      onChoose(ExportAnnotations(format, entries)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Where bars float: a large heading with Close, and the tabs as joined
/// buttons.
class _SheetTop extends StatelessWidget {
  const _SheetTop({required this.labels});

  final List<String> labels;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tabs = DefaultTabController.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        Tokens.space4,
        Tokens.space4,
        Tokens.space4,
        Tokens.space2,
      ),
      child: Column(
        spacing: Tokens.space3,
        children: [
          Row(
            children: [
              const SizedBox(width: 6),
              Expanded(
                child: Semantics(
                  header: true,
                  namesRoute: true,
                  child: Text(
                    l10n.contentsTitle,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontSize: 26,
                      height: 30 / 26,
                      letterSpacing: -0.5,
                    ),
                  ),
                ),
              ),
              IconButtonTheme(
                data: roundButtons(context),
                child: IconButton(
                  icon: const Icon(Icons.close),
                  tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ),
            ],
          ),
          ListenableBuilder(
            listenable: tabs,
            builder: (context, _) => JoinedButtons(
              fill: true,
              choices: [for (final (i, label) in labels.indexed) (i, label)],
              chosen: tabs.index,
              onChosen: tabs.animateTo,
            ),
          ),
        ],
      ),
    );
  }
}

/// Whether every tab name fits in an equal share of [width].
bool _labelsFit(BuildContext context, List<String> labels, double width) {
  final theme = Theme.of(context);
  final style =
      theme.tabBarTheme.labelStyle ??
      theme.textTheme.titleSmall ??
      const TextStyle();
  final scaler = MediaQuery.textScalerOf(context);
  const padding = 2 * 16.0; // a tab's own padding, each side
  final share = width / labels.length;
  return labels.every((label) {
    final painter = TextPainter(
      text: TextSpan(text: label, style: style),
      textDirection: Directionality.of(context),
      textScaler: scaler,
      maxLines: 1,
    )..layout();
    final fits = painter.width + padding <= share;
    painter.dispose();
    return fits;
  });
}

/// The outline as an expandable tree. Tapping an entry selects it; the arrow
/// beside an entry with sub-entries shows or hides them.
class OutlineList extends StatelessWidget {
  const OutlineList({
    super.key,
    required this.nodes,
    this.currentPage,
    required this.onSelect,
  });

  final List<PdfOutlineNode> nodes;

  /// The section holding this page stands out; none does when null.
  final int? currentPage;
  final ValueChanged<PdfOutlineNode> onSelect;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (nodes.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(Tokens.space4),
        child: Text(l10n.contentsEmpty),
      );
    }
    final page = currentPage;
    final reading = page == null
        ? null
        : _Reading(
            page,
            outlinePathTo(nodes, page),
            flat: nodes.every((n) => n.children.isEmpty),
          );
    return ListView(
      padding: reading == null
          ? const EdgeInsets.only(top: Tokens.space2)
          : const EdgeInsets.fromLTRB(
              Tokens.space3,
              0,
              Tokens.space3,
              Tokens.space4,
            ),
      children: [
        for (final node in nodes)
          _OutlineTile(
            node: node,
            depth: 0,
            reading: reading,
            onSelect: onSelect,
          ),
      ],
    );
  }
}

/// The section [page] is in: the last one to start at or before it, after
/// the sections it's part of. Empty before the first.
@visibleForTesting
List<PdfOutlineNode> outlinePathTo(List<PdfOutlineNode> nodes, int page) {
  var best = const <PdfOutlineNode>[];
  var bestPage = 0;
  void look(List<PdfOutlineNode> nodes, List<PdfOutlineNode> parents) {
    for (final node in nodes) {
      final path = [...parents, node];
      final start = node.dest?.pageNumber;
      if (start != null && start <= page && start >= bestPage) {
        best = path;
        bestPage = start;
      }
      look(node.children, path);
    }
  }

  look(nodes, const []);
  return best;
}

/// The page being read, and the section it's in.
class _Reading {
  const _Reading(this.page, this.path, {required this.flat});

  final int page;
  final List<PdfOutlineNode> path;

  /// No section has sections of its own, so none needs room for an arrow.
  final bool flat;
}

class _OutlineTile extends StatefulWidget {
  const _OutlineTile({
    required this.node,
    required this.depth,
    required this.reading,
    required this.onSelect,
  });

  final PdfOutlineNode node;
  final int depth;

  /// Null where nothing stands out.
  final _Reading? reading;
  final ValueChanged<PdfOutlineNode> onSelect;

  @override
  State<_OutlineTile> createState() => _OutlineTileState();
}

class _OutlineTileState extends State<_OutlineTile> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final node = widget.node;
    final hasChildren = node.children.isNotEmpty;
    final page = node.dest?.pageNumber;
    final reading = widget.reading;
    // The section being read, or the one it's folded away in.
    final here =
        reading != null &&
        reading.path.contains(node) &&
        (reading.path.last == node || !_expanded);
    final theme = Theme.of(context);
    final onCard = theme.colorScheme.onPrimaryContainer;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(
          shape: reading == null
              ? null
              : RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(here ? 32 : 24),
                ),
          selected: here,
          selectedColor: onCard,
          selectedTileColor: theme.colorScheme.primaryContainer,
          minTileHeight: here ? 84 : null,
          titleAlignment: here ? ListTileTitleAlignment.center : null,
          contentPadding: EdgeInsetsDirectional.only(
            start:
                (reading?.flat ?? false ? 20 : Tokens.space2) +
                widget.depth * Tokens.space6,
            end: Tokens.space4,
          ),
          leading: hasChildren
              ? IconButton(
                  icon: Icon(
                    _expanded ? Icons.expand_more : Icons.chevron_right,
                  ),
                  tooltip: _expanded
                      ? l10n.contentsCollapse
                      : l10n.contentsExpand,
                  onPressed: () => setState(() => _expanded = !_expanded),
                )
              : reading?.flat ?? false
              ? null
              : const SizedBox(width: 48),
          title: Text(
            node.title,
            style: here
                ? theme.textTheme.titleLarge?.copyWith(
                    fontSize: 19,
                    height: 23 / 19,
                    color: onCard,
                  )
                : null,
          ),
          subtitle: here
              ? Text(
                  page == reading.page
                      ? l10n.contentsHere
                      : l10n.contentsHereLater(reading.page),
                )
              : null,
          trailing: page == null
              ? null
              : here
              ? _PageBadge(page)
              : Text(
                  '$page',
                  style: reading == null ? null : const TextStyle(fontSize: 16),
                ),
          // Entries without a destination only group their sub-entries.
          onTap: node.dest == null
              ? (hasChildren
                    ? () => setState(() => _expanded = !_expanded)
                    : null)
              : () => widget.onSelect(node),
        ),
        if (_expanded)
          for (final child in node.children)
            _OutlineTile(
              node: child,
              depth: widget.depth + 1,
              reading: reading,
              onSelect: widget.onSelect,
            ),
      ],
    );
  }
}

/// The page number of the section being read, on honey.
class _PageBadge extends StatelessWidget {
  const _PageBadge(this.page);

  final int page;

  @override
  Widget build(BuildContext context) {
    final decor = PageWickDecor.of(context);
    return Container(
      width: 56,
      height: 56,
      padding: const EdgeInsets.all(10),
      alignment: Alignment.center,
      decoration: ShapeDecoration(color: decor.barMark, shape: cookieShape()),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          '$page',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: decor.onBarMark,
          ),
        ),
      ),
    );
  }
}
