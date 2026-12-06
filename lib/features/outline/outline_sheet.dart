import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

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

/// An annotation: show [area] (PDF coordinates) on [page].
class GoToAnnotation extends ContentsChoice {
  const GoToAnnotation(this.page, this.area);
  final int page;
  final PdfRect area;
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
  ContentsTab initialTab = ContentsTab.contents,
}) => showModalBottomSheet<ContentsChoice>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (context) => SizedBox(
    // Tall enough for a long outline; each tab scrolls on its own.
    height: MediaQuery.sizeOf(context).height * 0.7,
    child: ContentsTabs(
      outline: outline,
      documentHash: documentHash,
      initialTab: initialTab,
      onChoose: (choice) => Navigator.of(context).pop(choice),
    ),
  ),
);

class ContentsTabs extends StatelessWidget {
  const ContentsTabs({
    super.key,
    required this.outline,
    required this.documentHash,
    required this.onChoose,
    this.initialTab = ContentsTab.contents,
  });

  final Future<List<PdfOutlineNode>> outline;
  final String documentHash;
  final ValueChanged<ContentsChoice> onChoose;
  final ContentsTab initialTab;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final mark = PageWickDecor.of(context).progressFill;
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
                  onSelect: (entry) =>
                      onChoose(GoToAnnotation(entry.page, entry.area)),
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
  const OutlineList({super.key, required this.nodes, required this.onSelect});

  final List<PdfOutlineNode> nodes;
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
    return ListView(
      padding: const EdgeInsets.only(top: Tokens.space2),
      children: [
        for (final node in nodes)
          _OutlineTile(node: node, depth: 0, onSelect: onSelect),
      ],
    );
  }
}

class _OutlineTile extends StatefulWidget {
  const _OutlineTile({
    required this.node,
    required this.depth,
    required this.onSelect,
  });

  final PdfOutlineNode node;
  final int depth;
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(
          contentPadding: EdgeInsetsDirectional.only(
            start: Tokens.space2 + widget.depth * Tokens.space6,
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
              : const SizedBox(width: 48),
          title: Text(node.title),
          trailing: page == null ? null : Text('$page'),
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
              onSelect: widget.onSelect,
            ),
      ],
    );
  }
}
