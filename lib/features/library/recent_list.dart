import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/error_view.dart';
import '../../app/theme/tokens.dart';
import '../../core/storage/database.dart';
import '../../l10n/app_localizations.dart';
import '../opening/open_document.dart';
import '../opening/open_document_screen.dart';
import 'library_repository.dart';

/// Documents opened before, newest first. Updates as soon as the reader
/// saves a position.
final recentDocumentsProvider = StreamProvider.autoDispose<List<Document>>(
  (ref) => ref.watch(libraryRepositoryProvider).watchRecent(),
);

/// The Recent tab: name and reading progress. Phase 5 adds thumbnails,
/// times and swipe to remove.
class RecentList extends ConsumerWidget {
  const RecentList({super.key, required this.onBrowseFolders});

  /// Switches to the Folders tab, offered when the list is empty.
  final VoidCallback onBrowseFolders;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return ref
        .watch(recentDocumentsProvider)
        .when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => const ErrorView(),
          data: (documents) => documents.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(Tokens.space6),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.history,
                          size: Tokens.iconHero,
                          color: Theme.of(context).colorScheme.outline,
                        ),
                        const SizedBox(height: Tokens.space4),
                        Text(l10n.recentEmpty, textAlign: TextAlign.center),
                        const SizedBox(height: Tokens.space4),
                        FilledButton.tonal(
                          onPressed: onBrowseFolders,
                          child: Text(l10n.recentBrowse),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView(
                  children: [
                    for (final document in documents)
                      _RecentTile(document: document),
                  ],
                ),
        );
  }
}

class _RecentTile extends StatelessWidget {
  const _RecentTile({required this.document});

  final Document document;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final pages = document.pageCount ?? 0;
    final page = document.lastPage.clamp(1, pages < 1 ? 1 : pages);
    return ListTile(
      leading: const Icon(Icons.picture_as_pdf_outlined),
      title: Text(document.displayName, overflow: TextOverflow.ellipsis),
      subtitle: pages == 0
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.recentProgress(page, pages)),
                const SizedBox(height: Tokens.space1),
                LinearProgressIndicator(value: page / pages),
              ],
            ),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => OpenDocumentScreen(request: OpenRecent(document)),
        ),
      ),
    );
  }
}
