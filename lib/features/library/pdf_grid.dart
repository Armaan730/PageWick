import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/parts/shape_badge.dart';
import '../../app/theme/tokens.dart';
import '../../core/platform/document_source.dart';
import '../../core/platform/on_windows.dart';
import '../../core/storage/database.dart';
import '../../l10n/app_localizations.dart';
import '../opening/open_document.dart';
import '../opening/open_document_screen.dart';
import 'folder_view.dart' show formatBytes;
import 'home_cards.dart';
import 'pdf_selection.dart';
import 'pdf_thumbnails.dart';
import 'windows_list.dart' show ListItem;

/// The first page of a PDF on the phone: the one saved when it was opened
/// ([saved]), or one drawn for All PDFs and Folders. Drawn only while its
/// tab is on screen: another tab or a screen over it pauses the drawing
/// (Flutter turns its tickers off), and what's already drawn still shows.
class PdfFirstPage extends ConsumerWidget {
  const PdfFirstPage({
    super.key,
    required this.pdf,
    required this.saved,
    required this.builder,
  });

  final PdfFileInfo pdf;
  final String? saved;

  /// Shows the picture at its path; null while there is none.
  final Widget Function(String? path) builder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (saved != null) return builder(saved);
    final drawn = TickerMode.valuesOf(context).enabled
        ? ref.watch(pdfThumbnailProvider(pdf)).value
        : ref.read(pdfThumbnailsProvider).known(pdf);
    return builder(drawn);
  }
}

/// The sizes of All PDFs' grid: three cards across on a phone, more when
/// there's room (no card wider than [maxCard]), [gap] apart. Every card is
/// as tall as the tallest can be (a progress line and two lines of name),
/// so the grid can say where any card is without building the ones above.
class GridMetrics {
  GridMetrics({
    required double width,
    required TextScaler scaler,
    required this.progress,
  }) {
    columns = math.max(3, ((width + gap) / (maxCard + gap)).floor());
    cardWidth = (width - gap * (columns - 1)) / columns;
    // Text is laid out in whole pixels, so each line may take up to one more.
    line = (scaler.scale(12) * 16 / 12).ceilToDouble();
    cardHeight =
        (cardWidth * 1.414 + _progressGap + progress + _nameGap + 3 * line)
            .ceilToDouble();
  }

  static const gap = Tokens.space2;
  static const maxCard = 160.0;
  static const _progressGap = Tokens.space2;
  static const _nameGap = 6.0;

  /// How thick the progress line is ([CardProgress.height]).
  final double progress;

  late final int columns;
  late final double cardWidth;

  /// One line of 12/16 text, at the phone's text size.
  late final double line;
  late final double cardHeight;

  /// How far down the grid the row holding card [index] starts.
  double rowTop(int index) => (index ~/ columns) * (cardHeight + gap);

  SliverGridDelegate get delegate => SliverGridDelegateWithFixedCrossAxisCount(
    crossAxisCount: columns,
    crossAxisSpacing: gap,
    mainAxisSpacing: gap,
    mainAxisExtent: cardHeight,
  );
}

/// A PDF in All PDFs' grid: its first page (with a star in the corner if
/// it's a favourite), the progress line if it has been opened, its name on
/// up to two lines and its size.
class PdfGridCard extends ConsumerWidget {
  const PdfGridCard({
    super.key,
    required this.pdf,
    required this.document,
    required this.metrics,
    this.item,
  });

  final PdfFileInfo pdf;

  /// The library's row for this file, if it has been opened or starred.
  final Document? document;
  final GridMetrics metrics;

  /// What it does in the Windows library. Elsewhere a tap opens it, or
  /// selects it while selecting.
  final ListItem? item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    // On Windows every click selects, so nothing makes way for it.
    final selecting =
        !onWindows &&
        ref.watch(pdfSelectionProvider.select((picked) => picked.isNotEmpty));
    final selected = ref.watch(
      pdfSelectionProvider.select((picked) => picked.contains(pdf)),
    );
    final document = this.document;
    final pages = document?.pageCount ?? 0;
    final favourite = document?.isFavorite ?? false;
    final scaler = MediaQuery.textScalerOf(context);
    final nameStyle = cardNameStyle(context);
    final lineStyle = cardLineStyle(context);
    StrutStyle strut(TextStyle style) =>
        StrutStyle.fromTextStyle(style, forceStrutHeight: true);
    final size = formatBytes(pdf.sizeBytes);
    final item = this.item;
    final tap =
        item?.onTap ??
        () => tapPdf(
          ref,
          pdf,
          open: () => openDocument(context, OpenPath(pdf.path)),
        );
    final hold =
        item?.onLongPress ??
        () {
          // Android's long-press buzz.
          Feedback.forLongPress(context);
          holdPdf(ref, pdf);
        };

    return Semantics(
      button: true,
      excludeSemantics: true,
      label: [
        pdf.name,
        if (favourite) l10n.allPdfsFavourite,
        if (document != null && pages > 0)
          l10n.recentProgress(document.lastPage.clamp(1, pages), pages),
        size,
      ].join(', '),
      selected: selecting || onWindows ? selected : null,
      focusable: item == null ? null : true,
      focused: item?.focused,
      onTap: tap,
      onTapHint: selecting
          ? (selected ? l10n.allPdfsUnselectHint : l10n.allPdfsSelectHint)
          : null,
      onLongPress: hold,
      onLongPressHint: selecting ? null : l10n.allPdfsSelectHint,
      child: GestureDetector(
        onTap: tap,
        onLongPress: hold,
        onSecondaryTapUp: item == null
            ? null
            : (details) => item.onMenu(details.globalPosition),
        behavior: HitTestBehavior.opaque,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                // Selected: the card's page lies on green.
                if (selected)
                  Positioned.fill(
                    left: -4,
                    top: -4,
                    right: -4,
                    bottom: -4,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: scheme.primary,
                        borderRadius: BorderRadius.circular(
                          onWindows ? 10 : Tokens.radius + 4,
                        ),
                      ),
                    ),
                  ),
                PdfFirstPage(
                  pdf: pdf,
                  saved: document?.thumbPath,
                  builder: (path) =>
                      CardPage(path: path, width: metrics.cardWidth),
                ),
                Positioned.fill(
                  child: SelectedCover(
                    pdf: pdf,
                    selected: selected && !onWindows,
                  ),
                ),
                if (item?.focused ?? false)
                  Positioned.fill(
                    left: -4,
                    top: -4,
                    right: -4,
                    bottom: -4,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        border: Border.all(color: scheme.onSurface, width: 2),
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                // Stars hide while selecting.
                if (favourite && !selecting)
                  PositionedDirectional(
                    top: Tokens.space1,
                    end: Tokens.space1,
                    child: const ShapeBadge(
                      icon: Icons.star,
                      shape: BadgeShape.bright,
                      size: 28,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: GridMetrics._progressGap),
            SizedBox(
              height: metrics.progress,
              child: document != null && pages > 0
                  ? CardProgress(document: document)
                  : null,
            ),
            const SizedBox(height: GridMetrics._nameGap),
            Text(
              cardName(
                pdf.name,
                nameStyle,
                metrics.cardWidth,
                scaler,
                Directionality.of(context),
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: nameStyle,
              strutStyle: strut(nameStyle),
            ),
            Text(
              size,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: lineStyle,
              strutStyle: strut(lineStyle),
            ),
          ],
        ),
      ),
    );
  }
}
