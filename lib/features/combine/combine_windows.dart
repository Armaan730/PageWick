part of 'combine_screen.dart';

/// Combine PDFs on Windows: the PDFs as cards under each other, and beside
/// them the new PDF's name.
extension _Windows on _CombineScreenState {
  Widget _buildWindows(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final count = _items.length;
    final pages = _items.fold(0, (sum, item) => sum + item.pageCount);
    final protected = _items.any((item) => item.password != null);
    return PopScope(
      canPop: !_edited && !_saving,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: WindowsTool(
        title: l10n.combineTitle,
        subtitle: l10n.combineSubtitleEmpty,
        commands: [
          MenuChoice(
            WindowsIcons.addPdf,
            l10n.combineAddPdfs,
            _adding || _saving ? null : _add,
          ),
        ],
        status: count == 0 ? null : l10n.combineSummary(count, pages),
        side: [
          if (count > 0) ...[
            Center(child: _Fan(items: _items)),
            const SizedBox(height: 20),
          ],
          ToolNameBox(name: _name, enabled: !_saving, onChanged: _typeName),
          if (count > 0) ...[
            const SizedBox(height: 8),
            ToolNote(l10n.toolWherePages(pages)),
          ],
        ],
        bottom: _saving
            ? [ToolProgress(l10n.combineSaving)]
            : [
                if (protected) ToolNote(l10n.combineNoPassword),
                FilledButton(
                  onPressed: count < 2 || _adding || _name.isEmpty
                      ? null
                      : _combine,
                  child: Text(l10n.combineAction),
                ),
              ],
        child: AbsorbPointer(absorbing: _saving, child: _windowsList(l10n)),
      ),
    );
  }

  Widget _windowsList(AppLocalizations l10n) {
    final starts = _starts;
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          sliver: SliverReorderableList(
            itemCount: _items.length,
            // Lifted off the list, so it doesn't run into the others.
            proxyDecorator: (child, _, _) => Material(
              type: MaterialType.transparency,
              child: Opacity(opacity: .9, child: child),
            ),
            onReorderItem: _reorder,
            itemBuilder: (context, index) => Padding(
              key: ValueKey(_items[index].id),
              padding: const EdgeInsets.only(bottom: 8),
              child: _WindowsRow(
                item: _items[index],
                index: index,
                start: starts[index],
                onUp: index == 0 ? null : () => _reorder(index, index - 1),
                onDown: index == _items.length - 1
                    ? null
                    : () => _reorder(index, index + 1),
                onRemove: () => _remove(_items[index]),
              ),
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 16,
              children: [
                Text(
                  _items.length < 2 ? l10n.combineEmpty : l10n.combineOrderHint,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                if (_adding)
                  const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// The first page of a PDF, [width] wide.
class _FirstPage extends StatelessWidget {
  const _FirstPage(this.item, {required this.width});

  final CombineItem item;
  final double width;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(3);
    return Container(
      width: width,
      height: width * 1.415,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: Colors.white, borderRadius: radius),
      foregroundDecoration: BoxDecoration(
        borderRadius: radius,
        border: Border.all(color: PageWickDecor.of(context).thumbnailBorder),
      ),
      child: switch (item.firstPage) {
        final picture? => Image.memory(
          picture,
          fit: BoxFit.cover,
          alignment: Alignment.topCenter,
          excludeFromSemantics: true,
          errorBuilder: (_, _, _) => const SizedBox.expand(),
        ),
        null => null,
      },
    );
  }
}

/// The new PDF, as the first pages of what goes in it.
class _Fan extends StatelessWidget {
  const _Fan({required this.items});

  final List<CombineItem> items;

  @override
  Widget build(BuildContext context) {
    final shown = items.take(3).toList();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: SizedBox(
        width: 146,
        height: 164,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            for (var i = shown.length - 1; i >= 0; i--)
              Positioned(
                left: i * 14,
                top: 0,
                child: Transform.rotate(
                  angle: i * .07,
                  child: _FirstPage(shown[i], width: 108),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// A PDF in the list, on a card: dragged by any of it but its buttons.
class _WindowsRow extends StatelessWidget {
  const _WindowsRow({
    required this.item,
    required this.index,
    required this.start,
    required this.onUp,
    required this.onDown,
    required this.onRemove,
  });

  final CombineItem item;
  final int index;
  final int start;
  final VoidCallback? onUp;
  final VoidCallback? onDown;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final name = p.basenameWithoutExtension(item.name);
    final soft = theme.textTheme.bodySmall!.copyWith(
      color: scheme.onSurfaceVariant,
    );
    final becomes = l10n.combineBecomes(
      item.pageCount,
      start,
      start + item.pageCount - 1,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        // Under the name when there's no room beside it.
        final beside =
            constraints.maxWidth >= MediaQuery.textScalerOf(context).scale(560);
        return WindowsCard(
          padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
          child: Row(
            children: [
              Expanded(
                child: ReorderableDragStartListener(
                  index: index,
                  child: MouseRegion(
                    cursor: SystemMouseCursors.grab,
                    child: Row(
                      children: [
                        Icon(
                          WindowsIcons.dragHandle,
                          size: 20,
                          color: scheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 12),
                        _FirstPage(item, width: 36),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Wrap(
                                spacing: 12,
                                children: [
                                  Text(
                                    l10n.newPdfPageCount(item.pageCount),
                                    style: soft,
                                  ),
                                  if (item.bytes case final bytes?)
                                    Text(formatBytes(bytes), style: soft),
                                  if (item.password != null)
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      spacing: 4,
                                      children: [
                                        Icon(
                                          WindowsIcons.lock,
                                          size: 14,
                                          color: scheme.onSurfaceVariant,
                                        ),
                                        Text(l10n.combineLocked, style: soft),
                                      ],
                                    ),
                                  if (!beside) Text(becomes, style: soft),
                                ],
                              ),
                            ],
                          ),
                        ),
                        if (beside) ...[
                          const SizedBox(width: 12),
                          Text(
                            becomes,
                            style: TextStyle(color: scheme.onSurfaceVariant),
                          ),
                          const SizedBox(width: 12),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(WindowsIcons.chevronUp),
                tooltip: l10n.combineMoveUp(name),
                onPressed: onUp,
              ),
              IconButton(
                icon: const Icon(WindowsIcons.chevronDown),
                tooltip: l10n.combineMoveDown(name),
                onPressed: onDown,
              ),
              IconButton(
                icon: const Icon(WindowsIcons.clear),
                tooltip: l10n.combineRemove(name),
                onPressed: onRemove,
              ),
            ],
          ),
        );
      },
    );
  }
}
