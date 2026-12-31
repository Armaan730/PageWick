part of 'extract_pages_screen.dart';

/// Extract or split on Windows: the pages to pick, or the PDFs it will make,
/// with the three ways beside them.
extension _Windows on _ExtractPagesScreenState {
  Widget _buildWindows(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final groups = _groups;
    final extracts = _mode == ExtractMode.extract;
    final saving = _progress != null;
    final way = _way;
    const ways = _ExtractPagesScreenState._ways;
    return PopScope(
      canPop: !saving,
      child: WindowsTool(
        title: l10n.extractTitle,
        subtitle: l10n.extractSubtitle(
          p.basenameWithoutExtension(widget.document.displayName),
          _pageCount,
        ),
        side: [
          WindowsRadios(
            choices: [
              WindowsRadio(
                ways[0],
                l10n.extractModeExtract,
                note: l10n.extractNote,
              ),
              WindowsRadio(
                ways[1],
                l10n.splitEveryN,
                note: l10n.splitEveryNote,
              ),
              WindowsRadio(
                ways[2],
                l10n.splitByRanges,
                note: l10n.splitRangesNote,
              ),
            ],
            chosen: way,
            onChosen: saving ? null : _choose,
          ),
          const SizedBox(height: 20),
          if (way == ways[0])
            ..._box(
              l10n.extractPagesLabel,
              _pages,
              example: l10n.pageRangesExample,
              error: _rangeError(l10n, _pages),
              hint: l10n.extractHintWindows,
              onChanged: _typed,
              enabled: !saving,
            )
          else if (way == ways[1]) ...[
            ToolHeading(l10n.splitSizeLabel),
            ToolNumberBox(
              label: l10n.splitSizeLabel,
              controller: _size,
              onChanged: (_) => _retyped(),
              onDone: _submit,
              onLess: saving ? null : () => _step(-1),
              onMore: saving ? null : () => _step(1),
            ),
            if (_sizeError(l10n) case final error?) ...[
              const SizedBox(height: 8),
              ToolNote(error, isError: true),
            ],
          ] else
            ..._box(
              l10n.splitRangesLabel,
              _ranges,
              example: l10n.splitRangesExample,
              error: _rangeError(l10n, _ranges),
              hint: l10n.splitRangesHint,
              onChanged: _retyped,
              enabled: !saving,
            ),
        ],
        bottom: switch (_progress) {
          (final done, final total) => [
            ToolProgress(
              l10n.extractProgress(done, total),
              value: done / total,
              onCancel: _cancelled || total == 1 ? null : _cancel,
            ),
          ],
          null => [
            ToolNote(l10n.toolWhereKept),
            FilledButton(
              onPressed: groups.isEmpty ? null : _save,
              child: Text(
                extracts
                    ? l10n.extractCount(groups.firstOrNull?.length ?? 0)
                    : l10n.splitInto(groups.length),
              ),
            ),
          ],
        },
        child: AbsorbPointer(
          absorbing: saving,
          child: extracts ? _windowsPages() : _windowsParts(l10n, groups),
        ),
      ),
    );
  }

  List<Widget> _box(
    String label,
    TextEditingController controller, {
    required String example,
    required String? error,
    required String hint,
    required VoidCallback onChanged,
    required bool enabled,
  }) => [
    ToolHeading(label),
    Semantics(
      label: label,
      child: TextField(
        controller: controller,
        enabled: enabled,
        style: Theme.of(context).textTheme.bodyMedium,
        decoration: windowsTextBox(context, hint: example),
        onChanged: (_) => onChanged(),
        onSubmitted: (_) => _submit(),
      ),
    ),
    const SizedBox(height: 8),
    ToolNote(error ?? hint, isError: error != null),
  ];

  Widget _windowsPages() {
    final pdf = _pdf;
    if (pdf == null) return const SizedBox.expand();
    final thumbnail = ref.watch(pageThumbnailProvider);
    return WindowsPageGrid<int>(
      ids: [for (var page = 1; page <= _pageCount; page++) page],
      selected: _picked.toSet(),
      onSelect: _pickOnly,
      toggles: true,
      page: (index) => (
        sheet: _ExtractPagesScreenState._sheet(pdf, thumbnail, index + 1),
        note: null,
        noteLabel: null,
      ),
    );
  }

  Widget _windowsParts(AppLocalizations l10n, List<List<int>> groups) {
    if (groups.isEmpty) return const SizedBox.expand();
    final saved = _progress?.$1 ?? 0;
    final scaler = MediaQuery.textScalerOf(context);
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          sliver: SliverToBoxAdapter(
            child: ToolHeading(l10n.splitNewPdfs(groups.length)),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          sliver: SliverGrid.builder(
            gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: scaler.scale(240),
              mainAxisExtent: 128 + scaler.scale(38),
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
            ),
            itemCount: groups.length,
            itemBuilder: (context, index) => _WindowsPart(
              pdf: _pdf,
              pages: groups[index],
              saved: index < saved,
            ),
          ),
        ),
      ],
    );
  }
}

/// One new PDF, with a tick once it's [saved].
class _WindowsPart extends StatelessWidget {
  const _WindowsPart({
    required this.pdf,
    required this.pages,
    required this.saved,
  });

  final OpenedPdf? pdf;
  final List<int> pages;
  final bool saved;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    return MergeSemantics(
      child: WindowsCard(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  height: 84,
                  child: FittedBox(
                    child: _PartPages(pdf: pdf, pages: pages),
                  ),
                ),
                if (saved)
                  Icon(
                    WindowsIcons.check,
                    size: 20,
                    color: scheme.primary,
                    semanticLabel: l10n.splitPartSaved,
                  ),
              ],
            ),
            const Spacer(),
            Text(
              _partName(l10n, pages),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                height: 20 / 14,
                fontWeight: FontWeight.w600,
              ),
            ),
            Text(
              l10n.newPdfPageCount(pages.length),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                height: 16 / 12,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
