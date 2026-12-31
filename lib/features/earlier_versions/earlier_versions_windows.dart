part of 'earlier_versions_screen.dart';

/// Earlier versions on Windows: a card for each PDF, with its versions under
/// each other and what can be done with each beside it.
extension _Windows on _EarlierVersionsScreenState {
  Widget _buildWindows(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final versions = ref.watch(earlierVersionsProvider).whenData(_shown);
    final list = versions.value ?? const <DocumentBackup>[];
    return PopScope(
      canPop: !_busy,
      child: WindowsTool(
        title: l10n.earlierVersionsTitle,
        subtitle: list.isEmpty
            ? ''
            : l10n.earlierVersionsTotal(
                list.length,
                formatBytes(_EarlierVersionsScreenState._total(list)),
              ),
        end: list.isEmpty
            ? null
            : OutlinedButton.icon(
                onPressed: _busy ? null : () => _deleteAll(list),
                icon: const Icon(WindowsIcons.delete),
                label: Text(l10n.earlierVersionsDeleteAll),
              ),
        child: AbsorbPointer(
          absorbing: _busy,
          child: switch (versions) {
            AsyncData() when list.isEmpty => Center(
              child: SizedBox(
                width: 420,
                child: Text(
                  l10n.earlierVersionsEmpty,
                  textAlign: TextAlign.center,
                ),
              ),
            ),
            AsyncData() => _files(l10n, list),
            AsyncError() => Center(child: Text(l10n.errorTitle)),
            _ => const Center(child: CircularProgressIndicator()),
          },
        ),
      ),
    );
  }

  Widget _files(AppLocalizations l10n, List<DocumentBackup> list) {
    final appStorage = ref.watch(appStorageDirProvider).path;
    // In the order of their newest version.
    final byFile = <String, List<DocumentBackup>>{};
    for (final backup in list) {
      (byFile[backup.originalPath] ??= []).add(backup);
    }
    final files = byFile.entries.toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Room for it always, so nothing moves.
        SizedBox(
          height: 3,
          child: _busy ? const LinearProgressIndicator() : null,
        ),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
            itemCount: files.length + 1,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              if (index == 0) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: ToolNote(l10n.earlierVersionsLimit),
                );
              }
              final MapEntry(key: path, value: versions) = files[index - 1];
              return _VersionsCard(
                name: versions.first.name,
                folder: versionFolder(path, appStorage: appStorage, l10n: l10n),
                versions: [
                  for (final backup in versions)
                    (
                      when: l10n.earlierVersionReplacedWhen(
                        _when(backup.savedAt),
                      ),
                      size: formatBytes(backup.sizeBytes),
                      onRestore: () => _restore(backup),
                      onCopy: () => _copy(backup),
                      onDelete: () => _delete(backup),
                    ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

typedef _Version = ({
  String when,
  String size,
  VoidCallback onRestore,
  VoidCallback onCopy,
  VoidCallback onDelete,
});

class _VersionsCard extends StatelessWidget {
  const _VersionsCard({
    required this.name,
    required this.folder,
    required this.versions,
  });

  final String name;
  final String folder;
  final List<_Version> versions;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final soft = TextStyle(fontSize: 12, color: scheme.onSurfaceVariant);
    return WindowsCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              spacing: 12,
              children: [
                const Icon(WindowsIcons.pdf, size: 20),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      text: p.basenameWithoutExtension(name),
                      style: const TextStyle(fontWeight: FontWeight.w600),
                      children: [
                        TextSpan(
                          text: '   $folder',
                          style: soft.copyWith(fontWeight: FontWeight.w400),
                        ),
                      ],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          for (final version in versions)
            DecoratedBox(
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: scheme.outlineVariant)),
              ),
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(48, 6, 12, 6),
                child: Row(
                  spacing: 8,
                  children: [
                    Expanded(
                      child: Wrap(
                        spacing: 12,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(version.when),
                          Text(version.size, style: soft),
                        ],
                      ),
                    ),
                    OutlinedButton(
                      onPressed: version.onRestore,
                      child: Text(l10n.earlierVersionRestoreAction),
                    ),
                    IconButton(
                      icon: const Icon(WindowsIcons.copies),
                      tooltip: l10n.earlierVersionSaveCopy,
                      onPressed: version.onCopy,
                    ),
                    IconButton(
                      icon: const Icon(WindowsIcons.delete),
                      tooltip: l10n.earlierVersionDelete,
                      onPressed: version.onDelete,
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
