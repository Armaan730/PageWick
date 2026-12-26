import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../app/parts/shape_badge.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';
import '../../l10n/app_localizations.dart';

/// The section [page] is in: the last one to start at or before it, after
/// the sections it's part of. Empty before the first.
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

/// How many pages of [section] come after [page]: up to where the next
/// section that isn't part of it starts, or the end of the PDF.
@visibleForTesting
int sectionPagesLeft(
  List<PdfOutlineNode> nodes,
  PdfOutlineNode section, {
  required int page,
  required int pageCount,
}) {
  var next = pageCount + 1;
  void look(List<PdfOutlineNode> nodes) {
    for (final node in nodes) {
      if (identical(node, section)) continue;
      final start = node.dest?.pageNumber;
      if (start != null && start > page) next = math.min(next, start);
      look(node.children);
    }
  }

  look(nodes);
  return math.max(0, next - 1 - page);
}

/// The outline as a tree. Tapping an entry selects it; the arrow beside an
/// entry with sections of its own shows or hides them. A chapter whose
/// sections are shown is a card with them, so they're seen to belong
/// together.
///
/// It opens with the chapter being read open and its section in sight.
class OutlineList extends StatefulWidget {
  const OutlineList({
    super.key,
    required this.nodes,
    required this.currentPage,
    required this.pageCount,
    required this.opened,
    required this.onSelect,
  });

  final List<PdfOutlineNode> nodes;

  /// The section holding this page stands out.
  final int currentPage;
  final int pageCount;

  /// The entries the reader has opened, kept by the caller so they're still
  /// open the next time. By identity: two entries may say the same. The
  /// chapter being read isn't added: it's another one next time.
  final Set<PdfOutlineNode> opened;
  final ValueChanged<PdfOutlineNode> onSelect;

  @override
  State<OutlineList> createState() => _OutlineListState();
}

typedef _Entry = ({PdfOutlineNode node, int depth});

class _OutlineListState extends State<OutlineList> {
  final _scroll = ScrollController();

  /// On the entry that stands out, once it's built.
  final _hereKey = GlobalKey();

  late final _path = outlinePathTo(widget.nodes, widget.currentPage);
  late final _open = Set<PdfOutlineNode>.identity()
    ..addAll(widget.opened)
    ..addAll(_path);

  /// No entry has sections of its own, so none needs room for an arrow.
  late final _flat = widget.nodes.every((n) => n.children.isEmpty);

  @override
  void initState() {
    super.initState();
    if (_here case final here?) {
      final entries = [for (final node in widget.nodes) ..._shown(node)];
      final index = entries.indexWhere((e) => identical(e.node, here));
      _showHere(index / entries.length);
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// The section being read, or the closed one it's folded away in.
  PdfOutlineNode? get _here {
    for (final node in _path) {
      if (identical(node, _path.last) || !_open.contains(node)) return node;
    }
    return null;
  }

  /// [node] and what's shown under it.
  Iterable<_Entry> _shown(PdfOutlineNode node, [int depth = 0]) sync* {
    yield (node: node, depth: depth);
    if (!_open.contains(node)) return;
    for (final child in node.children) {
      yield* _shown(child, depth + 1);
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

  /// Scrolls to the entry [part] of the way down. Entries differ in height
  /// and are built only near the screen, so far down a long list it's found
  /// in a few guesses, each from what the last one built.
  void _showHere(double part, {int guesses = 8}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      if (_hereKey.currentContext case final here?) {
        Scrollable.ensureVisible(here, alignment: 0.3);
        return;
      }
      if (guesses == 0) return;
      final position = _scroll.position;
      final whole = position.maxScrollExtent + position.viewportDimension;
      final guess = whole * part - position.viewportDimension * 0.3;
      _scroll.jumpTo(guess.clamp(0, position.maxScrollExtent));
      _showHere(part, guesses: guesses - 1);
      WidgetsBinding.instance.scheduleFrame();
    });
  }

  @override
  Widget build(BuildContext context) {
    final here = _here;
    Widget list(List<_Entry> entries, {bool card = false}) =>
        SliverList.builder(
          itemCount: entries.length,
          itemBuilder: (context, i) => _tile(entries[i], here, card: card),
        );

    // Only what's near the screen is built, so an open chapter is a piece of
    // the list with a card behind it, not one tall widget.
    final pieces = <Widget>[];
    var closed = <_Entry>[];
    void endClosed() {
      if (closed.isEmpty) return;
      pieces.add(list(closed));
      closed = [];
    }

    for (final node in widget.nodes) {
      if (node.children.isEmpty || !_open.contains(node)) {
        closed.add((node: node, depth: 0));
        continue;
      }
      endClosed();
      pieces.add(
        SliverPadding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          sliver: DecoratedSliver(
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainer,
              borderRadius: BorderRadius.circular(32),
            ),
            sliver: SliverPadding(
              padding: const EdgeInsets.symmetric(vertical: _cardInset),
              sliver: list([..._shown(node)], card: true),
            ),
          ),
        ),
      );
    }
    endClosed();
    return CustomScrollView(
      controller: _scroll,
      slivers: [
        for (final piece in pieces)
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: Tokens.space2),
            sliver: piece,
          ),
        const SliverToBoxAdapter(child: SizedBox(height: Tokens.space4)),
      ],
    );
  }

  /// Between a card's edge and the entry that stands out on it.
  static const _cardInset = 6.0;

  Widget _tile(_Entry entry, PdfOutlineNode? hereNode, {required bool card}) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final (:node, :depth) = entry;
    final hasChildren = node.children.isNotEmpty;
    final open = hasChildren && _open.contains(node);
    final here = identical(node, hereNode);
    final page = node.dest?.pageNumber;
    final onHere = theme.colorScheme.onPrimaryContainer;
    final inset = here && card ? _cardInset : 0.0;
    final tile = ListTile(
      key: here ? _hereKey : null,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(here ? 32 : 24),
      ),
      selected: here,
      selectedColor: onHere,
      selectedTileColor: theme.colorScheme.primaryContainer,
      minTileHeight: here ? 84 : null,
      titleAlignment: here ? ListTileTitleAlignment.center : null,
      contentPadding: EdgeInsetsDirectional.only(
        start: (_flat ? 20 : 0) + depth * Tokens.space6 - inset + _cardInset,
        end: here ? Tokens.space3 : Tokens.space4,
      ),
      horizontalTitleGap: _flat ? null : 0,
      leading: hasChildren
          ? IconButton(
              icon: Icon(open ? Icons.expand_more : Icons.chevron_right),
              tooltip: open ? l10n.contentsCollapse : l10n.contentsExpand,
              onPressed: () => _toggle(node),
            )
          : _flat
          ? null
          : const SizedBox(width: 48),
      title: Text(
        node.title,
        style: here
            ? theme.textTheme.titleLarge?.copyWith(
                fontSize: 19,
                height: 23 / 19,
                color: onHere,
              )
            : open
            ? const TextStyle(fontWeight: FontWeight.w700)
            : null,
      ),
      subtitle: here ? Text(_hereLine(l10n, node)) : null,
      trailing: page == null
          ? null
          : here
          ? _PageBadge(page)
          : Text('$page', style: const TextStyle(fontSize: 16)),
      // Entries without a destination only group their sections.
      onTap: node.dest == null
          ? (hasChildren ? () => _toggle(node) : null)
          : () => widget.onSelect(node),
    );
    // Its own Material: on the sheet's, the card would cover the ripple.
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: inset),
      child: Material(type: MaterialType.transparency, child: tile),
    );
  }

  String _hereLine(AppLocalizations l10n, PdfOutlineNode here) {
    final page = widget.currentPage;
    final left = sectionPagesLeft(
      widget.nodes,
      here,
      page: page,
      pageCount: widget.pageCount,
    );
    return here.dest?.pageNumber == page
        ? l10n.contentsHere(left)
        : l10n.contentsHereLater(left, page);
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

/// How many entries [nodes] has, at every depth.
int outlineLength(List<PdfOutlineNode> nodes) =>
    nodes.fold(0, (sum, node) => sum + 1 + outlineLength(node.children));

/// The sections whose name has [query] in it, closed chapters' too, each with
/// the one it's part of.
class FoundSections extends StatelessWidget {
  const FoundSections({
    super.key,
    required this.nodes,
    required this.query,
    required this.onSelect,
  });

  final List<PdfOutlineNode> nodes;

  /// Not empty.
  final String query;
  final ValueChanged<PdfOutlineNode> onSelect;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final decor = PageWickDecor.of(context);
    final words = RegExp(
      RegExp.escape(query),
      caseSensitive: false,
      unicode: true,
    );
    final found = <({PdfOutlineNode node, PdfOutlineNode? parent})>[];
    void look(List<PdfOutlineNode> nodes, PdfOutlineNode? parent) {
      for (final node in nodes) {
        // One without a destination has nowhere to go to.
        if (node.dest != null && words.hasMatch(node.title)) {
          found.add((node: node, parent: parent));
        }
        look(node.children, node);
      }
    }

    look(nodes, null);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: Tokens.space6,
            vertical: Tokens.space1,
          ),
          child: Semantics(
            liveRegion: true,
            child: Text(
              l10n.contentsFound(found.length),
              style: TextStyle(
                fontSize: 15,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(
              Tokens.space2,
              0,
              Tokens.space2,
              Tokens.space4,
            ),
            itemCount: found.length,
            itemBuilder: (context, i) {
              final (:node, :parent) = found[i];
              return ListTile(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(24),
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: Tokens.space4,
                ),
                title: Text.rich(
                  TextSpan(
                    children: _marked(
                      node.title,
                      words,
                      TextStyle(
                        backgroundColor: decor.badge,
                        color: decor.onBadge,
                      ),
                    ),
                  ),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: parent == null
                    ? null
                    : Text(l10n.contentsFoundIn(parent.title)),
                trailing: Text(
                  '${node.dest!.pageNumber}',
                  style: const TextStyle(fontSize: 16),
                ),
                onTap: () => onSelect(node),
              );
            },
          ),
        ),
      ],
    );
  }

  /// [title] with every match of [words] in [style].
  static List<TextSpan> _marked(String title, RegExp words, TextStyle style) {
    final spans = <TextSpan>[];
    var from = 0;
    for (final match in words.allMatches(title)) {
      spans
        ..add(TextSpan(text: title.substring(from, match.start)))
        ..add(TextSpan(text: match[0], style: style));
      from = match.end;
    }
    return spans..add(TextSpan(text: title.substring(from)));
  }
}
