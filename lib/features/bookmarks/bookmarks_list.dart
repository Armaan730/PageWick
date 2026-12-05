import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';
import '../../l10n/app_localizations.dart';
import 'bookmarks_controller.dart';

/// The Bookmarks tab of the contents sheet. Tapping a page goes there; the
/// icon beside it removes the bookmark. A removed bookmark stays listed, with
/// an empty icon, until the sheet closes, so a slip can be undone by tapping
/// it again.
class BookmarksList extends ConsumerStatefulWidget {
  const BookmarksList({
    super.key,
    required this.documentHash,
    required this.onSelect,
  });

  final String documentHash;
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
    final provider = bookmarksProvider(widget.documentHash);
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
    final mark = PageWickDecor.of(context).progressFill;
    final sorted = _shown.toList()..sort();
    return ListView(
      padding: const EdgeInsets.only(top: Tokens.space2),
      children: [
        for (final page in sorted)
          ListTile(
            contentPadding: const EdgeInsetsDirectional.only(
              start: Tokens.space2,
              end: Tokens.space4,
            ),
            leading: IconButton(
              isSelected: pages.contains(page),
              icon: const Icon(Icons.bookmark_border),
              selectedIcon: Icon(Icons.bookmark, color: mark),
              tooltip: pages.contains(page)
                  ? l10n.bookmarkRemove
                  : l10n.bookmarkAdd,
              onPressed: () => ref.read(provider.notifier).toggle(page),
            ),
            title: Text(l10n.bookmarkPage(page)),
            onTap: () => widget.onSelect(page),
          ),
      ],
    );
  }
}
