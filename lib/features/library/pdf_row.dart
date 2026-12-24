import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../app/parts/grouped_row.dart';
import '../../app/parts/shape_badge.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';
import '../../core/platform/document_source.dart';
import '../../core/storage/database.dart';
import '../../l10n/app_localizations.dart';
import '../opening/open_document.dart';
import '../opening/open_document_screen.dart';
import 'folder_view.dart' show formatBytes;
import 'home_cards.dart' show CardProgress;
import 'letter_rail.dart';
import 'library_repository.dart';
import 'pdf_grid.dart';
import 'pdf_selection.dart';
import 'pdf_thumbnails.dart';
import 'recent_list.dart' show ListThumbnail, hashFileProvider;
import 'thumbnail_cache.dart';

/// The text styles of All PDFs' headings and rows, and the heights they
/// make. Each line's height is fixed (a forced strut), so a name in another
/// alphabet can't make a row taller than the list was told.
class PdfListMetrics {
  PdfListMetrics._({
    required this.title,
    required this.details,
    required this.progress,
    required this.headingStyle,
    required this.headingGap,
    required this.heading,
    required this.page,
    required this.twoLines,
    required this.threeLines,
  });

  factory PdfListMetrics.of(BuildContext context) {
    final theme = Theme.of(context);
    final soft = theme.colorScheme.onSurfaceVariant;
    final base = DefaultTextStyle.of(context).style;
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    final floating = PageWickDecor.of(context).floatingBars;
    final page = floating ? const Size(48, 66) : const Size(40, 56);
    final title = base.merge(PageWickDecor.of(context).documentTitle);
    final details = base.merge(
      theme.textTheme.bodyMedium?.copyWith(
        fontSize: floating ? 13 : null,
        color: soft,
      ),
    );
    final progress = base.merge(
      theme.textTheme.bodySmall?.copyWith(color: soft),
    );
    // 12/16 medium; 18/22 bold where bars float.
    final headingStyle = base.merge(
      floating
          ? theme.textTheme.titleLarge?.copyWith(fontSize: 18, height: 22 / 18)
          : theme.textTheme.labelMedium?.copyWith(
              fontSize: 12,
              height: 16 / 12,
              fontWeight: FontWeight.w500,
              color: soft,
            ),
    );
    final headingGap = floating ? Tokens.space2 : Tokens.space1;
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
    // above and below, as in a list tile (11 on a grouped row). Rounded up,
    // so nothing is cut.
    double row(double words) =>
        math.max(page.height, words).ceilToDouble() +
        2 * (floating ? 11 : Tokens.space2);
    return PdfListMetrics._(
      title: title,
      details: details,
      progress: progress,
      headingStyle: headingStyle,
      headingGap: headingGap,
      heading: (Tokens.space4 + line(headingStyle) + headingGap).ceilToDouble(),
      page: page,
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

  /// Under a heading's words.
  final double headingGap;

  /// A heading's height.
  final double heading;

  /// The size of a row's first page.
  final Size page;

  /// A row's height for a PDF never opened, and for one that has been (its
  /// third line is the progress).
  final double twoLines;
  final double threeLines;

  /// A row's height; [index] is its place in its group, as grouped rows
  /// have a gap above every one but the first.
  double row(
    BuildContext context, {
    required bool opened,
    required int index,
  }) =>
      (opened ? threeLines : twoLines) +
      (index > 0 && PageWickDecor.of(context).floatingBars
          ? GroupedRow.gap
          : 0);
}

/// A heading over a group of rows: a date, a letter or a size.
class PdfGroupHeading extends StatelessWidget {
  const PdfGroupHeading({
    super.key,
    required this.label,
    required this.metrics,
  });

  final String label;
  final PdfListMetrics metrics;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Padding(
      padding: EdgeInsetsDirectional.fromSTEB(
        Tokens.space4,
        Tokens.space4,
        Tokens.space4 + LetterRail.slotWidth,
        metrics.headingGap,
      ),
      child: Align(
        alignment: AlignmentDirectional.topStart,
        child: Text(
          label,
          style: metrics.headingStyle,
          strutStyle: PdfListMetrics.strutOf(metrics.headingStyle),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    ),
  );
}

/// A PDF on the phone: its first page, name, folder, size and date, how far
/// it has been read if it has been opened, and a star.
class PdfRow extends ConsumerWidget {
  const PdfRow({
    super.key,
    required this.pdf,
    required this.document,
    required this.metrics,
    this.showFolder = true,
    required this.index,
    required this.count,
    this.beside = Tokens.space4,
  });

  final PdfFileInfo pdf;

  /// Whether the second line starts with the folder's name; not inside a
  /// folder, where it's the same on every row.
  final bool showFolder;

  /// The library's row for this file, if it has been opened or starred.
  final Document? document;

  /// Its styles and height, which the list was told in advance.
  final PdfListMetrics metrics;

  /// Which row of its group this is, and how many it has, for a grouped row.
  final int index;
  final int count;

  /// Room at the end of a grouped row: the screen's edge, or the letters.
  final double beside;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!PageWickDecor.of(context).floatingBars) return _row(context, ref);
    return Padding(
      padding: EdgeInsetsDirectional.only(start: Tokens.space4, end: beside),
      child: GroupedRow(index: index, count: count, child: _row(context, ref)),
    );
  }

  Widget _row(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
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
      strutStyle: PdfListMetrics.strutOf(style),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
    // Laid out like a list tile, but exactly as tall as the list expects.
    return SizedBox(
      height: metrics.row(context, opened: pages > 0, index: 0),
      // A selected row turns paper-high, or green where bars float.
      child: Material(
        color: !selected
            ? Colors.transparent
            : decor.floatingBars
            ? scheme.primaryContainer
            : scheme.surfaceContainerHigh,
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
              padding: EdgeInsetsDirectional.only(
                start: decor.floatingBars ? 12 : Tokens.space4,
                end: decor.floatingBars ? Tokens.space2 : Tokens.space6,
              ),
              child: Row(
                children: [
                  Stack(
                    children: [
                      _RowPage(
                        pdf: pdf,
                        saved: document?.thumbPath,
                        size: metrics.page,
                      ),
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
                          [
                            if (showFolder) folder,
                            formatBytes(pdf.sizeBytes),
                            date,
                          ].join(', '),
                          metrics.details,
                        ),
                        // Only for PDFs that have been opened.
                        if (pages > 0)
                          Padding(
                            padding: const EdgeInsets.only(top: Tokens.space1),
                            child: Row(
                              children: [
                                // "Page 48 of 212" beside it says the
                                // same to TalkBack; the bar alone would be
                                // a stop reading "22".
                                SizedBox(
                                  width: 56,
                                  child: ExcludeSemantics(
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(3),
                                      child: LinearProgressIndicator(
                                        value: page / pages,
                                        minHeight: CardProgress.heightIn(
                                          context,
                                        ),
                                        color: decor.progressFill,
                                        backgroundColor: decor.progressTrack,
                                      ),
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
                      selectedIcon: decor.floatingBars
                          ? const ShapeBadge(
                              icon: Icons.star,
                              shape: BadgeShape.bright,
                              size: 32,
                            )
                          : Icon(Icons.star, color: decor.progressFill),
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
    // Never opened: the library keeps documents by their fingerprint. That
    // takes a while for a large file, and this row may have scrolled away or
    // the tab been left by then, so `ref` is only used before it.
    final hashFile = ref.read(hashFileProvider);
    final thumbnails = ref.read(pdfThumbnailsProvider);
    final cache = ref.read(thumbnailCacheProvider);
    final hash = await hashFile(pdf.path);
    // Its first page, kept with the library's, for Home's Favourites.
    String? thumbPath;
    final drawn = thumbnails.known(pdf);
    if (drawn != null) {
      final saved = await cache.save(hash, await File(drawn).readAsBytes());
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

/// A row's first page.
class _RowPage extends StatelessWidget {
  const _RowPage({required this.pdf, required this.saved, required this.size});

  final PdfFileInfo pdf;
  final String? saved;
  final Size size;

  @override
  Widget build(BuildContext context) => PdfFirstPage(
    pdf: pdf,
    saved: saved,
    builder: (path) => ListThumbnail(path: path, size: size),
  );
}
