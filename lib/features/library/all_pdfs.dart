import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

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
import 'letter_rail.dart';
import 'library_repository.dart';
import 'pdf_grid.dart';
import 'pdf_groups.dart';
import 'pdf_selection.dart';
import 'pdf_thumbnails.dart';
import 'recent_list.dart' show ListThumbnail, hashFileProvider;
import 'storage_access.dart';
import 'thumbnail_cache.dart';

export 'pdf_groups.dart' show AllPdfsSort;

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

/// Whether All PDFs shows first pages in a grid (true) or rows. Remembered.
class AllPdfsGridNotifier extends Notifier<bool> {
  @override
  bool build() => ref.watch(settingsStoreProvider).allPdfsGrid;

  void toggle() {
    state = !state;
    unawaited(ref.read(settingsStoreProvider).setAllPdfsGrid(state));
  }
}

final allPdfsGridProvider = NotifierProvider<AllPdfsGridNotifier, bool>(
  AllPdfsGridNotifier.new,
);

/// Keeps PDFs whose name contains [query] (ignoring case) and that [keep]
/// lets through, sorted by name (`#` then A to Z, see [compareNames]), date
/// (newest first) or size (biggest first).
List<PdfFileInfo> filterAndSortPdfs(
  List<PdfFileInfo> pdfs,
  String query,
  AllPdfsSort sort, {
  bool Function(PdfFileInfo pdf)? keep,
}) {
  final needle = query.trim().toLowerCase();
  final kept = [
    for (final pdf in pdfs)
      if ((needle.isEmpty || pdf.name.toLowerCase().contains(needle)) &&
          (keep == null || keep(pdf)))
        pdf,
  ];
  return kept..sort(
    (a, b) => switch (sort) {
      AllPdfsSort.name => compareNames(a.name, b.name),
      AllPdfsSort.date => b.modified.compareTo(a.modified),
      AllPdfsSort.size => b.sizeBytes.compareTo(a.sizeBytes),
    },
  );
}

/// Which PDFs All PDFs shows, one chip at a time: [AllPdfsShow.all],
/// [AllPdfsShow.favourites], [AllPdfsShow.notOpened], or a folder's
/// [AllPdfsShow.folder]. Remembered.
class AllPdfsShowNotifier extends Notifier<String> {
  @override
  String build() => ref.watch(settingsStoreProvider).allPdfsShow;

  void set(String show) {
    state = show;
    unawaited(ref.read(settingsStoreProvider).setAllPdfsShow(show));
  }
}

final allPdfsShowProvider = NotifierProvider<AllPdfsShowNotifier, String>(
  AllPdfsShowNotifier.new,
);

/// The chips' values (folders are "folder:" and their path).
abstract final class AllPdfsShow {
  static const all = 'all';
  static const favourites = 'favourites';
  static const notOpened = 'notOpened';
  static String folder(String path) => 'folder:$path';
  static String? folderOf(String show) =>
      show.startsWith('folder:') ? show.substring('folder:'.length) : null;
}

/// The folders that hold PDFs, the one with most first (then by name).
List<String> pdfFolders(Iterable<PdfFileInfo> pdfs) {
  final counts = <String, int>{};
  for (final pdf in pdfs) {
    final folder = p.dirname(pdf.path);
    counts[folder] = (counts[folder] ?? 0) + 1;
  }
  return counts.keys.toList()..sort((a, b) {
    final byCount = counts[b]!.compareTo(counts[a]!);
    return byCount != 0
        ? byCount
        : p.basename(a).toLowerCase().compareTo(p.basename(b).toLowerCase());
  });
}

/// Whether [pdf] belongs under the chip [show]. A folder no longer on the
/// list (its PDFs are gone) counts as All.
bool showsPdf(
  String show,
  PdfFileInfo pdf,
  Map<String, List<Document>> library,
) {
  if (AllPdfsShow.folderOf(show) case final folder?) {
    return p.dirname(pdf.path) == folder;
  }
  return switch (show) {
    AllPdfsShow.favourites => libraryRowFor(library, pdf)?.isFavorite ?? false,
    AllPdfsShow.notOpened => libraryRowFor(library, pdf)?.pageCount == null,
    _ => true,
  };
}

/// The All PDFs tab: a search field with Sort, a row of chips choosing
/// which PDFs to show, and the list.
class AllPdfsTab extends ConsumerStatefulWidget {
  const AllPdfsTab({super.key, this.searchFocus});

  /// Focus for the search box, so Search on Home can put the cursor there.
  final FocusNode? searchFocus;

  @override
  ConsumerState<AllPdfsTab> createState() => _AllPdfsTabState();
}

class _AllPdfsTabState extends ConsumerState<AllPdfsTab> {
  late final TextEditingController _search;
  final _scroll = ScrollController();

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
    _scroll.dispose();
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

    final pdfs = ref.watch(allPdfsProvider);
    // Rows show plainly until the library has been read.
    final library = ref.watch(libraryByPathProvider).value ?? const {};
    final folders = pdfFolders(pdfs.value ?? const []);
    var show = ref.watch(allPdfsShowProvider);
    if (AllPdfsShow.folderOf(show) case final folder?
        when !folders.contains(folder)) {
      show = AllPdfsShow.all;
    }
    // The search field, Sort and the chips stay put; only the list scrolls.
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
              Expanded(child: _searchField(context, l10n)),
              const _SortMenu(),
              const _ViewSwitch(),
            ],
          ),
        ),
        if (pdfs.value?.isNotEmpty ?? false)
          _ShowChips(
            folders: folders,
            show: show,
            onShow: ref.read(allPdfsShowProvider.notifier).set,
          ),
        Expanded(
          child: pdfs.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, _) => ErrorView(message: l10n.folderReadError),
            data: (all) => _list(context, l10n, all, library, show),
          ),
        ),
      ],
    );
  }

  Widget _searchField(BuildContext context, AppLocalizations l10n) {
    final scheme = Theme.of(context).colorScheme;
    OutlineInputBorder edge(Color color, double width) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(Tokens.blotterRadius),
      borderSide: BorderSide(color: color, width: width),
    );
    return TextField(
      controller: _search,
      focusNode: widget.searchFocus,
      decoration: InputDecoration(
        hintText: l10n.allPdfsSearchHint,
        hintStyle: TextStyle(color: scheme.onSurfaceVariant),
        prefixIcon: Icon(Icons.search, color: scheme.onSurfaceVariant),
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
        filled: true,
        fillColor: scheme.surfaceContainerHighest,
        // 48 high, like the design's field.
        constraints: const BoxConstraints(minHeight: 48),
        contentPadding: const EdgeInsets.symmetric(vertical: 12),
        isDense: true,
        border: edge(scheme.outline, 1),
        enabledBorder: edge(scheme.outline, 1),
        focusedBorder: edge(scheme.primary, 2),
      ),
      onChanged: (_) => _searchChanged(),
    );
  }

  Widget _list(
    BuildContext context,
    AppLocalizations l10n,
    List<PdfFileInfo> all,
    Map<String, List<Document>> library,
    String show,
  ) {
    final sort = ref.watch(allPdfsSortProvider);
    final pdfs = filterAndSortPdfs(
      all,
      _search.text,
      sort,
      keep: (pdf) => showsPdf(show, pdf, library),
    );
    final query = _search.text.trim();
    final folder = AllPdfsShow.folderOf(show);
    final empty = all.isEmpty
        ? l10n.allPdfsEmpty
        : query.isNotEmpty
        ? l10n.allPdfsNoMatch(query)
        : folder != null
        ? l10n.allPdfsNoneInFolder(p.basename(folder))
        : switch (show) {
            AllPdfsShow.favourites => l10n.allPdfsNoFavourites,
            AllPdfsShow.notOpened => l10n.allPdfsAllOpened,
            _ => l10n.allPdfsEmpty,
          };
    if (pdfs.isEmpty) {
      return RefreshIndicator(
        onRefresh: () => ref.refresh(allPdfsProvider.future),
        // Scrollable, so pull-to-refresh still works.
        child: ListView(
          children: [
            Padding(
              padding: const EdgeInsets.all(Tokens.space8),
              child: Text(empty, textAlign: TextAlign.center),
            ),
          ],
        ),
      );
    }

    final groups = groupPdfs(
      pdfs,
      sort,
      now: DateTime.now(),
      firstDayOfWeek: MaterialLocalizations.of(context).firstDayOfWeekIndex,
    );
    final insets = readableInsets(context);
    final grid = ref.watch(allPdfsGridProvider);
    final rail = sort == AllPdfsSort.name;
    final listMetrics = _ListMetrics.of(context);
    late final double Function(int letter) letterAt;
    Widget scrollable;
    if (grid) {
      // Cards start at the screen's edge spacing, and stay clear of the
      // letter rail.
      final start = Tokens.space4;
      final end = rail ? LetterRail.slotWidth + Tokens.space1 : Tokens.space4;
      final width = MediaQuery.sizeOf(context).width - insets.horizontal;
      final metrics = GridMetrics(
        width: width - start - end,
        scaler: MediaQuery.textScalerOf(context),
      );
      final cards = EdgeInsetsDirectional.fromSTEB(
        insets.left + start,
        0,
        insets.right + end,
        0,
      );
      SliverGrid cardsOf(List<PdfFileInfo> pdfs) => SliverGrid(
        gridDelegate: metrics.delegate,
        delegate: SliverChildBuilderDelegate(
          (context, i) => PdfGridCard(
            pdf: pdfs[i],
            document: libraryRowFor(library, pdfs[i]),
            metrics: metrics,
          ),
          childCount: pdfs.length,
        ),
      );
      const top = Tokens.space2;
      scrollable = CustomScrollView(
        controller: _scroll,
        slivers: [
          // By name, no letter headings: most would sit over one card. The
          // rail jumps to the row holding the letter's first card.
          if (rail)
            SliverPadding(
              padding: cards.add(const EdgeInsets.only(top: top)),
              sliver: cardsOf(pdfs),
            )
          else
            for (final group in groups) ...[
              SliverPadding(
                padding: EdgeInsets.symmetric(horizontal: insets.left),
                sliver: SliverToBoxAdapter(
                  child: SizedBox(
                    height: listMetrics.heading,
                    child: _GroupHeading(
                      label: _groupLabel(l10n, group.key),
                      metrics: listMetrics,
                    ),
                  ),
                ),
              ),
              SliverPadding(padding: cards, sliver: cardsOf(group.pdfs)),
            ],
          const SliverPadding(padding: EdgeInsets.only(bottom: Tokens.space4)),
        ],
      );
      final firstCard = <int>[];
      var count = 0;
      for (final group in groups) {
        firstCard.add(count);
        count += group.pdfs.length;
      }
      // The row at the top, with the grid's gap above it as at the start.
      letterAt = (i) => metrics.rowTop(firstCard[i]);
    } else {
      // The list as headings and rows, with each one's height, so the list
      // knows where every heading is without building the rows above it.
      final entries = <Object>[];
      final extents = <double>[];
      final headingAt = <double>[];
      var offset = 0.0;
      for (final group in groups) {
        headingAt.add(offset);
        entries.add(group);
        extents.add(listMetrics.heading);
        offset += listMetrics.heading;
        for (final pdf in group.pdfs) {
          final document = libraryRowFor(library, pdf);
          final extent = listMetrics.row(
            opened: (document?.pageCount ?? 0) > 0,
          );
          entries.add((pdf: pdf, document: document));
          extents.add(extent);
          offset += extent;
        }
      }
      // Builds only visible rows: phones can hold thousands.
      scrollable = ListView.builder(
        controller: _scroll,
        padding: insets,
        itemCount: entries.length,
        itemExtentBuilder: (i, _) => i < extents.length ? extents[i] : null,
        itemBuilder: (context, i) => switch (entries[i]) {
          final PdfGroup group => _GroupHeading(
            label: _groupLabel(l10n, group.key),
            metrics: listMetrics,
          ),
          (:final PdfFileInfo pdf, :final Document? document) => _PdfRow(
            pdf: pdf,
            document: document,
            metrics: listMetrics,
          ),
          _ => const SizedBox.shrink(),
        },
      );
      letterAt = (i) => headingAt[i];
    }
    final list = RefreshIndicator(
      onRefresh: () => ref.refresh(allPdfsProvider.future),
      child: scrollable,
    );
    if (!rail) return list;
    return Stack(
      children: [
        list,
        // Down the end edge of the rows, which leave room for it.
        PositionedDirectional(
          top: Tokens.space1,
          bottom: Tokens.space1,
          end: insets.right,
          width: LetterRail.slotWidth,
          child: LetterRail(
            key: const ValueKey('letterRail'),
            letters: [for (final group in groups) group.key],
            onLetter: (i) => _scroll.jumpTo(
              math.min(letterAt(i), _scroll.position.maxScrollExtent),
            ),
          ),
        ),
      ],
    );
  }
}

/// What a group's heading says.
String _groupLabel(AppLocalizations l10n, String key) => switch (key) {
  DateGroups.today => l10n.allPdfsGroupToday,
  DateGroups.thisWeek => l10n.allPdfsGroupThisWeek,
  DateGroups.thisMonth => l10n.allPdfsGroupThisMonth,
  DateGroups.thisYear => l10n.allPdfsGroupThisYear,
  SizeGroups.over10 => l10n.allPdfsGroupOver10Mb,
  SizeGroups.from1To10 => l10n.allPdfsGroup1To10Mb,
  SizeGroups.under1 => l10n.allPdfsGroupUnder1Mb,
  // A letter, or a year.
  _ => key,
};

/// The text styles of All PDFs' headings and rows, and the heights they
/// make. Each line's height is fixed (a forced strut), so a name in another
/// alphabet can't make a row taller than the list was told.
class _ListMetrics {
  _ListMetrics._({
    required this.title,
    required this.details,
    required this.progress,
    required this.headingStyle,
    required this.heading,
    required this.twoLines,
    required this.threeLines,
  });

  factory _ListMetrics.of(BuildContext context) {
    final theme = Theme.of(context);
    final soft = theme.colorScheme.onSurfaceVariant;
    final base = DefaultTextStyle.of(context).style;
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    final title = base.merge(PageWickDecor.of(context).documentTitle);
    final details = base.merge(
      theme.textTheme.bodyMedium?.copyWith(color: soft),
    );
    final progress = base.merge(
      theme.textTheme.bodySmall?.copyWith(color: soft),
    );
    // 12/16 medium.
    final headingStyle = base.merge(
      theme.textTheme.labelMedium?.copyWith(
        fontSize: 12,
        height: 16 / 12,
        fontWeight: FontWeight.w500,
        color: soft,
      ),
    );
    double line(TextStyle style) {
      final painter = TextPainter(
        text: TextSpan(text: 'Ag', style: style),
        strutStyle: strutOf(style),
        textScaler: scaler,
        textDirection: direction,
        maxLines: 1,
      )..layout();
      final height = painter.height;
      painter.dispose();
      return height;
    }

    final words = line(title) + line(details);
    // The page (56) or the star (48) when the words are shorter, and 8
    // above and below, as in a list tile. Rounded up, so nothing is cut.
    double row(double words) =>
        math.max(_RowPage.height, words).ceilToDouble() + 2 * Tokens.space2;
    return _ListMetrics._(
      title: title,
      details: details,
      progress: progress,
      headingStyle: headingStyle,
      heading: (Tokens.space4 + line(headingStyle) + Tokens.space1)
          .ceilToDouble(),
      twoLines: row(words),
      threeLines: row(words + Tokens.space1 + line(progress)),
    );
  }

  static StrutStyle strutOf(TextStyle style) =>
      StrutStyle.fromTextStyle(style, forceStrutHeight: true);

  final TextStyle title;
  final TextStyle details;
  final TextStyle progress;
  final TextStyle headingStyle;

  /// A heading's height.
  final double heading;

  /// A row's height for a PDF never opened, and for one that has been (its
  /// third line is the progress).
  final double twoLines;
  final double threeLines;

  double row({required bool opened}) => opened ? threeLines : twoLines;
}

/// A heading over a group of rows: a date, a letter or a size.
class _GroupHeading extends StatelessWidget {
  const _GroupHeading({required this.label, required this.metrics});

  final String label;
  final _ListMetrics metrics;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
        Tokens.space4,
        Tokens.space4,
        Tokens.space4 + LetterRail.slotWidth,
        Tokens.space1,
      ),
      child: Align(
        alignment: AlignmentDirectional.topStart,
        child: Text(
          label,
          style: metrics.headingStyle,
          strutStyle: _ListMetrics.strutOf(metrics.headingStyle),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    ),
  );
}

/// One row of chips that slides sideways: All, Favourites, Not opened yet,
/// then the folders that hold PDFs, most PDFs first. One is on at a time.
class _ShowChips extends StatelessWidget {
  const _ShowChips({
    required this.folders,
    required this.show,
    required this.onShow,
  });

  final List<String> folders;
  final String show;
  final ValueChanged<String> onShow;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final chips = [
      (AllPdfsShow.all, l10n.allPdfsShowAll),
      (AllPdfsShow.favourites, l10n.favouritesTitle),
      (AllPdfsShow.notOpened, l10n.allPdfsShowNotOpened),
      for (final folder in folders)
        (AllPdfsShow.folder(folder), p.basename(folder)),
    ];
    final firm = BorderRadius.circular(Tokens.blotterRadius);
    return Semantics(
      container: true,
      label: l10n.allPdfsShowLabel,
      explicitChildNodes: true,
      child: SizedBox(
        // 32 chips in a 48 row (Android's smallest touch target), taller
        // with large text: a chip is its 20-high label plus 18 (58 at 200%).
        // A sideways list cuts off what doesn't fit, without a warning.
        height: math.max(48, MediaQuery.textScalerOf(context).scale(20) + 18),
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: readableInsets(
            context,
            const EdgeInsets.symmetric(horizontal: Tokens.space4),
          ),
          itemCount: chips.length,
          separatorBuilder: (_, _) => const SizedBox(width: Tokens.space2),
          itemBuilder: (context, i) {
            final (value, label) = chips[i];
            final on = value == show;
            return Center(
              child: ChoiceChip(
                label: Text(label),
                selected: on,
                showCheckmark: true,
                onSelected: (_) => onShow(value),
                shape: RoundedRectangleBorder(borderRadius: firm),
                side: on
                    ? BorderSide.none
                    : BorderSide(color: scheme.outlineVariant),
                color: WidgetStatePropertyAll(
                  on ? scheme.secondaryContainer : Colors.transparent,
                ),
                checkmarkColor: scheme.onSecondaryContainer,
                labelStyle: TextStyle(
                  fontWeight: FontWeight.w500,
                  color: on ? scheme.onSecondaryContainer : scheme.onSurface,
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// A PDF on the phone: its first page, name, folder, size and date, how far
/// it has been read if it has been opened, and a star.
class _PdfRow extends ConsumerWidget {
  const _PdfRow({
    required this.pdf,
    required this.document,
    required this.metrics,
  });

  final PdfFileInfo pdf;

  /// The library's row for this file, if it has been opened or starred.
  final Document? document;

  /// Its styles and height, which the list was told in advance.
  final _ListMetrics metrics;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final decor = PageWickDecor.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final folder = p.basename(p.dirname(pdf.path));
    final date = DateFormat.yMMMd(locale).format(pdf.modified);
    final document = this.document;
    final pages = document?.pageCount ?? 0;
    final page = (document?.lastPage ?? 1).clamp(1, pages < 1 ? 1 : pages);
    final favourite = document?.isFavorite ?? false;
    final selecting = ref.watch(
      pdfSelectionProvider.select((picked) => picked.isNotEmpty),
    );
    final selected = ref.watch(
      pdfSelectionProvider.select((picked) => picked.contains(pdf)),
    );
    Text line(String text, TextStyle style) => Text(
      text,
      style: style,
      strutStyle: _ListMetrics.strutOf(style),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
    // Laid out like a list tile, but exactly as tall as the list expects.
    return SizedBox(
      height: metrics.row(opened: pages > 0),
      // A selected row turns paper-high.
      child: Material(
        color: selected
            ? Theme.of(context).colorScheme.surfaceContainerHigh
            : Colors.transparent,
        child: Semantics(
          button: true,
          selected: selecting ? selected : null,
          onTapHint: selecting
              ? (selected ? l10n.allPdfsUnselectHint : l10n.allPdfsSelectHint)
              : null,
          onLongPressHint: selecting ? null : l10n.allPdfsSelectHint,
          child: InkWell(
            onTap: () => tapPdf(
              ref,
              pdf,
              open: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) =>
                      OpenDocumentScreen(request: OpenPath(pdf.path)),
                ),
              ),
            ),
            // Half a second, with Android's long-press buzz.
            onLongPress: () => holdPdf(ref, pdf),
            child: Padding(
              padding: const EdgeInsetsDirectional.only(
                start: Tokens.space4,
                end: Tokens.space6,
              ),
              child: Row(
                children: [
                  Stack(
                    children: [
                      _RowPage(pdf: pdf, saved: document?.thumbPath),
                      if (selected)
                        Positioned.fill(
                          child: SelectedCover(radius: decor.thumbnailRadius),
                        ),
                    ],
                  ),
                  const SizedBox(width: Tokens.space4),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        line(pdf.name, metrics.title),
                        line(
                          '$folder, ${formatBytes(pdf.sizeBytes)}, $date',
                          metrics.details,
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
                                  child: line(
                                    l10n.recentProgress(page, pages),
                                    metrics.progress,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                  // Stars hide while selecting.
                  if (selecting)
                    const SizedBox(width: 48)
                  else
                    IconButton(
                      isSelected: favourite,
                      icon: const Icon(Icons.star_border),
                      selectedIcon: Icon(Icons.star, color: decor.progressFill),
                      tooltip: favourite
                          ? l10n.favouriteRemove
                          : l10n.favouriteAdd,
                      onPressed: () => _toggleFavourite(ref),
                    ),
                ],
              ),
            ),
          ),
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

/// A row's first page, 40 by 56.
class _RowPage extends StatelessWidget {
  const _RowPage({required this.pdf, required this.saved});

  /// As tall as [ListThumbnail].
  static const height = 56.0;

  final PdfFileInfo pdf;
  final String? saved;

  @override
  Widget build(BuildContext context) => PdfFirstPage(
    pdf: pdf,
    saved: saved,
    builder: (path) => ListThumbnail(path: path),
  );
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
      icon: Icon(
        Icons.sort,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
      tooltip: l10n.sortTooltip,
      onSelected: ref.read(allPdfsSortProvider.notifier).set,
      itemBuilder: (_) => [
        item(AllPdfsSort.date, l10n.allPdfsSortByDateModified),
        item(AllPdfsSort.name, l10n.sortByName),
        item(AllPdfsSort.size, l10n.sortBySize),
      ],
    );
  }
}

/// Show as grid / Show as list.
class _ViewSwitch extends ConsumerWidget {
  const _ViewSwitch();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final grid = ref.watch(allPdfsGridProvider);
    return IconButton(
      icon: Icon(
        grid ? Icons.view_list_outlined : Icons.grid_view_outlined,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
      tooltip: grid ? l10n.allPdfsShowAsList : l10n.allPdfsShowAsGrid,
      onPressed: ref.read(allPdfsGridProvider.notifier).toggle,
    );
  }
}
