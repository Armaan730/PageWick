part of 'organise_pages_screen.dart';

/// Organise pages on Windows: the pages with the commands over them, and
/// what has changed beside them, with the two ways to save.
extension _Windows on _OrganisePagesScreenState {
  Widget _buildWindows(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final count = _slots.length;
    final pdf = _pdf;
    final busy = pdf == null || _saving;
    final canSave = _changed && !busy;
    final none = _selected.isEmpty;
    return PopScope(
      canPop: !_changed && !_saving,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: WindowsTool(
        title: l10n.organiseTitle,
        subtitle: p.basenameWithoutExtension(widget.document.displayName),
        commands: [
          ..._pageCommands(l10n, busy: busy),
          null,
          MenuChoice(
            WindowsIcons.undo,
            l10n.undo,
            _past.isEmpty || busy ? null : _undo,
            keys: const SingleActivator(LogicalKeyboardKey.keyZ, control: true),
            bare: true,
          ),
          MenuChoice(
            WindowsIcons.redo,
            l10n.redo,
            _future.isEmpty || busy ? null : _redo,
            keys: const SingleActivator(LogicalKeyboardKey.keyY, control: true),
            bare: true,
          ),
          null,
          MenuChoice(
            WindowsIcons.selectAll,
            l10n.toolsSelectAll,
            busy || _selected.length == count ? null : _selectAll,
            keys: const SingleActivator(LogicalKeyboardKey.keyA, control: true),
          ),
        ],
        status: none ? null : l10n.toolSelectedOf(_selected.length, count),
        onUnselect: none ? null : _unselect,
        side: [
          ToolHeading(l10n.organiseChanges),
          if (_changed)
            for (final (icon, change) in _changes(l10n))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  spacing: 12,
                  children: [
                    Icon(
                      icon,
                      size: 20,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                    Expanded(child: Text(change)),
                  ],
                ),
              )
          else
            ToolNote(l10n.organiseNoChanges),
          Divider(
            height: 32,
            color: Theme.of(context).colorScheme.outlineVariant,
          ),
          ToolNote(l10n.organiseHintWindows),
        ],
        bottom: _saving
            ? [ToolProgress(l10n.organiseSaving)]
            : [
                FilledButton(
                  onPressed: canSave ? () => _save(copy: false) : null,
                  child: Text(l10n.organiseSave),
                ),
                ToolNote(l10n.organiseSaveDetail),
                OutlinedButton(
                  onPressed: canSave ? () => _save(copy: true) : null,
                  child: Text(l10n.organiseSaveCopy),
                ),
              ],
        child: _windowsPages(l10n, pdf),
      ),
    );
  }

  /// What can be done with the selected pages, over them and at the right
  /// mouse button.
  List<MenuChoice> _pageCommands(AppLocalizations l10n, {required bool busy}) {
    final off = _selected.isEmpty
        ? l10n.pageToolsSelectFirst
        : busy
        ? l10n.organiseSaving
        : null;
    final all = _selected.length == _slots.length;
    MenuChoice command(
      IconData icon,
      String name,
      VoidCallback onTap, {
      MenuSerializableShortcut? keys,
      String? needs,
    }) => MenuChoice(
      icon,
      name,
      off == null && needs == null ? onTap : null,
      keys: keys,
      offReason: off ?? needs,
    );
    return [
      command(WindowsIcons.rotate, l10n.newPdfRotate, _rotate),
      command(WindowsIcons.movePages, l10n.allPdfsMove, _move),
      command(WindowsIcons.copies, l10n.organiseDuplicate, _duplicate),
      command(
        WindowsIcons.delete,
        l10n.organiseDelete,
        _delete,
        keys: const SingleActivator(LogicalKeyboardKey.delete),
        needs: all ? l10n.toolsNeedsPage : null,
      ),
    ];
  }

  Widget _windowsPages(AppLocalizations l10n, OpenedPdf? pdf) {
    if (_loadFailed) return Center(child: Text(l10n.organiseCantOpen));
    if (pdf == null) return const Center(child: CircularProgressIndicator());
    final thumbnail = ref.watch(pageThumbnailProvider);
    return AbsorbPointer(
      absorbing: _saving,
      child: WindowsPageGrid<int>(
        ids: [for (final slot in _slots) slot.id],
        selected: _selected,
        onSelect: _selectOnly,
        page: (index) => _page(l10n, pdf, thumbnail, index),
        onMove: _drop,
        menu: () => _pageCommands(l10n, busy: _saving),
      ),
    );
  }
}
