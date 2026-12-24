import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/parts/floating_dock.dart';
import '../../app/theme/app_theme.dart';
import '../../core/storage/tables.dart';
import '../../l10n/app_localizations.dart';
import '../opening/open_document.dart';
import 'reader_bars.dart';
import 'reader_controller.dart';

/// What the text selection menu offers: Highlight first, as the most used,
/// then Copy, Select all, Comment (highlight and write a comment in one go),
/// Share, Underline and Strikethrough. Android moves what doesn't fit into
/// the menu's overflow.
///
/// Copy and Share follow [allowsCopying], the PDF's real permission: pdfrx
/// reads the wrong bit for its own Copy (docs/gotchas.md). [onSelectAll] is
/// null once everything is selected, and is all there is when nothing is (a
/// long-press on an empty part of a page).
List<ContextMenuButtonItem> selectionMenuItems(
  AppLocalizations l10n, {
  required bool hasSelection,
  required bool allowsCopying,
  required VoidCallback? onSelectAll,
  required VoidCallback onCopy,
  required VoidCallback onShare,
  required void Function(AnnotationKind kind, {bool comment}) onMark,
}) => [
  if (hasSelection)
    ContextMenuButtonItem(
      label: l10n.markHighlight,
      onPressed: () => onMark(AnnotationKind.highlight),
    ),
  if (hasSelection && allowsCopying)
    ContextMenuButtonItem(type: ContextMenuButtonType.copy, onPressed: onCopy),
  if (onSelectAll != null)
    ContextMenuButtonItem(
      type: ContextMenuButtonType.selectAll,
      onPressed: onSelectAll,
    ),
  if (hasSelection) ...[
    ContextMenuButtonItem(
      label: l10n.commentTitle,
      onPressed: () => onMark(AnnotationKind.highlight, comment: true),
    ),
    if (allowsCopying)
      ContextMenuButtonItem(label: l10n.shareText, onPressed: onShare),
    ContextMenuButtonItem(
      label: l10n.markUnderline,
      onPressed: () => onMark(AnnotationKind.underline),
    ),
    ContextMenuButtonItem(
      label: l10n.markStrikeout,
      onPressed: () => onMark(AnnotationKind.strikeout),
    ),
  ],
];

/// The same as a dock, for the styles where bars float: what's used most in
/// sight, with Share and Select all behind More.
class SelectionDock extends StatelessWidget {
  const SelectionDock({
    super.key,
    required this.hasSelection,
    required this.allowsCopying,
    required this.onSelectAll,
    required this.onCopy,
    required this.onShare,
    required this.onMark,
  });

  final bool hasSelection;
  final bool allowsCopying;
  final VoidCallback? onSelectAll;
  final VoidCallback onCopy;
  final VoidCallback onShare;
  final void Function(AnnotationKind kind, {bool comment}) onMark;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final onSelectAll = this.onSelectAll;
    final selectAll = DockTool(
      icon: const Icon(Icons.select_all),
      label: l10n.toolsSelectAll,
      onPressed: onSelectAll,
    );
    final canShare = hasSelection && allowsCopying;
    return FloatingDock(
      label: l10n.textToolsLabel,
      tools: !hasSelection
          ? [selectAll]
          : [
              if (allowsCopying)
                DockTool(
                  icon: const Icon(Icons.copy),
                  label: MaterialLocalizations.of(context).copyButtonLabel,
                  onPressed: onCopy,
                ),
              DockTool(
                icon: const Icon(Icons.format_color_fill),
                label: l10n.markHighlight,
                first: true,
                onPressed: () => onMark(AnnotationKind.highlight),
              ),
              DockTool(
                icon: const Icon(Icons.format_underlined),
                label: l10n.markUnderline,
                onPressed: () => onMark(AnnotationKind.underline),
              ),
              DockTool(
                icon: const Icon(Icons.format_strikethrough),
                label: l10n.dockStrike,
                onPressed: () => onMark(AnnotationKind.strikeout),
              ),
              DockTool(
                icon: const Icon(Icons.add_comment_outlined),
                label: l10n.commentTitle,
                onPressed: () =>
                    onMark(AnnotationKind.highlight, comment: true),
              ),
              if (canShare)
                MenuAnchor(
                  menuChildren: [
                    MenuItemButton(
                      leadingIcon: const Icon(Icons.share_outlined),
                      onPressed: onShare,
                      child: Text(l10n.shareText),
                    ),
                    if (onSelectAll != null)
                      MenuItemButton(
                        leadingIcon: const Icon(Icons.select_all),
                        onPressed: onSelectAll,
                        child: Text(l10n.toolsSelectAll),
                      ),
                  ],
                  builder: (context, menu, _) => DockTool(
                    icon: const Icon(Icons.more_vert),
                    label: l10n.dockMore,
                    onPressed: () => menu.isOpen ? menu.close() : menu.open(),
                  ),
                )
              else if (onSelectAll != null)
                selectAll,
            ],
    );
  }
}

/// The text selection menu, kept clear of the reader's bars while they show.
/// It fills the viewer, and places the menu inside itself.
class ReaderSelectionMenu extends ConsumerWidget {
  const ReaderSelectionMenu({
    super.key,
    required this.document,
    required this.start,
    required this.end,
    required this.items,
    this.dock,
  });

  final OpenedDocument document;

  /// Where the selection starts and ends, in the viewer.
  final Offset start;
  final Offset end;
  final List<ContextMenuButtonItem> items;

  /// Shown instead of a menu of [items] where bars float.
  final SelectionDock? dock;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final barsVisible = ref.watch(
      readerProvider(document).select((s) => s.barsVisible),
    );
    final media = MediaQuery.of(context);
    final bars = ReaderInsets.of(context);
    final top = barsVisible ? bars.top : media.padding.top;
    final bottom =
        media.size.height - (barsVisible ? bars.bottom : media.padding.bottom);
    final dock = PageWickDecor.of(context).floatingBars ? this.dock : null;
    final anchors = selectionMenuAnchors(
      start,
      end,
      top: top,
      bottom: bottom,
      height: dock == null ? kMinInteractiveDimension : dockHeight,
    );
    if (anchors == null) return const SizedBox.shrink();
    if (dock != null) {
      // A FloatingDock keeps 12 clear on every side, which is its distance
      // from the text above; under it the handles need more.
      const around = 2 * 12.0;
      return MediaQuery.removePadding(
        context: context,
        removeBottom: true,
        child: CustomSingleChildLayout(
          delegate: TextSelectionToolbarLayoutDelegate(
            anchorAbove: anchors.primaryAnchor,
            anchorBelow:
                anchors.secondaryAnchor! +
                const Offset(
                  0,
                  TextSelectionToolbar.kToolbarContentDistanceBelow - 12,
                ),
            fitsAbove: anchors.primaryAnchor.dy - dockHeight - around >= top,
          ),
          child: dock,
        ),
      );
    }
    return MediaQuery(
      // The toolbar goes above the text only when it fits under this.
      data: media.copyWith(padding: media.padding.copyWith(top: top)),
      child: AdaptiveTextSelectionToolbar.buttonItems(
        anchors: anchors,
        buttonItems: items,
      ),
    );
  }
}

/// Where the menu goes for a selection from [start] to [end], when only the
/// space between [top] and [bottom] is free: above the selection, or below
/// it, or just under [top] when the selection fills the space (Select all).
/// Null when the selection has been scrolled out of sight. [height] is the
/// menu's.
@visibleForTesting
TextSelectionToolbarAnchors? selectionMenuAnchors(
  Offset start,
  Offset end, {
  required double top,
  required double bottom,
  double height = kMinInteractiveDimension,
}) {
  // Text stored sideways can end higher up than it starts.
  final (first, last) = start.dy <= end.dy ? (start, end) : (end, start);
  if (last.dy < top || first.dy > bottom) return null;
  const gap = TextSelectionToolbar.kToolbarContentDistanceBelow;
  const margin = 8.0;
  final fitsBelow = last.dy + gap + height + margin <= bottom;
  return TextSelectionToolbarAnchors(
    // The toolbar itself checks whether it fits above.
    primaryAnchor: first,
    secondaryAnchor: fitsBelow ? last : Offset(first.dx, top + margin - gap),
  );
}
