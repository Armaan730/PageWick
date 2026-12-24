import 'dart:ui' show PathMetric;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/error_view.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';
import '../../core/storage/database.dart';
import '../../core/storage/settings_store.dart';
import '../../l10n/app_localizations.dart';
import 'home_cards.dart';
import 'home_feed.dart';
import 'home_tools.dart';
import 'recent_list.dart';

/// Whether Favourites on Home is folded down to its heading; remembered.
class FavouritesFoldedNotifier extends Notifier<bool> {
  @override
  bool build() => ref.watch(settingsStoreProvider).favouritesFolded;

  Future<void> toggle() async {
    state = !state;
    await ref.read(settingsStoreProvider).setFavouritesFolded(state);
  }
}

final favouritesFoldedProvider =
    NotifierProvider<FavouritesFoldedNotifier, bool>(
      FavouritesFoldedNotifier.new,
    );

/// Home: Recent, Favourites and Tools, one under another. Gets back to
/// what you were reading, and starts something new.
class HomeTab extends ConsumerStatefulWidget {
  const HomeTab({super.key, required this.onBrowseFolders});

  /// Goes to the Folders tab (Recent's empty box).
  final VoidCallback onBrowseFolders;

  @override
  ConsumerState<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends ConsumerState<HomeTab> {
  /// Cards removed from Recent whose database change hasn't arrived yet,
  /// with when they were last opened then: once that changes (taken out of
  /// Recent, or opened again), the card follows the database again.
  final _hidden = <String, DateTime?>{};

  void _remove(Document document) {
    setState(() => _hidden[document.hash] = document.lastOpenedAt);
    removeFromRecentWithUndo(
      context,
      ref,
      document,
      onUndone: () {
        if (mounted) setState(() => _hidden.remove(document.hash));
      },
    );
  }

  void _seeAll({required bool favourites}) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => RecentListScreen(favouritesOnly: favourites),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ref
        .watch(recentDocumentsProvider)
        .when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => const ErrorView(),
          data: (all) {
            final opened = {for (final d in all) d.hash: d.lastOpenedAt};
            // A favourite stays in the list after leaving Recent, so a hash
            // still there doesn't mean its removal hasn't arrived.
            _hidden.removeWhere(
              (hash, at) => !opened.containsKey(hash) || opened[hash] != at,
            );
            int newestFirst(Document a, Document b) =>
                (b.lastOpenedAt ?? DateTime(0)).compareTo(
                  a.lastOpenedAt ?? DateTime(0),
                );
            final recent = [
              for (final d in all)
                if (d.lastOpenedAt != null && !_hidden.containsKey(d.hash)) d,
            ]..sort(newestFirst);
            final favourites = [
              for (final d in all)
                if (d.isFavorite) d,
            ]..sort(newestFirst);
            final now = DateTime.now();
            if (PageWickDecor.of(context).floatingBars) {
              return HomeFeed(
                recent: recent,
                favourites: favourites,
                now: now,
                onRemove: _remove,
                onSeeAll: _seeAll,
                onBrowseFolders: widget.onBrowseFolders,
              );
            }
            final folded = ref.watch(favouritesFoldedProvider);
            final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
            return ListView(
              padding: const EdgeInsets.only(bottom: Tokens.space4),
              children: [
                _BlockHeading(
                  title: l10n.tabRecent,
                  seeAll: recent.isEmpty
                      ? null
                      : () => _seeAll(favourites: false),
                  seeAllLabel: l10n.homeSeeAllRecent,
                ),
                if (recent.isEmpty)
                  EmptyRecent(onBrowseFolders: widget.onBrowseFolders)
                else
                  _RecentRow(documents: recent, now: now, onRemove: _remove),
                if (favourites.isNotEmpty) ...[
                  _BlockHeading(
                    title: l10n.favouritesTitle,
                    seeAll: () => _seeAll(favourites: true),
                    seeAllLabel: l10n.homeSeeAllFavourites,
                    folded: folded,
                    onFold: ref.read(favouritesFoldedProvider.notifier).toggle,
                  ),
                  // Folds up to the heading, and opens again, smoothly.
                  AnimatedSize(
                    duration: still
                        ? Duration.zero
                        : const Duration(milliseconds: 200),
                    curve: Easing.emphasizedDecelerate,
                    alignment: Alignment.topCenter,
                    child: folded
                        ? const SizedBox(width: double.infinity)
                        : CardRow(documents: favourites, now: now),
                  ),
                ],
                _BlockHeading(title: l10n.homeTools),
                const ToolsPanel(),
              ],
            );
          },
        );
  }
}

/// A block's heading: its name, and See all at the end.
class _BlockHeading extends StatelessWidget {
  const _BlockHeading({
    required this.title,
    this.seeAll,
    this.seeAllLabel,
    this.folded = false,
    this.onFold,
  });

  final String title;
  final VoidCallback? seeAll;
  final String? seeAllLabel;

  /// With [onFold], an arrow at the end hides the block's cards ([folded])
  /// or shows them again.
  final bool folded;
  final VoidCallback? onFold;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final seeAll = this.seeAll;
    return Padding(
      padding: const EdgeInsetsDirectional.only(
        start: Tokens.space4,
        end: Tokens.space2,
        top: Tokens.space1,
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text(title, style: theme.textTheme.titleMedium),
              ),
            ),
            if (seeAll != null)
              TextButton(
                onPressed: seeAll,
                child: Text(l10n.homeSeeAll, semanticsLabel: seeAllLabel),
              ),
            if (onFold != null)
              IconButton(
                onPressed: onFold,
                tooltip: folded
                    ? l10n.homeShowFavourites
                    : l10n.homeHideFavourites,
                icon: Icon(folded ? Icons.expand_more : Icons.expand_less),
              ),
          ],
        ),
      ),
    );
  }
}

/// Before the first PDF: a quiet box waiting to be filled.
class EmptyRecent extends StatelessWidget {
  const EmptyRecent({super.key, required this.onBrowseFolders});

  final VoidCallback onBrowseFolders;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Tokens.space4),
      child: CustomPaint(
        painter: _DashedBorder(
          color: scheme.outlineVariant,
          radius: PageWickDecor.of(context).cardRadius,
        ),
        child: Padding(
          padding: const EdgeInsets.all(Tokens.space6),
          child: Column(
            children: [
              Text(
                l10n.recentEmpty,
                textAlign: TextAlign.center,
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: Tokens.space4),
              OutlinedButton.icon(
                onPressed: onBrowseFolders,
                icon: const Icon(Icons.folder_open_outlined),
                label: Text(l10n.recentBrowse),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A 1px dashed outline.
class _DashedBorder extends CustomPainter {
  const _DashedBorder({required this.color, required this.radius});

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final outline = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(0.5),
          Radius.circular(radius),
        ),
      );
    const dash = 5.0;
    const gap = 4.0;
    for (final PathMetric metric in outline.computeMetrics()) {
      for (var at = 0.0; at < metric.length; at += dash + gap) {
        canvas.drawPath(metric.extractPath(at, at + dash), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorder old) =>
      old.color != color || old.radius != radius;
}

/// Which of [documents] is Continue reading: the newest whose file is still
/// there, or -1. A missing one before it keeps its place as an ordinary
/// card, marked.
int continueIndex(WidgetRef ref, List<Document> documents) {
  for (var i = 0; i < documents.length; i++) {
    final exists = ref.watch(recentFileExistsProvider(documents[i].path));
    if (exists.value != false) return i;
  }
  return -1;
}

/// Recent: Continue reading first, then the other cards, newest first.
class _RecentRow extends ConsumerWidget {
  const _RecentRow({
    required this.documents,
    required this.now,
    required this.onRemove,
  });

  final List<Document> documents;
  final DateTime now;
  final void Function(Document) onRemove;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final metrics = CardMetrics(context);
    final continueAt = continueIndex(ref, documents);
    // From 150% text it's an ordinary card that says which page.
    if (metrics.largeText || continueAt < 0) {
      return CardRow(
        documents: documents,
        now: now,
        onRemove: onRemove,
        pageLineFor: continueAt < 0 ? null : documents[continueAt].hash,
      );
    }
    final continued = documents[continueAt];
    final rest = [
      for (final d in documents)
        if (d.hash != continued.hash) d,
    ];
    return _Row(
      // Opening another PDF makes it Continue reading: the row starts
      // again with that card open.
      key: ValueKey(continued.hash),
      height: metrics.rowHeight(
        context,
        documents,
        progress: true,
        continueCard: true,
      ),
      snap: (offset) => offset < metrics.shrinkDistance
          ? (offset < metrics.shrinkDistance / 2 ? 0 : metrics.shrinkDistance)
          : metrics.shrinkDistance +
                ((offset - metrics.shrinkDistance) / metrics.step)
                        .roundToDouble() *
                    metrics.step,
      slivers: [
        SliverPersistentHeader(
          delegate: _ContinueHeader(
            document: continued,
            metrics: metrics,
            now: now,
            onRemove: onRemove,
          ),
        ),
        _cards(rest, metrics, now, onRemove: onRemove),
        const SliverPadding(
          padding: EdgeInsetsDirectional.only(
            end: CardMetrics.edge - CardMetrics.gap,
          ),
        ),
      ],
    );
  }
}

/// Continue reading as a header that narrows while the row slides, its
/// start held still, then slides away like any card.
class _ContinueHeader extends SliverPersistentHeaderDelegate {
  _ContinueHeader({
    required this.document,
    required this.metrics,
    required this.now,
    required this.onRemove,
  });

  final Document document;
  final CardMetrics metrics;
  final DateTime now;
  final void Function(Document) onRemove;

  @override
  double get maxExtent =>
      CardMetrics.edge + metrics.continueWidth + CardMetrics.gap;

  @override
  double get minExtent => CardMetrics.edge + metrics.width + CardMetrics.gap;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlaps) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(
        start: CardMetrics.edge,
        end: CardMetrics.gap,
      ),
      child: Align(
        alignment: AlignmentDirectional.topStart,
        child: ContinueCard(
          document: document,
          metrics: metrics,
          now: now,
          shrink: shrinkOffset / metrics.shrinkDistance,
          onRemove: onRemove,
        ),
      ),
    );
  }

  @override
  bool shouldRebuild(_ContinueHeader old) =>
      old.document != document ||
      old.metrics.width != metrics.width ||
      old.now != now;
}

/// Favourites (and Recent at large text sizes): ordinary cards.
class CardRow extends StatelessWidget {
  const CardRow({
    super.key,
    required this.documents,
    required this.now,
    this.onRemove,
    this.pageLineFor,
    this.start = CardMetrics.edge,
    bool? showProgress,
  }) : showProgress = showProgress ?? onRemove != null;

  final List<Document> documents;
  final DateTime now;

  /// Null for Favourites, which have no progress line or Remove from Recent.
  final void Function(Document)? onRemove;
  final bool showProgress;

  /// Where the first card starts.
  final double start;

  /// The card that shows "Page 48 of 212" (Continue reading, large text).
  final String? pageLineFor;

  @override
  Widget build(BuildContext context) {
    final metrics = CardMetrics(context);
    return _Row(
      height: metrics.rowHeight(context, documents, progress: showProgress),
      snap: (offset) => (offset / metrics.step).roundToDouble() * metrics.step,
      slivers: [
        SliverPadding(padding: EdgeInsetsDirectional.only(start: start)),
        _cards(
          documents,
          metrics,
          now,
          onRemove: onRemove,
          pageLineFor: pageLineFor,
          showProgress: showProgress,
        ),
        const SliverPadding(
          padding: EdgeInsetsDirectional.only(
            end: CardMetrics.edge - CardMetrics.gap,
          ),
        ),
      ],
    );
  }
}

Widget _cards(
  List<Document> documents,
  CardMetrics metrics,
  DateTime now, {
  void Function(Document)? onRemove,
  String? pageLineFor,
  bool showProgress = true,
}) => SliverList.builder(
  itemCount: documents.length,
  itemBuilder: (context, i) => Padding(
    padding: const EdgeInsetsDirectional.only(end: CardMetrics.gap),
    child: Align(
      alignment: AlignmentDirectional.topStart,
      child: DocumentCard(
        key: ValueKey(documents[i].hash),
        document: documents[i],
        metrics: metrics,
        now: now,
        showProgress: showProgress,
        pageLine: documents[i].hash == pageLineFor,
        onRemove: onRemove,
      ),
    ),
  ),
);

/// A row of cards that slides sideways and settles on a card.
class _Row extends StatelessWidget {
  const _Row({
    super.key,
    required this.height,
    required this.snap,
    required this.slivers,
  });

  final double height;
  final double Function(double offset) snap;
  final List<Widget> slivers;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: CustomScrollView(
        scrollDirection: Axis.horizontal,
        physics: _SnapPhysics(snap: snap),
        slivers: slivers,
      ),
    );
  }
}

/// Settles where [snap] says, given where a fling would have stopped.
class _SnapPhysics extends ScrollPhysics {
  const _SnapPhysics({required this.snap, super.parent});

  final double Function(double offset) snap;

  @override
  _SnapPhysics applyTo(ScrollPhysics? ancestor) =>
      _SnapPhysics(snap: snap, parent: buildParent(ancestor));

  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) {
    if (position.outOfRange) {
      return super.createBallisticSimulation(position, velocity);
    }
    final natural = super.createBallisticSimulation(position, velocity);
    final end = natural?.x(double.infinity) ?? position.pixels;
    final target = snap(end)
        .clamp(position.minScrollExtent, position.maxScrollExtent);
    final tolerance = toleranceFor(position);
    if ((target - position.pixels).abs() < tolerance.distance) return null;
    return ScrollSpringSimulation(
      spring,
      position.pixels,
      target,
      velocity,
      tolerance: tolerance,
    );
  }
}
