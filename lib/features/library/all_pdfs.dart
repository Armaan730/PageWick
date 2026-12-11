import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../app/error_view.dart';
import '../../app/readable_width.dart';
import '../../app/theme/tokens.dart';
import '../../core/platform/document_source.dart';
import '../../core/storage/database.dart';
import '../../core/storage/settings_store.dart';
import '../../core/util/logger.dart';
import '../../app/theme/app_theme.dart';
import '../../l10n/app_localizations.dart';
import '../opening/open_document.dart';
import '../opening/open_document_screen.dart';
import 'folder_view.dart' show NoAccessView, formatBytes;
import 'library_repository.dart';
import 'pdf_thumbnails.dart';
import 'recent_list.dart' show ListThumbnail, hashFileProvider;
import 'storage_access.dart';
import 'thumbnail_cache.dart';

enum AllPdfsSort { name, date, size }

/// Every PDF on the phone. Refreshed by pull-to-refresh and when the app
/// comes back to the front (see `PageWickApp`). First pages of PDFs that
/// are gone are deleted each time.
final allPdfsProvider = FutureProvider.autoDispose<List<PdfFileInfo>>((
  ref,
) async {
  final pdfs = await ref.watch(documentSourceProvider).allPdfs();
  unawaited(
    ref
        .read(pdfThumbnailsProvider)
        .prune(pdfs)
        .catchError(
          (Object e, StackTrace stack) => ref
              .read(loggerProvider)
              .error(e, stack, context: 'All PDFs thumbnails'),
        ),
  );
  return pdfs;
});

/// The library's rows by path, for the progress and stars on All PDFs.
/// A path can have several (another app changed the file, so it was a
/// different file when opened); [libraryRowFor] picks the right one.
final libraryByPathProvider =
    StreamProvider.autoDispose<Map<String, List<Document>>>(
      (ref) => ref.watch(libraryRepositoryProvider).watchAll().map(groupByPath),
    );

/// [rows] by path, keeping their order.
Map<String, List<Document>> groupByPath(Iterable<Document> rows) {
  final byPath = <String, List<Document>>{};
  for (final row in rows) {
    (byPath[row.path] ??= []).add(row);
  }
  return byPath;
}

/// The row for [pdf] as it is now: same path and size. The newest opened
/// comes first.
Document? libraryRowFor(Map<String, List<Document>> byPath, PdfFileInfo pdf) {
  for (final row in byPath[pdf.path] ?? const <Document>[]) {
    if (row.sizeBytes == pdf.sizeBytes) return row;
  }
  return null;
}

/// Newest first by default: usually what someone is looking for. The
/// choice is remembered.
class AllPdfsSortNotifier extends Notifier<AllPdfsSort> {
  @override
  AllPdfsSort build() =>
      AllPdfsSort.values.asNameMap()[ref
          .watch(settingsStoreProvider)
          .allPdfsSort] ??
      AllPdfsSort.date;

  void set(AllPdfsSort sort) {
    state = sort;
    unawaited(ref.read(settingsStoreProvider).setAllPdfsSort(sort.name));
  }
}

final allPdfsSortProvider = NotifierProvider<AllPdfsSortNotifier, AllPdfsSort>(
  AllPdfsSortNotifier.new,
);

/// Keeps PDFs whose name contains [query] (ignoring case), sorted by name
/// (A to Z), date (newest first) or size (biggest first).
List<PdfFileInfo> filterAndSortPdfs(
  List<PdfFileInfo> pdfs,
  String query,
  AllPdfsSort sort,
) {
  final needle = query.trim().toLowerCase();
  final kept = [
    for (final pdf in pdfs)
      if (needle.isEmpty || pdf.name.toLowerCase().contains(needle)) pdf,
  ];
  int byName(PdfFileInfo a, PdfFileInfo b) =>
      a.name.toLowerCase().compareTo(b.name.toLowerCase());
  return kept..sort(
    (a, b) => switch (sort) {
      AllPdfsSort.name => byName(a, b),
      AllPdfsSort.date => b.modified.compareTo(a.modified),
      AllPdfsSort.size => b.sizeBytes.compareTo(a.sizeBytes),
    },
  );
}

/// The All PDFs tab: a search box with a sort menu above the list.
class AllPdfsTab extends ConsumerStatefulWidget {
  const AllPdfsTab({super.key, this.searchFocus});

  /// Focus for the search box, so Search on Home can put the cursor there.
  final FocusNode? searchFocus;

  @override
  ConsumerState<AllPdfsTab> createState() => _AllPdfsTabState();
}

class _AllPdfsTabState extends ConsumerState<AllPdfsTab> {
  late final TextEditingController _search;

  @override
  void initState() {
    super.initState();
    // What was typed last time PageWick was open.
    _search = TextEditingController(
      text: ref.read(settingsStoreProvider).allPdfsSearch,
    );
  }

  void _searchChanged() {
    setState(() {});
    unawaited(ref.read(settingsStoreProvider).setAllPdfsSearch(_search.text));
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final hasAccess = ref.watch(storageAccessProvider).value;
    if (hasAccess == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (!hasAccess) return const NoAccessView();

    return Column(
      children: [
        Padding(
          padding: readableInsets(
            context,
            const EdgeInsets.fromLTRB(
              Tokens.space3,
              Tokens.space2,
              Tokens.space1,
              Tokens.space1,
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _search,
                  focusNode: widget.searchFocus,
                  decoration: InputDecoration(
                    hintText: l10n.allPdfsSearchHint,
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _search.text.isEmpty
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.clear),
                            tooltip: l10n.allPdfsClearSearch,
                            onPressed: () {
                              _search.clear();
                              _searchChanged();
                            },
                          ),
                    isDense: true,
                    border: const OutlineInputBorder(),
                  ),
                  onChanged: (_) => _searchChanged(),
                ),
              ),
              const _SortMenu(),
            ],
          ),
        ),
        Expanded(child: _list(l10n)),
      ],
    );
  }

  Widget _list(AppLocalizations l10n) {
    return ref
        .watch(allPdfsProvider)
        .when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => ErrorView(message: l10n.folderReadError),
          data: (all) {
            final pdfs = filterAndSortPdfs(
              all,
              _search.text,
              ref.watch(allPdfsSortProvider),
            );
            // Rows show plainly until the library has been read.
            final library = ref.watch(libraryByPathProvider).value ?? const {};
            final empty = all.isEmpty
                ? l10n.allPdfsEmpty
                : l10n.allPdfsNoMatch(_search.text.trim());
            return RefreshIndicator(
              onRefresh: () => ref.refresh(allPdfsProvider.future),
              child: pdfs.isEmpty
                  // Scrollable, so pull-to-refresh still works.
                  ? ListView(
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(Tokens.space8),
                          child: Text(empty, textAlign: TextAlign.center),
                        ),
                      ],
                    )
                  // Builds only visible rows: phones can hold thousands.
                  : ListView.builder(
                      padding: readableInsets(context),
                      itemCount: pdfs.length,
                      itemBuilder: (context, i) => _PdfRow(
                        pdf: pdfs[i],
                        document: libraryRowFor(library, pdfs[i]),
                      ),
                    ),
            );
          },
        );
  }
}

/// A PDF on the phone: its first page, name, folder, size and date, how far
/// it has been read if it has been opened, and a star.
class _PdfRow extends ConsumerWidget {
  const _PdfRow({required this.pdf, required this.document});

  final PdfFileInfo pdf;

  /// The library's row for this file, if it has been opened or starred.
  final Document? document;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final decor = PageWickDecor.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final folder = p.basename(p.dirname(pdf.path));
    final date = DateFormat.yMMMd(locale).format(pdf.modified);
    final document = this.document;
    final pages = document?.pageCount ?? 0;
    final page = (document?.lastPage ?? 1).clamp(1, pages < 1 ? 1 : pages);
    final favourite = document?.isFavorite ?? false;
    return ListTile(
      leading: _RowPage(pdf: pdf, saved: document?.thumbPath),
      title: Text(
        pdf.name,
        overflow: TextOverflow.ellipsis,
        style: decor.documentTitle,
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$folder, ${formatBytes(pdf.sizeBytes)}, $date',
            overflow: TextOverflow.ellipsis,
          ),
          // Only for PDFs that have been opened.
          if (pages > 0)
            Padding(
              padding: const EdgeInsets.only(top: Tokens.space1),
              child: Row(
                children: [
                  SizedBox(
                    width: 56,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(2),
                      child: LinearProgressIndicator(
                        value: page / pages,
                        minHeight: 3,
                        color: decor.progressFill,
                        backgroundColor: decor.progressTrack,
                      ),
                    ),
                  ),
                  const SizedBox(width: Tokens.space2),
                  Flexible(
                    child: Text(
                      l10n.recentProgress(page, pages),
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
      trailing: IconButton(
        isSelected: favourite,
        icon: const Icon(Icons.star_border),
        selectedIcon: Icon(Icons.star, color: decor.progressFill),
        tooltip: favourite ? l10n.favouriteRemove : l10n.favouriteAdd,
        onPressed: () => _toggleFavourite(ref),
      ),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => OpenDocumentScreen(request: OpenPath(pdf.path)),
        ),
      ),
    );
  }

  Future<void> _toggleFavourite(WidgetRef ref) async {
    final library = ref.read(libraryRepositoryProvider);
    if (document case final document?) {
      return library.setFavorite(document.hash, !document.isFavorite);
    }
    // Never opened: the library keeps documents by their fingerprint.
    final hash = await ref.read(hashFileProvider)(pdf.path);
    // Its first page, kept with the library's, for Home's Favourites.
    String? thumbPath;
    final drawn = ref.read(pdfThumbnailsProvider).known(pdf);
    if (drawn != null) {
      final saved = await ref
          .read(thumbnailCacheProvider)
          .save(hash, await File(drawn).readAsBytes());
      thumbPath = saved.path;
    }
    await library.addFavourite(
      hash: hash,
      path: pdf.path,
      displayName: pdf.name,
      sizeBytes: pdf.sizeBytes,
      mtime: pdf.modified,
      thumbPath: thumbPath,
    );
  }
}

/// A row's first page: the one saved when it was opened, or one drawn for
/// this list. Drawn only while the list is on screen: a tab or a screen
/// covering it pauses the drawing (Flutter turns its tickers off).
class _RowPage extends ConsumerWidget {
  const _RowPage({required this.pdf, required this.saved});

  final PdfFileInfo pdf;
  final String? saved;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (saved != null) return ListThumbnail(path: saved);
    final drawn = TickerMode.valuesOf(context).enabled
        ? ref.watch(pdfThumbnailProvider(pdf)).value
        : ref.read(pdfThumbnailsProvider).known(pdf);
    return ListThumbnail(path: drawn);
  }
}

class _SortMenu extends ConsumerWidget {
  const _SortMenu();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final current = ref.watch(allPdfsSortProvider);
    CheckedPopupMenuItem<AllPdfsSort> item(AllPdfsSort sort, String label) =>
        CheckedPopupMenuItem(
          value: sort,
          checked: current == sort,
          child: Text(label),
        );
    return PopupMenuButton<AllPdfsSort>(
      icon: const Icon(Icons.sort),
      tooltip: l10n.sortTooltip,
      onSelected: ref.read(allPdfsSortProvider.notifier).set,
      itemBuilder: (_) => [
        item(AllPdfsSort.name, l10n.sortByName),
        item(AllPdfsSort.date, l10n.sortByDate),
        item(AllPdfsSort.size, l10n.sortBySize),
      ],
    );
  }
}
