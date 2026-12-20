import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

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

/// The text selection menu, kept clear of the reader's bars while they show.
/// It fills the viewer, and places the menu inside itself.
class ReaderSelectionMenu extends ConsumerWidget {
  const ReaderSelectionMenu({
    super.key,
    required this.document,
    required this.start,
    required this.end,
    required this.items,
  });

  final OpenedDocument document;

  /// Where the selection starts and ends, in the viewer.
  final Offset start;
  final Offset end;
  final List<ContextMenuButtonItem> items;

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
    final anchors = selectionMenuAnchors(start, end, top: top, bottom: bottom);
    if (anchors == null) return const SizedBox.shrink();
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
/// Null when the selection has been scrolled out of sight.
@visibleForTesting
TextSelectionToolbarAnchors? selectionMenuAnchors(
  Offset start,
  Offset end, {
  required double top,
  required double bottom,
}) {
  // Text stored sideways can end higher up than it starts.
  final (first, last) = start.dy <= end.dy ? (start, end) : (end, start);
  if (last.dy < top || first.dy > bottom) return null;
  const gap = TextSelectionToolbar.kToolbarContentDistanceBelow;
  const margin = 8.0;
  final fitsBelow = last.dy + gap + kMinInteractiveDimension + margin <= bottom;
  return TextSelectionToolbarAnchors(
    // The toolbar itself checks whether it fits above.
    primaryAnchor: first,
    secondaryAnchor: fitsBelow ? last : Offset(first.dx, top + margin - gap),
  );
}
