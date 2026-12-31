import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../app/parts/windows_parts.dart';
import '../../app/theme/tokens.dart';
import '../../app/windows_icons.dart';
import '../../core/platform/document_source.dart';
import '../../core/storage/database.dart';
import '../../l10n/app_localizations.dart';
import '../opening/open_document.dart';
import '../opening/open_document_screen.dart';
import '../reader/reader_screen.dart' show ReaderStart;
import 'all_pdfs.dart';
import 'folder_overview.dart';
import 'folder_view.dart' show formatBytes;
import 'folders_tab.dart' show folderDetails;
import 'pdf_grid.dart' show PdfFirstPage;
import 'pdf_selection.dart';
import 'recent_list.dart' show ListThumbnail;
import 'windows_list.dart' show ListItem;

/// Opens the PDF at [path], straight into a tool with [startWith].
Future<void> openPdfAt(
  BuildContext context,
  String path, {
  ReaderStart startWith = ReaderStart.read,
}) => openDocument(context, OpenPath(path), startWith: startWith);

/// A PDF's name without ".pdf", for where everything listed is one.
String pdfTitle(String name) =>
    name.replaceFirst(RegExp(r'\.pdf$', caseSensitive: false), '');

/// The table's columns, with their width at the usual text size. The name
/// takes what the others leave.
enum _Column {
  name(null),
  folder(110),
  size(78),
  changed(106),
  page(118);

  const _Column(this.width);

  final double? width;

  /// [child] in this column, as wide as [scale]d text needs.
  Widget box(double scale, Widget child) => switch (width) {
    null => Expanded(child: child),
    final width => SizedBox(width: width * scale, child: child),
  };

  /// The ones there's room for in [width] at the PC's text size. The name
  /// and the page always stay.
  static List<_Column> fitting(double width) => [
    name,
    if (width >= 620) folder,
    if (width >= 520) size,
    if (width >= 400) changed,
    page,
  ];
}

/// `WindowsList` as a table: [folders] first, then [pdfs], a row each.
/// Clicking a column's name sorts by it.
class PdfTable extends ConsumerWidget {
  const PdfTable({
    super.key,
    required this.folders,
    required this.pdfs,
    required this.library,
    required this.scroll,
    required this.item,
    required this.keys,
  });

  final List<PdfFolder> folders;
  final List<PdfFileInfo> pdfs;

  /// See [libraryByPathProvider].
  final Map<String, List<Document>> library;
  final ScrollController scroll;

  /// What the row with this number does, folders and all.
  final ListItem Function(int i) item;

  /// Puts the keyboard's part round the rows. The header isn't in it: its
  /// names are buttons of their own.
  final Widget Function(Widget rows) keys;

  /// A row's height, which grows with the text.
  static double rowHeight(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(20) + 22;

  @override
  Widget build(BuildContext context, WidgetRef ref) => LayoutBuilder(
    builder: (context, constraints) {
      final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
      final columns = _Column.fitting(constraints.maxWidth / scale);
      final now = DateTime.now();
      return Column(
        children: [
          _Header(columns: columns, scale: scale),
          Expanded(
            child: keys(
              ListView.builder(
                controller: scroll,
                padding: const EdgeInsets.only(bottom: Tokens.space4),
                itemExtent: rowHeight(context),
                itemCount: folders.length + pdfs.length,
                itemBuilder: (context, i) {
                  if (i < folders.length) {
                    return FolderTableRow(folder: folders[i], item: item(i));
                  }
                  final pdf = pdfs[i - folders.length];
                  return _PdfTableRow(
                    key: ValueKey(pdf.path),
                    pdf: pdf,
                    document: libraryRowFor(library, pdf),
                    columns: columns,
                    scale: scale,
                    now: now,
                    item: item(i),
                  );
                },
              ),
            ),
          ),
        ],
      );
    },
  );
}

class _Header extends ConsumerWidget {
  const _Header({required this.columns, required this.scale});

  final List<_Column> columns;
  final double scale;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final current = ref.watch(allPdfsSortProvider);
    final scheme = Theme.of(context).colorScheme;
    final soft = scheme.onSurfaceVariant;

    Widget cell(_Column column) {
      final (label, sort) = switch (column) {
        _Column.name => (l10n.sortByName, AllPdfsSort.name),
        _Column.folder => (l10n.columnFolder, null),
        _Column.size => (l10n.sortBySize, AllPdfsSort.size),
        _Column.changed => (l10n.columnChanged, AllPdfsSort.date),
        _Column.page => (l10n.columnPage, null),
      };
      final on = sort == current;
      final text = Padding(
        padding: EdgeInsets.symmetric(
          horizontal: column == _Column.name ? 12 : 8,
        ),
        child: Row(
          children: [
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  color: on ? scheme.onSurface : soft,
                  fontWeight: on ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ),
            // A to Z, the newest first, or the biggest first.
            if (on)
              Padding(
                padding: const EdgeInsetsDirectional.only(start: 4),
                child: RotatedBox(
                  quarterTurns: sort == AllPdfsSort.name ? 2 : 0,
                  child: Icon(WindowsIcons.chevronDown, size: 12, color: soft),
                ),
              ),
          ],
        ),
      );
      if (sort == null) return text;
      return Semantics(
        button: true,
        selected: on,
        child: InkWell(
          borderRadius: BorderRadius.circular(4),
          onTap: () => ref.read(allPdfsSortProvider.notifier).set(sort),
          child: text,
        ),
      );
    }

    return SizedBox(
      height: MediaQuery.textScalerOf(context).scale(18) + 18,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final column in columns) column.box(scale, cell(column)),
        ],
      ),
    );
  }
}

/// What every row of the table shares: how it looks when it's [selected] or
/// has the focus. The focus itself is the list's.
class _TableRow extends StatelessWidget {
  const _TableRow({
    required this.label,
    this.selected,
    required this.item,
    required this.child,
  });

  /// What a screen reader says.
  final String label;

  /// Null for a row that can't be.
  final bool? selected;
  final ListItem item;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final on = selected ?? false;
    final corners = BorderRadius.circular(4);
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Material(
        color: on ? scheme.primaryContainer : Colors.transparent,
        borderRadius: corners,
        child: Semantics(
          button: true,
          selected: selected,
          label: label,
          excludeSemantics: true,
          focusable: true,
          focused: item.focused,
          onTap: item.onTap,
          child: InkWell(
            borderRadius: corners,
            canRequestFocus: false,
            onTap: item.onTap,
            onLongPress: item.onLongPress,
            onSecondaryTapUp: (details) => item.onMenu(details.globalPosition),
            child: ChosenMark(
              chosen: on,
              child: Container(
                constraints: const BoxConstraints.expand(),
                foregroundDecoration: item.focused
                    ? BoxDecoration(
                        border: Border.all(color: scheme.onSurface, width: 2),
                        borderRadius: corners,
                      )
                    : null,
                child: child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A folder in the table, and above the grid.
class FolderTableRow extends StatelessWidget {
  const FolderTableRow({super.key, required this.folder, required this.item});

  final PdfFolder folder;
  final ListItem item;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final details = folderDetails(context, folder);
    return _TableRow(
      label: '${folder.name}, $details',
      item: item,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          children: [
            SizedBox(
              width: 20,
              child: Icon(WindowsIcons.folder, size: 20, color: scheme.primary),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                folder.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: Tokens.space2),
            Expanded(
              child: Text(
                details,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.end,
                style: TextStyle(fontSize: 14, color: scheme.onSurfaceVariant),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PdfTableRow extends ConsumerWidget {
  const _PdfTableRow({
    super.key,
    required this.pdf,
    required this.document,
    required this.columns,
    required this.scale,
    required this.now,
    required this.item,
  });

  final PdfFileInfo pdf;

  /// The library's row for this file, if it has been opened or starred.
  final Document? document;
  final List<_Column> columns;
  final double scale;
  final DateTime now;
  final ListItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final selected = ref.watch(
      pdfSelectionProvider.select((picked) => picked.contains(pdf)),
    );
    final document = this.document;
    final pages = document?.pageCount ?? 0;
    String text(_Column column) => switch (column) {
      _Column.name => pdfTitle(pdf.name),
      _Column.folder => p.basename(p.dirname(pdf.path)),
      _Column.size => formatBytes(pdf.sizeBytes),
      _Column.changed => changedOn(l10n, pdf.modified, now),
      _Column.page =>
        document == null || pages < 1
            ? l10n.allPdfsShowNotOpened
            : l10n.columnPageOf(document.lastPage.clamp(1, pages), pages),
    };
    Widget cell(_Column column) => Text(
      text(column),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: column == _Column.name
          ? null
          : TextStyle(color: scheme.onSurfaceVariant),
    );
    return _TableRow(
      label: [
        for (final column in _Column.values)
          column == _Column.page && pages > 0
              ? l10n.recentProgress(document!.lastPage.clamp(1, pages), pages)
              : text(column),
      ].join(', '),
      selected: selected,
      item: item,
      child: Row(
        children: [
          for (final column in columns)
            column.box(
              scale,
              Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: column == _Column.name ? 12 : 8,
                ),
                child: column != _Column.name
                    ? cell(column)
                    : Row(
                        spacing: 12,
                        children: [
                          PdfFirstPage(
                            pdf: pdf,
                            saved: document?.thumbPath,
                            builder: (path) => ListThumbnail(
                              path: path,
                              size: const Size(20, 27),
                            ),
                          ),
                          Expanded(child: cell(column)),
                        ],
                      ),
              ),
            ),
        ],
      ),
    );
  }
}

/// "Today", "Yesterday", "Dec 11" this year, "Dec 11, 2025" before.
String changedOn(AppLocalizations l10n, DateTime date, DateTime now) {
  if (DateUtils.isSameDay(date, now)) return l10n.allPdfsGroupToday;
  if (DateUtils.isSameDay(date, DateTime(now.year, now.month, now.day - 1))) {
    return l10n.openedYesterday;
  }
  return date.year == now.year
      ? DateFormat.MMMd(l10n.localeName).format(date)
      : DateFormat.yMMMd(l10n.localeName).format(date);
}
