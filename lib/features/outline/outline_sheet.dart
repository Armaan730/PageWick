import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../app/theme/tokens.dart';
import '../../l10n/app_localizations.dart';

/// Shows the table of contents as a bottom sheet. Returns the chosen entry,
/// or null when the sheet is closed.
Future<PdfOutlineNode?> showOutlineSheet(
  BuildContext context, {
  required Future<List<PdfOutlineNode>> outline,
}) => showModalBottomSheet<PdfOutlineNode>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (context) => DraggableScrollableSheet(
    expand: false,
    initialChildSize: 0.6,
    maxChildSize: 0.95,
    builder: (context, scrollController) => FutureBuilder(
      future: outline,
      builder: (context, snapshot) => switch (snapshot) {
        AsyncSnapshot(:final data?) => OutlineList(
          nodes: data,
          scrollController: scrollController,
          onSelect: (node) => Navigator.of(context).pop(node),
        ),
        // A broken outline is treated like a missing one.
        AsyncSnapshot(hasError: true) => OutlineList(
          nodes: const [],
          scrollController: scrollController,
          onSelect: (_) {},
        ),
        _ => const Center(child: CircularProgressIndicator()),
      },
    ),
  ),
);

/// The outline as an expandable tree. Tapping an entry selects it; the arrow
/// beside an entry with sub-entries shows or hides them.
class OutlineList extends StatelessWidget {
  const OutlineList({
    super.key,
    required this.nodes,
    required this.onSelect,
    this.scrollController,
  });

  final List<PdfOutlineNode> nodes;
  final ValueChanged<PdfOutlineNode> onSelect;
  final ScrollController? scrollController;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return ListView(
      controller: scrollController,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            Tokens.space4,
            0,
            Tokens.space4,
            Tokens.space2,
          ),
          child: Text(l10n.contentsTitle, style: theme.textTheme.titleLarge),
        ),
        if (nodes.isEmpty)
          Padding(
            padding: const EdgeInsets.all(Tokens.space4),
            child: Text(l10n.contentsEmpty),
          )
        else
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
