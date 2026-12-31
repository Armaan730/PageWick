import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/parts/windows_parts.dart' show MenuChoice;
import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';
import '../../app/windows_icons.dart';
import '../../core/platform/on_windows.dart';
import '../../core/storage/database.dart';
import '../../l10n/app_localizations.dart';
import '../opening/card_route.dart';
import 'library_repository.dart';
import 'recent_list.dart';

/// Sizes of the cards on Home, which grow with the text up to 1.5 times.
class CardMetrics {
  CardMetrics(BuildContext context)
    : scaler = MediaQuery.textScalerOf(context) {
    // At the names' size: Android enlarges big text less than small.
    final textScale = scaler.scale(12) / 12;
    largeText = textScale >= 1.5;
    width = baseWidth * textScale.clamp(1.0, 1.5);
  }

  static const baseWidth = 100.0;
  static const gap = Tokens.space2;
  static const edge = Tokens.space4;

  final TextScaler scaler;

  /// From 150% text: folders and tools then have fewer to a row.
  late final bool largeText;

  late final double width;

  double get pageHeight => width * 1.414;

  /// One line of 12/16 text (card names and the line under them).
  double get line => scaler.scale(12) * 16 / 12;

  /// A row of [documents]' cards: the page, the name and the line under it.
  /// Names take two lines only when one of them needs it, so a row of short
  /// names isn't followed by an empty line; nothing is cut off at any text
  /// size.
  double rowHeight(BuildContext context, List<Document> documents) {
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
    // A little room for rounding in the text's line heights.
    return pageHeight + Tokens.space2 + (nameLines + 1) * line + 2;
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

/// Card names, 12/16.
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
    final radius = BorderRadius.circular(
      this.radius ?? (onWindows ? 6 : Tokens.radius),
    );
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

/// Reading progress as a thin line.
class CardProgress extends StatelessWidget {
  const CardProgress({super.key, required this.document});

  final Document document;

  /// How thick it is.
  static double get height => onWindows ? 3 : 5;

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
          minHeight: height,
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

  /// The page the PDF opens out of, if it does.
  CardOrigin? get origin => null;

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
      openRecentDocument(context, document, from: origin);
    }
  }

  /// What the right mouse button offers on Windows.
  List<MenuChoice> menu() {
    final l10n = AppLocalizations.of(context);
    return [
      MenuChoice(WindowsIcons.pdf, l10n.passwordOpen, open),
      MenuChoice(
        document.isFavorite ? WindowsIcons.starFilled : WindowsIcons.star,
        document.isFavorite ? l10n.favouriteRemove : l10n.favouriteAdd,
        () => ref
            .read(libraryRepositoryProvider)
            .setFavorite(document.hash, !document.isFavorite),
      ),
      MenuChoice(
        WindowsIcons.remove,
        l10n.missingRemove,
        () => onRemove?.call(document),
      ),
    ];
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

/// A document on Home: its first page, its name on two lines and when it was
/// opened.
class DocumentCard extends ConsumerStatefulWidget {
  const DocumentCard({
    super.key,
    required this.document,
    required this.metrics,
    required this.now,
    this.onRemove,
  });

  final Document document;
  final CardMetrics metrics;
  final DateTime now;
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
    final openedAt = document.lastOpenedAt;
    final missing = this.missing;
    final nameStyle = cardNameStyle(context);
    final second = missing
        ? l10n.recentMissing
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
