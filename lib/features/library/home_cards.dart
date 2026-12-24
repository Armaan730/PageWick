import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';
import '../../core/storage/database.dart';
import '../../l10n/app_localizations.dart';
import 'library_repository.dart';
import 'recent_list.dart';

/// Sizes of the cards on Home, which grow with the text up to 1.5 times.
class CardMetrics {
  CardMetrics(BuildContext context)
    : scaler = MediaQuery.textScalerOf(context) {
    // At the names' size: Android enlarges big text less than small.
    final textScale = scaler.scale(12) / 12;
    largeText = textScale >= 1.5;
    // Where bars float, Recent and Favourites are covers and little else.
    final base = PageWickDecor.of(context).floatingBars ? 100.0 : baseWidth;
    width = base * textScale.clamp(1.0, 1.5);
  }

  static const baseWidth = 88.0;
  static const gap = Tokens.space2;
  static const edge = Tokens.space4;

  /// Continue reading, open: the page and a panel beside it (224 at
  /// normal text size, growing with the cards).
  double get continueWidth => width * 224 / baseWidth;

  /// How far the row slides while Continue reading shrinks to a card.
  double get shrinkDistance => continueWidth - width;

  /// The words beside the page in Continue reading.
  double get panelWidth => continueWidth - width;

  final TextScaler scaler;

  /// From 150% text, Continue reading is an ordinary card and Tools has two
  /// to a row.
  late final bool largeText;

  late final double width;

  double get pageHeight => width * 1.414;

  /// One line of 12/16 text (card names and the line under them).
  double get line => scaler.scale(12) * 16 / 12;

  /// A row of [documents]' cards: the page, the progress line (Recent
  /// only), the name and the line under it. Names take two lines only when
  /// one of them needs it, so a row of short names isn't followed by an
  /// empty line; nothing is cut off at any text size.
  double rowHeight(
    BuildContext context,
    List<Document> documents, {
    required bool progress,
    bool continueCard = false,
  }) {
    final style = cardNameStyle(context);
    final direction = Directionality.of(context);
    var nameLines = 1;
    for (final document in documents) {
      final painter = TextPainter(
        text: TextSpan(
          text: cardName(document.displayName, style, width, scaler, direction),
          style: style,
        ),
        textDirection: direction,
        textScaler: scaler,
        maxLines: 2,
      )..layout(maxWidth: width);
      final lines = painter.computeLineMetrics().length;
      painter.dispose();
      if (lines > 1) {
        nameLines = 2;
        break;
      }
    }
    // Continue reading, open, has its name in one line of 14/20.
    final name = math.max(
      nameLines * line,
      continueCard ? scaler.scale(14) * 20 / 14 : 0.0,
    );
    // A little room for rounding in the text's line heights.
    return pageHeight +
        (progress ? 3 + Tokens.space2 : 0) +
        Tokens.space2 +
        name +
        line +
        2;
  }

  /// The distance from one card's start to the next.
  double get step => width + gap;
}

/// A document's name for a card: without ".pdf", and with any word too
/// wide for the card shortened by itself, so the name never splits in the
/// middle of a word and the rest of it still shows.
String cardName(
  String displayName,
  TextStyle style,
  double maxWidth,
  TextScaler scaler,
  TextDirection direction,
) {
  final name = displayName.toLowerCase().endsWith('.pdf')
      ? displayName.substring(0, displayName.length - 4)
      : displayName;
  bool fits(String word) {
    final painter = TextPainter(
      text: TextSpan(text: word, style: style),
      textDirection: direction,
      textScaler: scaler,
      maxLines: 1,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width <= maxWidth;
  }

  return name
      .split(' ')
      .map((word) {
        if (word.length < 2 || fits(word)) return word;
        var keep = word.length - 1;
        while (keep > 1 && !fits('${word.substring(0, keep)}…')) {
          keep--;
        }
        return '${word.substring(0, keep)}…';
      })
      .join(' ');
}

/// Card names: Literata 12/16 in the blotter style.
TextStyle cardNameStyle(BuildContext context) =>
    PageWickDecor.of(context).documentTitle
        .copyWith(fontSize: 12, height: 16 / 12);

/// The line under a card's name.
TextStyle cardLineStyle(BuildContext context, {bool error = false}) {
  final theme = Theme.of(context);
  return theme.textTheme.bodySmall!.copyWith(
    fontSize: 12,
    height: 16 / 12,
    color: error ? theme.colorScheme.error : theme.colorScheme.onSurfaceVariant,
  );
}

/// A document's first page as a card: white, with firm corners because on
/// Home a page is something you tap.
class CardPage extends StatelessWidget {
  const CardPage({
    super.key,
    required this.path,
    required this.width,
    this.faded = false,
    this.outlined = true,
    this.radius,
  });

  final String? path;
  final double width;
  final bool faded;

  /// False inside Continue reading, whose own outline goes round the page.
  final bool outlined;

  /// Its corners; null for the style's own.
  final double? radius;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final decor = PageWickDecor.of(context);
    final radius = BorderRadius.circular(this.radius ?? decor.cardRadius);
    final placeholder = Center(
      child: Icon(Icons.picture_as_pdf_outlined, color: scheme.outline),
    );
    final path = this.path;
    return Opacity(
      opacity: faded ? 0.4 : 1,
      child: Container(
        width: width,
        height: width * 1.414,
        decoration: BoxDecoration(color: Colors.white, borderRadius: radius),
        foregroundDecoration: outlined
            ? BoxDecoration(
                borderRadius: radius,
                border: Border.all(color: decor.thumbnailBorder),
              )
            : null,
        child: ClipRRect(
          borderRadius: radius,
          child: path == null
              ? placeholder
              : Image.file(
                  File(path),
                  fit: BoxFit.cover,
                  alignment: Alignment.topCenter,
                  errorBuilder: (_, _, _) => placeholder,
                ),
        ),
      ),
    );
  }
}

/// Reading progress as a thin brass line.
class CardProgress extends StatelessWidget {
  const CardProgress({super.key, required this.document});

  final Document document;

  /// How thick it is in this style.
  static double heightIn(BuildContext context) =>
      PageWickDecor.of(context).floatingBars ? 5 : 3;

  @override
  Widget build(BuildContext context) {
    final decor = PageWickDecor.of(context);
    final pages = document.pageCount ?? 0;
    // Each card says "Page 48 of 212" in words; the bar alone would be a
    // TalkBack stop reading "22".
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(3),
        child: LinearProgressIndicator(
          value: pages < 1 ? 0 : document.lastPage.clamp(1, pages) / pages,
          minHeight: heightIn(context),
          color: decor.progressFill,
          backgroundColor: decor.progressTrack,
        ),
      ),
    );
  }
}

/// What happens when a card is tapped or held; shared by every card.
mixin CardActions<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  Document get document;

  /// Takes the card off the row at once (Remove from Recent).
  void Function(Document)? get onRemove;

  bool get missing =>
      ref.watch(recentFileExistsProvider(document.path)).value == false;

  void open() {
    if (ref.read(recentFileExistsProvider(document.path)).value == false) {
      resolveMissingDocument(
        context,
        ref,
        document,
        onRemove: () => onRemove?.call(document),
      );
    } else {
      openRecentDocument(context, document);
    }
  }

  /// Holding a card offers Add to (or Remove from) favourites and, in
  /// Recent, Remove from Recent.
  Future<void> showActions() async {
    final l10n = AppLocalizations.of(context);
    final box = context.findRenderObject()! as RenderBox;
    final overlay =
        Overlay.of(context).context.findRenderObject()! as RenderBox;
    final position = RelativeRect.fromRect(
      box.localToGlobal(Offset.zero, ancestor: overlay) & box.size,
      Offset.zero & overlay.size,
    );
    final choice = await showMenu<_CardAction>(
      context: context,
      position: position,
      items: [
        PopupMenuItem(
          value: _CardAction.favourite,
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(document.isFavorite ? Icons.star : Icons.star_border),
            title: Text(
              document.isFavorite ? l10n.favouriteRemove : l10n.favouriteAdd,
            ),
          ),
        ),
        if (onRemove != null)
          PopupMenuItem(
            value: _CardAction.remove,
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.history_toggle_off),
              title: Text(l10n.missingRemove),
            ),
          ),
      ],
    );
    if (!mounted) return;
    switch (choice) {
      case _CardAction.favourite:
        await ref
            .read(libraryRepositoryProvider)
            .setFavorite(document.hash, !document.isFavorite);
      case _CardAction.remove:
        onRemove?.call(document);
      case null:
        break;
    }
  }

  /// What TalkBack reads for a card.
  String describe(AppLocalizations l10n, DateTime now) {
    final pages = document.pageCount ?? 0;
    final openedAt = document.lastOpenedAt;
    return [
      document.displayName,
      if (missing)
        l10n.recentMissing
      else if (pages > 0)
        l10n.recentProgress(document.lastPage.clamp(1, pages), pages),
      if (openedAt != null) openedAgo(l10n, openedAt, now),
    ].join(', ');
  }
}

enum _CardAction { favourite, remove }

/// A document on Home: its first page, a progress line (in Recent), its
/// name on two lines and when it was opened.
class DocumentCard extends ConsumerStatefulWidget {
  const DocumentCard({
    super.key,
    required this.document,
    required this.metrics,
    required this.now,
    this.showProgress = true,
    this.pageLine = false,
    this.onRemove,
  });

  final Document document;
  final CardMetrics metrics;
  final DateTime now;
  final bool showProgress;

  /// "Page 48 of 212" as the second line instead of when it was opened
  /// (Continue reading at large text sizes).
  final bool pageLine;

  final void Function(Document)? onRemove;

  @override
  ConsumerState<DocumentCard> createState() => _DocumentCardState();
}

class _DocumentCardState extends ConsumerState<DocumentCard>
    with CardActions<DocumentCard> {
  @override
  Document get document => widget.document;

  @override
  void Function(Document)? get onRemove => widget.onRemove;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final metrics = widget.metrics;
    final pages = document.pageCount ?? 0;
    final openedAt = document.lastOpenedAt;
    final missing = this.missing;
    final nameStyle = cardNameStyle(context);
    final second = missing
        ? l10n.recentMissing
        : widget.pageLine && pages > 0
        ? l10n.recentProgress(document.lastPage.clamp(1, pages), pages)
        : openedAt == null
        ? null
        : openedAgo(l10n, openedAt, widget.now);
    return Semantics(
      button: true,
      excludeSemantics: true,
      label: describe(l10n, widget.now),
      onTap: open,
      onLongPress: showActions,
      child: GestureDetector(
        onTap: open,
        onLongPress: showActions,
        behavior: HitTestBehavior.opaque,
        child: SizedBox(
          width: metrics.width,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CardPage(
                path: document.thumbPath,
                width: metrics.width,
                faded: missing,
              ),
              if (widget.showProgress && !missing && pages > 0) ...[
                const SizedBox(height: Tokens.space2),
                CardProgress(document: document),
              ],
              const SizedBox(height: Tokens.space2),
              Text(
                cardName(
                  document.displayName,
                  nameStyle,
                  metrics.width,
                  metrics.scaler,
                  Directionality.of(context),
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: nameStyle,
              ),
              if (second != null)
                Text(
                  second,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: cardLineStyle(context, error: missing),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Continue reading, the first card in Recent: open, it shows the page
/// with a panel beside it ("Page 48 of 212"); [shrink] from 0 to 1 narrows
/// it to an ordinary card as the row slides.
class ContinueCard extends ConsumerStatefulWidget {
  const ContinueCard({
    super.key,
    required this.document,
    required this.metrics,
    required this.now,
    required this.shrink,
    required this.onRemove,
  });

  final Document document;
  final CardMetrics metrics;
  final DateTime now;
  final double shrink;
  final void Function(Document) onRemove;

  @override
  ConsumerState<ContinueCard> createState() => _ContinueCardState();
}

class _ContinueCardState extends ConsumerState<ContinueCard>
    with CardActions<ContinueCard> {
  @override
  Document get document => widget.document;

  @override
  void Function(Document)? get onRemove => widget.onRemove;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final metrics = widget.metrics;
    final shrink = widget.shrink.clamp(0.0, 1.0);
    final width = metrics.continueWidth - metrics.shrinkDistance * shrink;
    // The panel's words go over the first half; the card's own name comes
    // in over the second.
    final openFade = (1 - shrink * 2).clamp(0.0, 1.0);
    final cardFade = (shrink * 2 - 1).clamp(0.0, 1.0);
    final pages = document.pageCount ?? 0;
    final page = document.lastPage.clamp(1, math.max(pages, 1)).toInt();
    final openedAt = document.lastOpenedAt;
    final when = openedAt == null ? '' : openedAgo(l10n, openedAt, widget.now);
    final nameStyle = cardNameStyle(context);
    final wideNameStyle = nameStyle.copyWith(fontSize: 14, height: 20 / 14);
    final lineStyle = cardLineStyle(context);

    final panel = Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
        Tokens.space4,
        Tokens.space3,
        Tokens.space3,
        Tokens.space3,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            l10n.homeContinueReading,
            maxLines: 2,
            style: theme.textTheme.labelMedium?.copyWith(
              fontSize: 12,
              height: 16 / 12,
              color: theme.colorScheme.primary,
            ),
          ),
          if (pages > 0) ...[
            const SizedBox(height: Tokens.space1),
            Text(
              l10n.homePage(page),
              maxLines: 1,
              style: theme.textTheme.titleLarge,
            ),
            Text(
              l10n.homePageOf(pages),
              maxLines: 1,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );

    // One card: the page at its start, the words beside it, one outline
    // round both. Shrunk to the page's width, it's an ordinary card.
    final radius = BorderRadius.circular(PageWickDecor.of(context).cardRadius);
    return Semantics(
      button: true,
      excludeSemantics: true,
      label: pages > 0
          ? l10n.homeContinueLabel(document.displayName, page, pages)
          : describe(l10n, widget.now),
      onTap: open,
      onLongPress: showActions,
      child: GestureDetector(
        onTap: open,
        onLongPress: showActions,
        behavior: HitTestBehavior.opaque,
        child: SizedBox(
          width: width,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: metrics.pageHeight,
                child: Container(
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerLowest,
                    borderRadius: radius,
                  ),
                  foregroundDecoration: BoxDecoration(
                    borderRadius: radius,
                    border: Border.all(color: theme.colorScheme.outlineVariant),
                  ),
                  child: Row(
                    children: [
                      CardPage(
                        path: document.thumbPath,
                        width: metrics.width,
                        outlined: false,
                      ),
                      if (width > metrics.width)
                        Expanded(
                          // Laid out at its full width and cut off, so its
                          // words don't rewrap as the card narrows.
                          child: ClipRect(
                            child: OverflowBox(
                              alignment: AlignmentDirectional.centerStart,
                              minWidth: metrics.panelWidth,
                              maxWidth: metrics.panelWidth,
                              child: Opacity(opacity: openFade, child: panel),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              if (pages > 0) ...[
                const SizedBox(height: Tokens.space2),
                CardProgress(document: document),
              ],
              const SizedBox(height: Tokens.space2),
              Stack(
                children: [
                  if (openFade > 0)
                    Opacity(
                      opacity: openFade,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            cardName(
                              document.displayName,
                              wideNameStyle,
                              width,
                              metrics.scaler,
                              Directionality.of(context),
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: wideNameStyle,
                          ),
                          Text(when, maxLines: 1, style: lineStyle),
                        ],
                      ),
                    ),
                  if (cardFade > 0)
                    Opacity(
                      opacity: cardFade,
                      child: SizedBox(
                        width: metrics.width,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              cardName(
                                document.displayName,
                                nameStyle,
                                metrics.width,
                                metrics.scaler,
                                Directionality.of(context),
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: nameStyle,
                            ),
                            Text(
                              when,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: lineStyle,
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
