import 'dart:ui' show PathMetric;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/error_view.dart';
import '../../app/parts/windows_parts.dart';
import '../../app/theme/tokens.dart';
import '../../app/windows_icons.dart';
import '../../core/platform/on_windows.dart';
import '../../core/storage/database.dart';
import '../../l10n/app_localizations.dart';
import 'home_cards.dart';
import 'home_feed.dart';
import 'recent_list.dart';
import 'windows_home.dart';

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

            if (onWindows) {
              return WindowsHome(
                recent: recent,
                now: now,
                onRemove: _remove,
                onSeeAll: () => _seeAll(favourites: false),
                onBrowseFolders: widget.onBrowseFolders,
              );
            }
            return HomeFeed(
              recent: recent,
              favourites: favourites,
              now: now,
              onRemove: _remove,
              onSeeAll: _seeAll,
              onBrowseFolders: widget.onBrowseFolders,
            );
          },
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
    final inside = Padding(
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
            icon: Icon(
              onWindows ? WindowsIcons.folder : Icons.folder_open_outlined,
            ),
            label: Text(l10n.recentBrowse),
          ),
        ],
      ),
    );
    if (onWindows) return WindowsCard(child: inside);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Tokens.space4),
      child: CustomPaint(
        painter: _DashedBorder(
          color: scheme.outlineVariant,
          radius: Tokens.radius,
        ),
        child: inside,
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

/// Recent or Favourites: a row of cards that slides sideways and settles on
/// a card.
class CardRow extends StatelessWidget {
  const CardRow({
    super.key,
    required this.documents,
    required this.now,
    required this.start,
    this.onRemove,
  });

  final List<Document> documents;
  final DateTime now;

  /// Where the first card starts.
  final double start;

  /// Null for Favourites, which have no Remove from Recent.
  final void Function(Document)? onRemove;

  @override
  Widget build(BuildContext context) {
    final metrics = CardMetrics(context);
    return SizedBox(
      height: metrics.rowHeight(context, documents),
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        physics: _SnapPhysics(
          snap: (offset) =>
              (offset / metrics.step).roundToDouble() * metrics.step,
        ),
        padding: EdgeInsetsDirectional.only(
          start: start,
          end: CardMetrics.edge - CardMetrics.gap,
        ),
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
              onRemove: onRemove,
            ),
          ),
        ),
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
