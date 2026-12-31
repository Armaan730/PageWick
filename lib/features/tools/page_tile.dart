import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/parts/pop.dart';
import '../../app/parts/shape_badge.dart';
import '../../app/theme/tokens.dart';
import '../../core/platform/on_windows.dart';
import '../../l10n/app_localizations.dart';

/// Pages side by side, as many as fit: each at most [maxPageWidth] wide, as
/// tall as an A4 page, with its number underneath at any text size. Each is
/// on a card, whose margins count too.
class PageGridDelegate extends SliverGridDelegate {
  PageGridDelegate(BuildContext context, {this.maxPageWidth = 132})
    : _label = PageTile.labelGap + MediaQuery.textScalerOf(context).scale(16);

  static const gap = Tokens.space2;

  final double maxPageWidth;
  final double _label;

  @override
  SliverGridLayout getLayout(SliverConstraints constraints) => layoutFor(
    constraints.crossAxisExtent,
    reverse: axisDirectionIsReversed(constraints.crossAxisDirection),
  );

  /// Where the pages are in a grid this wide.
  SliverGridRegularTileLayout layoutFor(double width, {bool reverse = false}) {
    final columns = math.max(1, ((width + gap) / (maxPageWidth + gap)).ceil());
    final tile = math.max(0.0, (width - (columns - 1) * gap) / columns);
    final page = math.max(0.0, tile - 2 * PageTile.cardMargin);
    final height = page * 1.415 + _label + 2 * PageTile.cardMargin;
    return SliverGridRegularTileLayout(
      crossAxisCount: columns,
      mainAxisStride: height + gap,
      crossAxisStride: tile + gap,
      childMainAxisExtent: height,
      childCrossAxisExtent: tile,
      reverseCrossAxis: reverse,
    );
  }

  @override
  bool shouldRelayout(PageGridDelegate old) =>
      old.maxPageWidth != maxPageWidth || old._label != _label;
}

/// A white page, shaped [aspectRatio] (width over height).
class PageSheet extends StatelessWidget {
  const PageSheet({super.key, required this.aspectRatio, required this.child});

  final double aspectRatio;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(onWindows ? 3 : Tokens.space2);
    return Center(
      child: AspectRatio(
        aspectRatio: aspectRatio,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: radius,
            boxShadow: onWindows
                ? const [
                    BoxShadow(color: Color(0x33000000), spreadRadius: 1),
                    BoxShadow(
                      color: Color(0x14000000),
                      blurRadius: 4,
                      offset: Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: ClipRRect(borderRadius: radius, child: child),
        ),
      ),
    );
  }
}

/// One page in a tool's grid, with its number underneath. A tap selects it;
/// holding it either drags it ([onDragOver]) or does [onHold].
class PageTile<T extends Object> extends StatelessWidget {
  const PageTile({
    super.key,
    required this.id,
    required this.page,
    required this.number,
    required this.pageCount,
    required this.selected,
    required this.onTap,
    this.onHold,
    this.note,
    this.noteLabel,
    this.onDragStarted,
    this.onDragOver,
    this.dragged = 1,
  });

  /// Between a page and its number.
  static const labelGap = Tokens.space1;

  /// Round the page on its card.
  static const cardMargin = 10.0;

  /// Tells the pages apart while dragging.
  final T id;

  /// The page itself, a [PageSheet].
  final Widget page;
  final int number;
  final int pageCount;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback? onHold;

  /// Said after the number: "was 8".
  final String? note;
  final String? noteLabel;

  final VoidCallback? onDragStarted;

  /// Another page, by id, is being dragged over this one.
  final void Function(T dragged)? onDragOver;

  /// How many pages move when this one is dragged.
  final int dragged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colours = Theme.of(context).colorScheme;
    final onCard = selected ? colours.onPrimaryContainer : null;
    final style = Theme.of(context).textTheme.labelMedium!.copyWith(
      height: 16 / 12,
      fontFeatures: const [FontFeature.tabularFigures()],
      color: onCard ?? (selected ? colours.primary : colours.onSurface),
      fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
    );
    final position = l10n.pageOfCount(number, pageCount);
    final label = Text.rich(
      TextSpan(
        text: '$number',
        children: [
          if (note case final note?)
            TextSpan(
              text: ', $note',
              style: TextStyle(
                color: onCard ?? colours.onSurfaceVariant,
                fontWeight: FontWeight.w400,
              ),
            ),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      semanticsLabel: noteLabel == null ? position : '$position, $noteLabel',
      style: style,
    );
    Widget column = Column(
      children: [
        Expanded(child: page),
        const SizedBox(height: labelGap),
        label,
      ],
    );

    column = Padding(padding: const EdgeInsets.all(cardMargin), child: column);

    // One TalkBack stop per page: "Page 3 of 5", selected or not.
    final corners = BorderRadius.circular(selected ? 28 : Tokens.space4);
    Widget tile = MergeSemantics(
      child: Semantics(
        selected: selected,
        child: InkWell(
          onTap: onTap,
          onLongPress: onHold,
          borderRadius: corners,
          child: column,
        ),
      ),
    );

    tile = Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: Material(
            color: selected
                ? colours.primaryContainer
                : colours.surfaceContainer,
            shape: RoundedRectangleBorder(borderRadius: corners),
            child: tile,
          ),
        ),
        PositionedDirectional(
          top: -4,
          end: -4,
          child: IgnorePointer(
            child: Pop(
              key: ValueKey(id),
              on: selected,
              child: selected
                  ? const ShapeBadge(
                      icon: Icons.check,
                      shape: BadgeShape.bright,
                      size: 34,
                    )
                  : const SizedBox.shrink(),
            ),
          ),
        ),
      ],
    );

    final over = onDragOver;
    if (over == null) return tile;
    return LayoutBuilder(
      builder: (context, box) => DragTarget<T>(
        onWillAcceptWithDetails: (details) {
          if (details.data != id) over(details.data);
          return true;
        },
        builder: (context, _, _) => LongPressDraggable<T>(
          data: id,
          onDragStarted: onDragStarted,
          // The page lifted under the finger, at its size in the grid.
          feedback: SizedBox(
            width: box.maxWidth,
            height: box.maxHeight * 0.85,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(child: Opacity(opacity: 0.9, child: page)),
                if (dragged > 1)
                  PositionedDirectional(
                    top: -8,
                    start: -8,
                    child: _DragCount(dragged),
                  ),
              ],
            ),
          ),
          childWhenDragging: Opacity(opacity: 0.3, child: column),
          child: tile,
        ),
      ),
    );
  }
}

/// How many pages are moving, on the one under the finger.
class _DragCount extends StatelessWidget {
  const _DragCount(this.count);

  final int count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.primary,
      shape: const StadiumBorder(),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Tokens.space3,
          vertical: Tokens.space1,
        ),
        child: Text(
          '$count',
          style: theme.textTheme.titleSmall?.copyWith(
            color: theme.colorScheme.onPrimary,
          ),
        ),
      ),
    );
  }
}
