part of 'photos_to_pdf_screen.dart';

/// New PDF from photos on Windows: the pages with the commands over them,
/// and beside them the name, the page size and the quality.
extension _Windows on _PhotosToPdfScreenState {
  Widget _buildWindows(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final creating = _done != null;
    final count = _pages.length;
    final none = _selected.isEmpty;
    return PopScope(
      canPop: !_edited && !creating,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: WindowsTool(
        title: l10n.newPdfTitle,
        subtitle: l10n.newPdfPhotosDetail,
        commands: [
          MenuChoice(
            WindowsIcons.addPhotos,
            l10n.newPdfAddPhotos,
            creating ? null : _add,
          ),
          null,
          ..._pageCommands(l10n),
          null,
          MenuChoice(
            WindowsIcons.selectAll,
            l10n.toolsSelectAll,
            creating || _selected.length == count
                ? null
                : () => _selectOnly({for (final page in _pages) page.path}),
            keys: const SingleActivator(LogicalKeyboardKey.keyA, control: true),
          ),
        ],
        status: none ? null : l10n.toolSelectedOf(_selected.length, count),
        onUnselect: none ? null : _unselect,
        side: [
          ToolNameBox(name: _name, enabled: !creating, onChanged: _typeName),
          const SizedBox(height: 20),
          ToolHeading(l10n.newPdfPageSize),
          WindowsRadios(
            choices: [
              for (final size in PageSize.values)
                WindowsRadio(size, pageSizeName(l10n, size)),
            ],
            chosen: _size,
            onChosen: creating ? null : _setSize,
          ),
          const SizedBox(height: 20),
          ToolHeading(l10n.newPdfQuality),
          WindowsRadios(
            choices: [
              for (final quality in PhotoQuality.values)
                WindowsRadio(quality, qualityName(l10n, quality)),
            ],
            chosen: _quality,
            onChosen: creating ? null : _setQuality,
          ),
        ],
        bottom: switch (_done) {
          final done? => [
            ToolProgress(l10n.newPdfProgress(done, count), value: done / count),
          ],
          null => [
            if (count > 0) ToolNote(l10n.toolWherePages(count)),
            FilledButton(
              onPressed: count == 0 || _name.isEmpty ? null : _create,
              child: Text(l10n.newPdfCreateShort),
            ),
          ],
        },
        child: count == 0
            ? Center(child: Text(l10n.newPdfEmpty))
            : AbsorbPointer(
                absorbing: creating,
                child: WindowsPageGrid<String>(
                  ids: [for (final page in _pages) page.path],
                  selected: _selected,
                  onSelect: _selectOnly,
                  page: (index) => (
                    sheet: PagePreview(
                      path: _pages[index].path,
                      quarterTurns: _pages[index].quarterTurns,
                      crop: _pages[index].crop,
                      size: _size,
                    ),
                    note: null,
                    noteLabel: null,
                  ),
                  onMove: _drop,
                  menu: () => _pageCommands(l10n),
                  maxPageWidth: 190,
                  scroll: _scroll,
                ),
              ),
      ),
    );
  }

  /// What can be done with the selected photos, over them and at the right
  /// mouse button.
  List<MenuChoice> _pageCommands(AppLocalizations l10n) {
    final off = _selected.isEmpty ? l10n.pageToolsSelectFirst : null;
    final busy = _done != null;
    MenuChoice command(
      IconData icon,
      String name,
      VoidCallback onTap, {
      MenuSerializableShortcut? keys,
      String? needs,
    }) => MenuChoice(
      icon,
      name,
      off == null && needs == null && !busy ? onTap : null,
      keys: keys,
      offReason: off ?? needs,
    );
    return [
      command(
        WindowsIcons.crop,
        l10n.newPdfCrop,
        _crop,
        needs: _selected.length > 1 ? l10n.newPdfCropOne : null,
      ),
      command(WindowsIcons.rotate, l10n.newPdfRotate, _rotate),
      command(WindowsIcons.movePages, l10n.allPdfsMove, _move),
      command(
        WindowsIcons.delete,
        l10n.newPdfRemove,
        _remove,
        keys: const SingleActivator(LogicalKeyboardKey.delete),
      ),
    ];
  }
}
