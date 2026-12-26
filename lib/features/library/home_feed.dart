import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/parts/in_turn.dart';
import '../../app/parts/joined_buttons.dart';
import '../../app/parts/large_app_bar.dart';
import '../../app/parts/shape_badge.dart';
import '../../app/parts/wick.dart';
import '../../app/parts/wick_motion.dart';
import '../../app/readable_width.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';
import '../../core/storage/database.dart';
import '../../l10n/app_localizations.dart';
import '../opening/card_route.dart';
import 'home_cards.dart';
import 'home_tab.dart';
import 'home_tools.dart';

/// Home: Continue reading as one big card, then a row of
/// covers that is either Recent or Favourites, then Tools.
class HomeFeed extends ConsumerStatefulWidget {
  const HomeFeed({
    super.key,
    required this.recent,
    required this.favourites,
    required this.now,
    required this.onRemove,
    required this.onSeeAll,
    required this.onBrowseFolders,
  });

  /// Both newest first.
  final List<Document> recent;
  final List<Document> favourites;
  final DateTime now;
  final void Function(Document) onRemove;
  final void Function({required bool favourites}) onSeeAll;
  final VoidCallback onBrowseFolders;

  @override
  ConsumerState<HomeFeed> createState() => _HomeFeedState();
}

class _HomeFeedState extends ConsumerState<HomeFeed> {
  bool _favourites = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final HomeFeed(:recent, :favourites, :now) = widget;
    final continueAt = continueIndex(ref, recent);
    final rest = [
      for (final (i, document) in recent.indexed)
        if (i != continueAt) document,
    ];
    final shown = _favourites ? favourites : rest;
    final edges = readableInsets(
      context,
      const EdgeInsets.symmetric(horizontal: Tokens.space4),
    );

    return ListView(
      padding: EdgeInsets.only(bottom: Tokens.space4 + dockInset(context)),
      children: [
        if (continueAt >= 0)
          Padding(
            padding: edges,
            child: ContinueHero(
              document: recent[continueAt],
              now: now,
              onRemove: widget.onRemove,
            ),
          ),
        if (recent.isEmpty && favourites.isEmpty)
          EmptyRecent(onBrowseFolders: widget.onBrowseFolders)
        else ...[
          const SizedBox(height: Tokens.space3),
          Padding(
            padding: edges,
            child: Row(
              children: [
                Expanded(
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: JoinedButtons(
                      choices: [
                        (false, l10n.tabRecent),
                        (true, l10n.favouritesTitle),
                      ],
                      chosen: _favourites,
                      onChosen: (favourites) =>
                          setState(() => _favourites = favourites),
                    ),
                  ),
                ),
                if (_favourites ? favourites.isNotEmpty : recent.isNotEmpty)
                  TextButton(
                    onPressed: () => widget.onSeeAll(favourites: _favourites),
                    child: Text(
                      l10n.homeSeeAll,
                      semanticsLabel: _favourites
                          ? l10n.homeSeeAllFavourites
                          : l10n.homeSeeAllRecent,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: Tokens.space3),
          // From the side its button is on, like the library's tabs.
          InTurn(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : Tokens.tabEnter,
            from: Offset(_favourites ? 0.08 : -0.08, 0),
            alignment: AlignmentDirectional.topStart,
            // Each row starts at its own beginning.
            child: KeyedSubtree(
              key: ValueKey(_favourites),
              child: shown.isNotEmpty
                  ? CardRow(
                      documents: shown,
                      now: now,
                      start: edges.left,
                      onRemove: _favourites ? null : widget.onRemove,
                    )
                  : Padding(
                      padding: edges.copyWith(top: Tokens.space2),
                      child: Text(
                        _favourites
                            ? l10n.allPdfsNoFavourites
                            : recent.isEmpty
                            ? l10n.recentEmpty
                            : l10n.homeNoOtherRecent,
                        style: TextStyle(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
            ),
          ),
        ],
        Padding(
          padding: edges.copyWith(top: Tokens.space4, bottom: Tokens.space1),
          child: Semantics(
            header: true,
            child: Text(
              l10n.homeTools,
              style: theme.textTheme.titleLarge?.copyWith(fontSize: 18),
            ),
          ),
        ),
        const ToolsPanel(),
      ],
    );
  }
}

/// Continue reading: the PDF opened last on a card of its own, with how far
/// it has been read as a wick burning down.
class ContinueHero extends ConsumerStatefulWidget {
  const ContinueHero({
    super.key,
    required this.document,
    required this.now,
    required this.onRemove,
  });

  final Document document;
  final DateTime now;
  final void Function(Document) onRemove;

  @override
  ConsumerState<ContinueHero> createState() => _ContinueHeroState();
}

class _ContinueHeroState extends ConsumerState<ContinueHero>
    with CardActions<ContinueHero> {
  static const _coverWidth = 104.0;
  static const _coverTilt = -5 * math.pi / 180;
  static const _coverRadius = 14.0;
  final _page = GlobalKey();

  @override
  Document get document => widget.document;

  @override
  void Function(Document)? get onRemove => widget.onRemove;

  @override
  CardOrigin get origin => CardOrigin(
    page: _page,
    picture: document.thumbPath,
    tilt: _coverTilt,
    radius: _coverRadius,
  );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final decor = PageWickDecor.of(context);
    final colour = decor.hero, onColour = decor.onHero;
    final pages = document.pageCount ?? 0;
    final page = document.lastPage.clamp(1, math.max(pages, 1)).toInt();
    final name = document.displayName.replaceFirst(
      RegExp(r'\.pdf$', caseSensitive: false),
      '',
    );
    // The words need the whole card with large text.
    final large = CardMetrics(context).largeText;

    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.homeContinueReading,
              style: TextStyle(fontSize: 14, color: onColour),
            ),
            const SizedBox(height: Tokens.space1),
            Text(
              name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: large ? 20 : 25,
                height: 1.1,
                letterSpacing: -0.4,
                fontWeight: FontWeight.w700,
                color: onColour,
              ),
            ),
          ],
        ),
        const SizedBox(height: Tokens.space2),
        // Another PDF starts afresh: only pages read in this one burn.
        BurningWick(
          key: ValueKey(document.hash),
          page: page,
          pages: math.max(pages, 1),
          builder: (context, motion) => Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            spacing: Tokens.space3,
            children: [
              Expanded(
                child: pages < 1
                    ? const SizedBox.shrink()
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // The light then paints only the wick.
                          RepaintBoundary(
                            child: Wick(
                              value: page / pages,
                              colour: decor.barMark,
                              track: onColour.withValues(alpha: 0.28),
                              motion: motion.frame,
                            ),
                          ),
                          const SizedBox(height: 2),
                          ValueListenableBuilder(
                            valueListenable: motion.page,
                            builder: (context, page, _) => Text(
                              l10n.recentProgress(page, pages),
                              style: TextStyle(fontSize: 14, color: onColour),
                            ),
                          ),
                        ],
                      ),
              ),
              ShapeBadge(
                icon: Icons.arrow_forward,
                shape: BadgeShape.bright,
                size: 56,
                turn: motion.turn,
              ),
            ],
          ),
        ),
      ],
    );

    return Semantics(
      button: true,
      excludeSemantics: true,
      label: pages > 0
          ? l10n.homeContinueLabel(document.displayName, page, pages)
          : describe(l10n, widget.now),
      onTap: open,
      onLongPress: showActions,
      child: Material(
        color: colour,
        clipBehavior: Clip.antiAlias,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(40)),
        ),
        child: InkWell(
          onTap: open,
          onLongPress: showActions,
          child: Stack(
            children: [
              // The page lies askew and runs off the card's lower edge.
              if (!large)
                PositionedDirectional(
                  start: 20,
                  top: 26,
                  child: Transform.rotate(
                    angle: _coverTilt,
                    child: DecoratedBox(
                      decoration: const BoxDecoration(
                        boxShadow: [
                          BoxShadow(
                            color: Color(0x59000000),
                            blurRadius: 20,
                            offset: Offset(0, 8),
                          ),
                        ],
                      ),
                      child: CardPage(
                        key: _page,
                        path: document.thumbPath,
                        width: _coverWidth,
                        radius: _coverRadius,
                      ),
                    ),
                  ),
                ),
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 176),
                child: Padding(
                  padding: EdgeInsetsDirectional.fromSTEB(
                    large ? 24 : 20 + _coverWidth + 18,
                    20,
                    16,
                    16,
                  ),
                  child: words,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
