import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../app/error_view.dart';
import '../../app/readable_width.dart';
import '../../app/theme/tokens.dart';
import '../../core/platform/document_source.dart';
import '../../app/theme/app_theme.dart';
import '../../l10n/app_localizations.dart';
import '../opening/open_document.dart';
import '../opening/open_document_screen.dart';
import 'folder_view.dart' show NoAccessView, formatBytes;
import 'storage_access.dart';

enum AllPdfsSort { name, date, size }

/// Every PDF on the phone. Refreshed by pull-to-refresh and when the app
/// comes back to the front (see `PageWickApp`).
final allPdfsProvider = FutureProvider.autoDispose<List<PdfFileInfo>>(
  (ref) => ref.watch(documentSourceProvider).allPdfs(),
);

/// Newest first by default: usually what someone is looking for.
class AllPdfsSortNotifier extends Notifier<AllPdfsSort> {
  @override
  AllPdfsSort build() => AllPdfsSort.date;

  void set(AllPdfsSort sort) => state = sort;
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
  final _search = TextEditingController();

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
                            onPressed: () => setState(_search.clear),
                          ),
                    isDense: true,
                    border: const OutlineInputBorder(),
                  ),
                  onChanged: (_) => setState(() {}),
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
                      itemBuilder: (context, i) => _PdfRow(pdf: pdfs[i]),
                    ),
            );
          },
        );
  }
}

class _PdfRow extends StatelessWidget {
  const _PdfRow({required this.pdf});

  final PdfFileInfo pdf;

  @override
  Widget build(BuildContext context) {
    final locale = Localizations.localeOf(context).toLanguageTag();
    final folder = p.basename(p.dirname(pdf.path));
    final date = DateFormat.yMMMd(locale).format(pdf.modified);
    return ListTile(
      leading: const Icon(Icons.picture_as_pdf_outlined),
      title: Text(
        pdf.name,
        overflow: TextOverflow.ellipsis,
        style: PageWickDecor.of(context).documentTitle,
      ),
      subtitle: Text(
        '$folder, ${formatBytes(pdf.sizeBytes)}, $date',
        overflow: TextOverflow.ellipsis,
      ),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => OpenDocumentScreen(request: OpenPath(pdf.path)),
        ),
      ),
    );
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
