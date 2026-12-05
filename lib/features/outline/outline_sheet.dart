import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';
import '../../l10n/app_localizations.dart';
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

/// The table of contents and the bookmarks, as two tabs in a bottom sheet.
/// Returns what was chosen, or null when the sheet is closed.
Future<ContentsChoice?> showContentsSheet(
  BuildContext context, {
  required Future<List<PdfOutlineNode>> outline,
  required String documentHash,
  bool startOnBookmarks = false,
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
      startOnBookmarks: startOnBookmarks,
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
    this.startOnBookmarks = false,
  });

  final Future<List<PdfOutlineNode>> outline;
  final String documentHash;
  final ValueChanged<ContentsChoice> onChoose;
  final bool startOnBookmarks;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final mark = PageWickDecor.of(context).progressFill;
    return DefaultTabController(
      length: 2,
      initialIndex: startOnBookmarks ? 1 : 0,
      child: Column(
        children: [
          // The theme's tabs are drawn for the green frame; these sit on
          // the sheet's paper, so take the paper's colours.
          TabBar(
            labelColor: scheme.onSurface,
            unselectedLabelColor: scheme.onSurfaceVariant,
            indicator: UnderlineTabIndicator(
              borderSide: BorderSide(color: mark, width: 2),
            ),
            dividerColor: scheme.outlineVariant,
            overlayColor: WidgetStatePropertyAll(
              scheme.onSurface.withValues(alpha: 0.08),
            ),
            tabs: [
              Tab(text: l10n.contentsTitle),
              Tab(text: l10n.bookmarksTitle),
            ],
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
              ],
            ),
          ),
        ],
      ),
    );
  }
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
