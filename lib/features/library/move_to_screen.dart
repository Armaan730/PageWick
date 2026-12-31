import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../app/parts/windows_parts.dart';
import '../../app/readable_width.dart';
import '../../app/theme/tokens.dart';
import '../../app/windows_icons.dart';
import '../../core/platform/document_source.dart';
import '../../core/platform/on_windows.dart';
import '../../l10n/app_localizations.dart';
import 'folder_listing.dart';
import 'pdf_groups.dart' show compareNames;
import 'storage_access.dart';

/// Opens [MoveToScreen], on Windows as a dialog, and returns the folder
/// chosen.
Future<String?> askWhereToMovePdfs(
  BuildContext context, {
  required int count,
  String? current,
}) {
  Widget screen(BuildContext _) => MoveToScreen(count: count, current: current);
  return onWindows
      ? showDialog<String>(context: context, builder: screen)
      : Navigator.of(context).push<String>(MaterialPageRoute(builder: screen));
}

/// Where to move PDFs to (Move in the selection bar): every folder, as a
/// tree under the phone's storage and any SD card, subfolders indented
/// under their parent and opened with the arrow before each. The folder the
/// PDFs are all in already is greyed, "Already here". Tapping a folder
/// closes the screen with its path; Back, with null. On Windows a click
/// chooses it, and Move closes the dialog.
class MoveToScreen extends ConsumerStatefulWidget {
  const MoveToScreen({super.key, required this.count, this.current});

  /// How many PDFs are being moved, for the title.
  final int count;

  /// The folder they're all in, if they share one.
  final String? current;

  @override
  ConsumerState<MoveToScreen> createState() => _MoveToScreenState();
}

class _MoveToScreenState extends ConsumerState<MoveToScreen> {
  /// The folders showing their subfolders.
  Set<String>? _open;

  /// Windows: the folder clicked.
  String? _chosen;

  /// Each storage open, and every folder down to where the PDFs are, so
  /// "Already here" shows among its neighbours.
  Set<String> _firstOpen(List<StorageRoot> roots) {
    final open = {for (final root in roots) root.path};
    final here = widget.current;
    final root = here == null ? null : storageRootOf(roots, here);
    if (here != null && root != null) {
      for (var at = p.dirname(here); p.isWithin(root.path, at);) {
        open.add(at);
        at = p.dirname(at);
      }
    }
    return open;
  }

  void _toggle(String path) => setState(() {
    if (!_open!.remove(path)) _open!.add(path);
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final roots = ref.watch(storageRootsProvider);
    final folders = switch (roots) {
      AsyncData(:final value) => ListView(
        padding: onWindows
            ? const EdgeInsets.fromLTRB(16, 0, 16, 16)
            : readableInsets(
                context,
                const EdgeInsets.symmetric(vertical: Tokens.space2),
              ),
        children: [
          for (final root in value)
            _FolderNode(
              path: root.path,
              label: storageLabel(l10n, root),
              icon: onWindows ? WindowsIcons.folder : storageIcon(root),
              depth: 0,
              open: _open ??= _firstOpen(value),
              current: widget.current,
              chosen: _chosen,
              onToggle: _toggle,
              onChoose: onWindows
                  ? (path) => setState(() => _chosen = path)
                  : (path) => Navigator.of(context).pop(path),
            ),
        ],
      ),
      AsyncError() => Center(child: Text(l10n.folderReadError)),
      _ => const Center(child: CircularProgressIndicator()),
    };
    if (onWindows) {
      return WindowsDialog(
        title: l10n.moveTitle(widget.count),
        width: 460,
        actions: [
          FilledButton(
            onPressed: _chosen == null
                ? null
                : () => Navigator.of(context).pop(_chosen),
            child: Text(l10n.allPdfsMove),
          ),
          OutlinedButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.cancel),
          ),
        ],
        child: SizedBox(height: 300, child: folders),
      );
    }
    return Scaffold(
      appBar: AppBar(title: Text(l10n.moveTitle(widget.count))),
      body: folders,
    );
  }
}

/// One folder in the tree, and its subfolders under it while it's open.
class _FolderNode extends ConsumerWidget {
  const _FolderNode({
    required this.path,
    required this.label,
    required this.icon,
    required this.depth,
    required this.open,
    required this.current,
    required this.chosen,
    required this.onToggle,
    required this.onChoose,
  });

  final String path;
  final String label;
  final IconData icon;
  final int depth;
  final Set<String> open;
  final String? current;
  final String? chosen;
  final ValueChanged<String> onToggle;
  final ValueChanged<String> onChoose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    // Read for every folder shown, to know whether it has an arrow.
    final subfolders = [
      for (final entry
          in ref.watch(folderContentsProvider(path)).value ?? const [])
        if (entry.isDirectory) entry,
    ]..sort((a, b) => compareNames(a.name, b.name));
    final isOpen = open.contains(path);
    final here = current != null && p.equals(current!, path);
    final colour = here
        ? scheme.onSurface.withValues(alpha: 0.38)
        : scheme.onSurface;

    final row = onWindows
        ? _windowsRow(
            context,
            l10n,
            hasMore: subfolders.isNotEmpty,
            isOpen: isOpen,
            here: here,
          )
        : Row(
            children: [
              // Deep folders stop stepping in after six levels, so names keep
              // their room.
              SizedBox(
                width: Tokens.space1 + math.min(depth, 6) * Tokens.space6,
              ),
              if (subfolders.isEmpty)
                const SizedBox(width: 48)
              else
                IconButton(
                  icon: Icon(isOpen ? Icons.expand_more : Icons.chevron_right),
                  color: scheme.onSurfaceVariant,
                  tooltip: isOpen
                      ? l10n.moveHideFolders(label)
                      : l10n.moveShowFolders(label),
                  onPressed: () => onToggle(path),
                ),
              Expanded(
                child: Semantics(
                  button: true,
                  enabled: !here,
                  child: InkWell(
                    onTap: here ? null : () => onChoose(path),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 56),
                      child: Padding(
                        padding: const EdgeInsetsDirectional.only(
                          end: Tokens.space4,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              icon,
                              color: here
                                  ? colour
                                  : (depth == 0 ? scheme.primary : null),
                            ),
                            const SizedBox(width: Tokens.space4),
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: Tokens.space2,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      label,
                                      style: theme.textTheme.bodyLarge
                                          ?.copyWith(color: colour),
                                    ),
                                    if (here)
                                      Text(
                                        l10n.moveAlreadyHere,
                                        style: theme.textTheme.bodyMedium
                                            ?.copyWith(color: colour),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );

    if (!isOpen || subfolders.isEmpty) return row;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        row,
        for (final folder in subfolders)
          _FolderNode(
            path: folder.path,
            label: folder.name,
            icon: Icons.folder_outlined,
            depth: depth + 1,
            open: open,
            current: current,
            chosen: chosen,
            onToggle: onToggle,
            onChoose: onChoose,
          ),
      ],
    );
  }

  Widget _windowsRow(
    BuildContext context,
    AppLocalizations l10n, {
    required bool hasMore,
    required bool isOpen,
    required bool here,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final on = chosen == path;
    final corners = BorderRadius.circular(4);
    return Padding(
      padding: EdgeInsetsDirectional.only(
        start: math.min(depth, 6) * 20,
        bottom: 2,
      ),
      child: Row(
        children: [
          SizedBox(
            width: 32,
            child: hasMore
                ? IconButton(
                    style: const ButtonStyle(
                      minimumSize: WidgetStatePropertyAll(Size.square(32)),
                      padding: WidgetStatePropertyAll(EdgeInsets.all(8)),
                      iconSize: WidgetStatePropertyAll(14),
                    ),
                    icon: Icon(
                      isOpen
                          ? WindowsIcons.chevronDown
                          : WindowsIcons.chevronRight,
                    ),
                    tooltip: isOpen
                        ? l10n.moveHideFolders(label)
                        : l10n.moveShowFolders(label),
                    onPressed: () => onToggle(path),
                  )
                : null,
          ),
          Expanded(
            child: MergeSemantics(
              child: Semantics(
                button: true,
                enabled: !here,
                selected: on,
                child: Material(
                  color: on ? scheme.primaryContainer : Colors.transparent,
                  borderRadius: corners,
                  child: InkWell(
                    borderRadius: corners,
                    onTap: here ? null : () => onChoose(path),
                    child: ChosenMark(
                      chosen: on,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 7,
                        ),
                        child: Row(
                          spacing: 12,
                          children: [
                            Icon(
                              icon,
                              size: 20,
                              color: here ? scheme.outline : scheme.onSurface,
                            ),
                            Expanded(
                              child: Text(
                                label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: here
                                      ? scheme.onSurfaceVariant
                                      : scheme.onSurface,
                                ),
                              ),
                            ),
                            if (here)
                              Text(
                                l10n.moveAlreadyHere,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
