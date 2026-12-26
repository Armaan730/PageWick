import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart' show PdfOutlineNode;

import '../../app/parts/pop.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';
import '../../l10n/app_localizations.dart';
import '../opening/open_document.dart';
import '../outline/outline_list.dart';
import '../outline/page_picture.dart';
import 'bookmarks_controller.dart';

/// The Bookmarks tab of the contents sheet: each page with a small picture
/// and the section it's in. Tapping a page goes there; the icon beside it
/// removes the bookmark. A removed bookmark stays listed, with an empty
/// icon, until the sheet closes, so a slip can be undone by tapping it again.
class BookmarksList extends ConsumerStatefulWidget {
  const BookmarksList({
    super.key,
    required this.document,
    required this.outline,
    required this.currentPage,
    required this.onSelect,
  });

  final OpenedDocument document;

  /// Where the sections' names come from; may be empty.
  final List<PdfOutlineNode> outline;

  /// Its bookmark, if it has one, stands out.
  final int currentPage;
  final ValueChanged<int> onSelect;

  @override
  ConsumerState<BookmarksList> createState() => _BookmarksListState();
}

class _BookmarksListState extends ConsumerState<BookmarksList> {
  /// Every page bookmarked while the sheet has been open.
  final _shown = <int>{};

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final provider = bookmarksProvider(widget.document.hash);
    final pages = ref.watch(provider).value;
    if (pages == null) {
      return const Center(child: CircularProgressIndicator());
    }
    _shown.addAll(pages);
    if (_shown.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(Tokens.space4),
        child: Text(l10n.bookmarksEmpty),
      );
    }
    final sorted = _shown.toList()..sort();
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(
        Tokens.space2,
        0,
        Tokens.space2,
        Tokens.space4,
      ),
      itemCount: sorted.length,
      separatorBuilder: (_, _) => const SizedBox(height: Tokens.space1),
      itemBuilder: (context, i) {
        final page = sorted[i];
        return _BookmarkRow(
          document: widget.document,
          page: page,
          section: outlinePathTo(widget.outline, page).lastOrNull?.title,
          here: page == widget.currentPage,
          kept: pages.contains(page),
          onSelect: () => widget.onSelect(page),
          onToggle: () => ref.read(provider.notifier).toggle(page),
        );
      },
    );
  }
}

class _BookmarkRow extends StatelessWidget {
  const _BookmarkRow({
    required this.document,
    required this.page,
    required this.section,
    required this.here,
    required this.kept,
    required this.onSelect,
    required this.onToggle,
  });

  final OpenedDocument document;
  final int page;

  /// Null before the first section, and in a PDF without any.
  final String? section;

  /// This is the page being read.
  final bool here;

  /// False once it's removed.
  final bool kept;
  final VoidCallback onSelect;
  final VoidCallback onToggle;

  static const _picture = Size(52, 72);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final quiet = here ? scheme.onPrimaryContainer : scheme.onSurfaceVariant;
    final line = kept ? section : l10n.bookmarkRemoved;
    final document = this.document.pdf.document;
    return Material(
      color: here ? scheme.primaryContainer : Colors.transparent,
      borderRadius: BorderRadius.circular(28),
      clipBehavior: Clip.antiAlias,
      child: Row(
        children: [
          Expanded(
            child: MergeSemantics(
              child: Semantics(
                button: true,
                selected: here,
                child: InkWell(
                  onTap: onSelect,
                  child: Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(
                      16,
                      10,
                      8,
                      10,
                    ),
                    child: Row(
                      children: [
                        // One restored from a backup may be past the end.
                        if (page <= document.pages.length)
                          PagePicture(
                            document: document,
                            pageNumber: page,
                            size: _picture,
                          )
                        else
                          SizedBox.fromSize(size: _picture),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                l10n.bookmarkPage(page),
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                  color: here
                                      ? scheme.onPrimaryContainer
                                      : scheme.onSurface,
                                ),
                              ),
                              if (line != null)
                                Text(
                                  line,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 15, color: quiet),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          IconButton(
            isSelected: kept,
            icon: Pop(
              on: kept,
              child: kept
                  ? Icon(
                      Icons.bookmark,
                      color: here
                          ? scheme.onPrimaryContainer
                          : PageWickDecor.of(context).progressFill,
                    )
                  : Icon(Icons.bookmark_border, color: quiet),
            ),
            tooltip: kept ? l10n.bookmarkRemove : l10n.bookmarkAdd,
            onPressed: onToggle,
          ),
          const SizedBox(width: Tokens.space2),
        ],
      ),
    );
  }
}
