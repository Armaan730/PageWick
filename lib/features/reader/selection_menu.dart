import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/parts/floating_dock.dart';
import '../../app/parts/floating_panel.dart';
import '../../app/windows_icons.dart';
import '../../core/storage/tables.dart';
import '../../l10n/app_localizations.dart';
import '../opening/open_document.dart';
import 'reader_bars.dart';
import 'reader_controller.dart';

/// What can be done with selected text, on a dock beside it: what's used
/// most in sight, with Share and Select all behind More.
///
/// Copy and Share follow [allowsCopying], the PDF's real permission: pdfrx
/// reads the wrong bit for its own Copy (docs/gotchas.md). [onSelectAll] is
/// null once everything is selected, and is all there is when nothing is (a
/// long-press on an empty part of a page).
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
      fillsWidth: false,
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

/// [SelectionDock]'s commands on Windows: a flyout under the selected text,
/// or over it at the bottom of the pages. It fills the viewer, and places
/// itself inside.
class SelectionFlyout extends StatelessWidget {
  const SelectionFlyout({
    super.key,
    required this.at,
    required this.onClose,
    required this.hasSelection,
    required this.allowsCopying,
    required this.onSelectAll,
    required this.onCopy,
    required this.onShare,
    required this.onMark,
  });

  /// The end of the selection, or where the right button was clicked.
  final Offset at;

  /// At a click anywhere else.
  final VoidCallback onClose;
  final bool hasSelection;
  final bool allowsCopying;
  final VoidCallback? onSelectAll;
  final VoidCallback onCopy;
  final VoidCallback onShare;
  final void Function(AnnotationKind kind, {bool comment}) onMark;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    Widget tool(IconData icon, String name, VoidCallback onPressed) =>
        TextButton(
          style: TextButton.styleFrom(
            minimumSize: const Size(62, 52),
            padding: const EdgeInsets.symmetric(horizontal: 6),
            foregroundColor: scheme.onSurface,
          ),
          onPressed: onPressed,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 4,
            children: [
              Icon(icon, size: 20),
              Text(name, style: const TextStyle(fontSize: 12, height: 14 / 12)),
            ],
          ),
        );
    Widget row(
      IconData icon,
      String name,
      VoidCallback onPressed, [
      String? keys,
    ]) => MenuItemButton(
      leadingIcon: Icon(icon),
      trailingIcon: keys == null
          ? null
          : Text(
              keys,
              style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
            ),
      onPressed: onPressed,
      child: Text(name),
    );
    final canCopy = hasSelection && allowsCopying;
    return CustomSingleChildLayout(
      delegate: _FlyoutPlace(at, centred: hasSelection),
      child: Semantics(
        container: true,
        explicitChildNodes: true,
        label: l10n.textToolsLabel,
        child: TapRegion(
          onTapOutside: (_) => onClose(),
          child: FloatingPanel(
            radius: 8,
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(4),
              child: IntrinsicWidth(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (hasSelection) ...[
                      Wrap(
                        children: [
                          if (canCopy)
                            tool(
                              WindowsIcons.copy,
                              MaterialLocalizations.of(context).copyButtonLabel,
                              onCopy,
                            ),
                          tool(
                            WindowsIcons.highlight,
                            l10n.markHighlight,
                            () => onMark(AnnotationKind.highlight),
                          ),
                          tool(
                            WindowsIcons.underline,
                            l10n.markUnderline,
                            () => onMark(AnnotationKind.underline),
                          ),
                          tool(
                            WindowsIcons.strike,
                            l10n.dockStrike,
                            () => onMark(AnnotationKind.strikeout),
                          ),
                          tool(
                            WindowsIcons.comment,
                            l10n.commentTitle,
                            () =>
                                onMark(AnnotationKind.highlight, comment: true),
                          ),
                        ],
                      ),
                      if (canCopy || onSelectAll != null)
                        const Divider(height: 9),
                      if (canCopy)
                        row(WindowsIcons.share, l10n.shareText, onShare),
                    ],
                    if (onSelectAll case final all?)
                      row(
                        WindowsIcons.selectAll,
                        l10n.toolsSelectAll,
                        all,
                        'Ctrl+A',
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Under [at], or over it where there's no room, inside the edges.
class _FlyoutPlace extends SingleChildLayoutDelegate {
  const _FlyoutPlace(this.at, {required this.centred});

  final Offset at;

  /// Under its middle rather than to the right, as a menu is.
  final bool centred;

  static const _edge = 8.0;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      constraints.loosen().deflate(const EdgeInsets.all(_edge));

  @override
  Offset getPositionForChild(Size size, Size child) {
    double within(double value, double room) =>
        value.clamp(_edge, math.max(_edge, room - _edge));
    final under = at.dy + _edge;
    // Over it, the line that's selected stays in sight.
    final top = under + child.height + _edge <= size.height
        ? under
        : at.dy - child.height - 28;
    return Offset(
      within(
        centred ? at.dx - child.width / 2 : at.dx,
        size.width - child.width,
      ),
      within(top, size.height - child.height),
    );
  }

  @override
  bool shouldRelayout(_FlyoutPlace old) =>
      old.at != at || old.centred != centred;
}

/// The text selection menu, kept clear of the reader's bars while they show.
/// It fills the viewer, and places the menu inside itself.
class ReaderSelectionMenu extends ConsumerWidget {
  const ReaderSelectionMenu({
    super.key,
    required this.document,
    required this.start,
    required this.end,
    required this.dock,
  });

  final OpenedDocument document;

  /// Where the selection starts and ends, in the viewer.
  final Offset start;
  final Offset end;
  final SelectionDock dock;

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
    // A FloatingDock keeps 12 clear on every side, which is its distance
    // from the text above; under it the handles need more.
    const around = 2 * 12.0;
    // Over the middle of the text, as far as the screen's edges let it.
    final middle = (start.dx + end.dx) / 2;
    return MediaQuery.removePadding(
      context: context,
      removeBottom: true,
      child: CustomSingleChildLayout(
        delegate: TextSelectionToolbarLayoutDelegate(
          anchorAbove: Offset(middle, anchors.primaryAnchor.dy),
          anchorBelow: Offset(
            middle,
            anchors.secondaryAnchor!.dy +
                TextSelectionToolbar.kToolbarContentDistanceBelow -
                12,
          ),
          fitsAbove: anchors.primaryAnchor.dy - dockHeight - around >= top,
        ),
        child: dock,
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
  final fitsBelow = last.dy + gap + dockHeight + margin <= bottom;
  return TextSelectionToolbarAnchors(
    // The toolbar itself checks whether it fits above.
    primaryAnchor: first,
    secondaryAnchor: fitsBelow ? last : Offset(first.dx, top + margin - gap),
  );
}
