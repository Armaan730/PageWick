import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../app/action_message.dart';
import '../../app/own_screen.dart';
import '../../app/parts/large_app_bar.dart';
import '../../app/parts/shape_badge.dart';
import '../../app/parts/windows_parts.dart';
import '../../app/readable_width.dart';
import '../../app/theme/tokens.dart';
import '../../app/windows_icons.dart';
import '../../core/platform/on_windows.dart';
import '../../core/saving/document_saver.dart';
import '../../core/storage/app_storage.dart';
import '../../core/util/logger.dart';
import '../../l10n/app_localizations.dart';
import '../library/all_pdfs.dart' show allPdfsProvider;
import '../library/folder_view.dart' show formatBytes;
import '../library/recent_list.dart' show recentFileExistsProvider;
import '../opening/open_document.dart';
import '../opening/open_document_screen.dart';
import '../tabs/pdf_tabs.dart';
import '../settings/settings_group.dart';
import '../tools/windows_tool.dart';

part 'earlier_versions_windows.dart';

/// Every earlier version PageWick kept, newest first.
final earlierVersionsProvider =
    FutureProvider.autoDispose<List<DocumentBackup>>(
      (ref) => ref.watch(documentSaverProvider).backups(),
    );

/// Whether the file at a path has earlier versions: the reader's ⋮ menu
/// offers them only then.
final hasEarlierVersionsProvider = FutureProvider.autoDispose
    .family<bool, String>((ref, path) async {
      final all = await ref.watch(earlierVersionsProvider.future);
      return all.any((backup) => backup.originalPath == path);
    });

/// Where a version's file was, the way people know the folder: "Download",
/// "Documents/Taxes", "Internal storage", or "Imported copies".
String versionFolder(
  String path, {
  required String appStorage,
  required AppLocalizations l10n,
}) {
  // Android's paths, whatever the computer running the tests.
  final paths = path.startsWith('/') ? p.posix : p.context;
  if (paths.isWithin(appStorage, path)) return l10n.importedCopiesTitle;
  final folder = paths.dirname(path);
  for (final root in const ['/storage/emulated/0', '/sdcard']) {
    if (folder == root) return l10n.earlierVersionInternalStorage;
    if (paths.isWithin(root, folder)) return paths.relative(folder, from: root);
  }
  return folder;
}

/// "Book (earlier version).pdf". Not translated, like other new names.
String earlierVersionCopyName(String name) =>
    '${p.basenameWithoutExtension(name)} (earlier version).pdf';

enum _Action { restore, copy, delete }

/// Settings → Earlier versions of PDFs, or the reader's ⋮ → Earlier
/// versions for the open file ([path]). Each version is the file as it was
/// before PageWick saved changes over it: it can be restored, saved as a
/// copy or deleted. From the reader, the screen closes with the path of the
/// file once a version is restored.
class EarlierVersionsScreen extends ConsumerStatefulWidget {
  const EarlierVersionsScreen({super.key, this.path});

  /// Only this file's versions; null for all of them.
  final String? path;

  @override
  ConsumerState<EarlierVersionsScreen> createState() =>
      _EarlierVersionsScreenState();
}

class _EarlierVersionsScreenState extends ConsumerState<EarlierVersionsScreen> {
  bool _busy = false;

  List<DocumentBackup> _shown(List<DocumentBackup> all) => widget.path == null
      ? all
      : [
          for (final backup in all)
            if (backup.originalPath == widget.path) backup,
        ];

  String _when(DateTime time) {
    final locale = Localizations.localeOf(context).toLanguageTag();
    return '${DateFormat.yMMMd(locale).format(time)}, '
        '${DateFormat.jm(locale).format(time)}';
  }

  Future<void> _choose(DocumentBackup backup) async {
    final l10n = AppLocalizations.of(context);
    final action = await showModalBottomSheet<_Action>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        // Scrolls when large text makes it taller than the sheet may be.
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(
              leading: const Icon(Icons.restore),
              title: Text(l10n.earlierVersionRestore),
              onTap: () => Navigator.pop(context, _Action.restore),
            ),
            ListTile(
              leading: const Icon(Icons.file_copy_outlined),
              title: Text(l10n.earlierVersionSaveCopy),
              onTap: () => Navigator.pop(context, _Action.copy),
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline),
              title: Text(l10n.earlierVersionDelete),
              onTap: () => Navigator.pop(context, _Action.delete),
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    switch (action) {
      case _Action.restore:
        await _restore(backup);
      case _Action.copy:
        await _copy(backup);
      case _Action.delete:
        await _delete(backup);
      case null:
    }
  }

  Future<bool> _confirm({
    required String title,
    required String body,
    required String action,
  }) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    );
    return confirmed == true && mounted;
  }

  /// Runs [work] with the screen busy; a failure is logged and shown.
  Future<void> _run(
    Future<void> Function() work, {
    required String failed,
    required String logAs,
  }) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final logger = ref.read(loggerProvider);
    setState(() => _busy = true);
    try {
      await work();
    } catch (e, stack) {
      logger.error(e, stack, context: logAs);
      messenger.showSnackBar(
        SnackBar(
          content: Text(switch (e) {
            SaveFailed(failure: SaveFailure.noAccess) =>
              onWindows
                  ? l10n.saveFailedNoAccessWindows
                  : l10n.saveFailedNoAccess,
            SaveFailed(failure: SaveFailure.noSpace) => l10n.saveFailedNoSpace,
            _ => failed,
          }),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        ref.invalidate(earlierVersionsProvider);
      }
    }
  }

  void _offerToOpen(
    ScaffoldMessengerState messenger,
    String text,
    String path,
  ) {
    final l10n = AppLocalizations.of(context);
    final navigator = Navigator.of(context);
    showActionMessage(
      messenger,
      text: text,
      label: l10n.organiseOpenCopy,
      onPressed: () => openDocument(navigator.context, OpenPath(path)),
    );
  }

  Future<void> _restore(DocumentBackup backup) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final screen = ModalRoute.of(context)!;
    final saver = ref.read(documentSaverProvider);
    final confirmed = await _confirm(
      title: l10n.earlierVersionRestoreTitle,
      body: l10n.earlierVersionRestoreBody(
        p.basename(backup.originalPath),
        _when(backup.savedAt),
      ),
      action: l10n.earlierVersionRestoreAction,
    );
    if (!confirmed) return;
    final tabs = ref.read(pdfTabsProvider.notifier);
    if (widget.path == null) {
      // It may be open in a tab, with a form being filled in.
      if (!await tabs.mayChange([backup.originalPath]) || !mounted) return;
    }
    await _run(
      () async {
        final path = await saver.restore(backup);
        if (widget.path != null) {
          // The reader opens the file again and says so.
          screen.close(path);
          return;
        }
        tabs.replaced(path);
        // The file may have been gone.
        ref.invalidate(recentFileExistsProvider);
        ref.invalidate(allPdfsProvider);
        _offerToOpen(
          messenger,
          l10n.earlierVersionRestored(p.basename(path)),
          path,
        );
      },
      failed: l10n.earlierVersionRestoreFailed,
      logAs: 'restore version',
    );
  }

  Future<void> _copy(DocumentBackup backup) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final saver = ref.read(documentSaverProvider);
    await _run(
      () async {
        final path = await saver.saveBackupCopy(
          backup,
          name: earlierVersionCopyName(backup.name),
        );
        if (!mounted) return;
        _offerToOpen(messenger, l10n.organiseCopySaved(p.basename(path)), path);
      },
      failed: l10n.earlierVersionCopyFailed,
      logAs: 'copy version',
    );
  }

  Future<void> _delete(DocumentBackup backup) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final saver = ref.read(documentSaverProvider);
    final confirmed = await _confirm(
      title: l10n.earlierVersionDeleteTitle,
      body: l10n.earlierVersionDeleteBody,
      action: l10n.delete,
    );
    if (!confirmed) return;
    await _run(
      () async {
        await saver.deleteBackup(backup);
        messenger.showSnackBar(
          SnackBar(content: Text(l10n.earlierVersionDeleted)),
        );
      },
      failed: l10n.earlierVersionDeleteFailed,
      logAs: 'delete version',
    );
  }

  Future<void> _deleteAll(List<DocumentBackup> versions) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final saver = ref.read(documentSaverProvider);
    final confirmed = await _confirm(
      title: l10n.earlierVersionsDeleteAllTitle,
      body: l10n.earlierVersionsDeleteAllBody(
        versions.length,
        formatBytes(_total(versions)),
      ),
      action: l10n.earlierVersionsDeleteAll,
    );
    if (!confirmed) return;
    await _run(
      () async {
        // One that can't be deleted doesn't keep the others.
        (Object, StackTrace)? failure;
        for (final backup in versions) {
          try {
            await saver.deleteBackup(backup);
          } on FileSystemException catch (e, stack) {
            failure ??= (e, stack);
          }
        }
        if (failure case (final e, final stack)) {
          Error.throwWithStackTrace(e, stack);
        }
        messenger.showSnackBar(
          SnackBar(content: Text(l10n.earlierVersionsDeletedAll)),
        );
      },
      failed: l10n.earlierVersionsDeleteAllFailed,
      logAs: 'delete versions',
    );
  }

  static int _total(List<DocumentBackup> versions) =>
      versions.fold(0, (sum, backup) => sum + backup.sizeBytes);

  @override
  Widget build(BuildContext context) {
    if (onWindows) return _buildWindows(context);
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final appStorage = ref.watch(appStorageDirProvider).path;
    final versions = ref.watch(earlierVersionsProvider).whenData(_shown);
    final list = versions.value ?? const <DocumentBackup>[];
    List<Widget> rows(List<DocumentBackup> list) => [
      for (final backup in list)
        ListTile(
          leading: const SettingsIcon(Icons.history),
          title: Text(backup.name),
          subtitle: Text(
            [
              l10n.earlierVersionReplaced(
                _when(backup.savedAt),
                formatBytes(backup.sizeBytes),
              ),
              // From the reader, it's the open file's folder.
              if (widget.path == null)
                versionFolder(
                  backup.originalPath,
                  appStorage: appStorage,
                  l10n: l10n,
                ),
            ].join('\n'),
          ),
          isThreeLine: widget.path == null,
          onTap: () => _choose(backup),
        ),
    ];
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: titleAppBar(
          context,
          l10n.earlierVersionsTitle,
          actions: [
            if (list.isNotEmpty)
              IconButton(
                icon: const Icon(Icons.delete_sweep_outlined),
                tooltip: l10n.earlierVersionsDeleteAll,
                onPressed: _busy ? null : () => _deleteAll(list),
              ),
          ],
          bottom: _busy
              ? const PreferredSize(
                  preferredSize: Size.fromHeight(4),
                  child: LinearProgressIndicator(),
                )
              : null,
        ),
        body: AbsorbPointer(
          absorbing: _busy,
          child: switch (versions) {
            AsyncData(value: final list) when list.isEmpty => Center(
              child: Padding(
                padding: const EdgeInsets.all(Tokens.space8),
                child: Text(
                  l10n.earlierVersionsEmpty,
                  textAlign: TextAlign.center,
                ),
              ),
            ),
            AsyncData(value: final list) => ListView(
              padding: readableInsets(context),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    Tokens.space4,
                    Tokens.space4,
                    Tokens.space4,
                    Tokens.space2,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.earlierVersionsTotal(
                          list.length,
                          formatBytes(_total(list)),
                        ),
                        style: theme.textTheme.titleSmall,
                      ),
                      const SizedBox(height: Tokens.space1),
                      Text(
                        l10n.earlierVersionsLimit,
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                SettingsGroup(
                  title: null,
                  badge: BadgeShape.circle,
                  children: rows(list),
                ),
              ],
            ),
            AsyncError() => Center(child: Text(l10n.errorTitle)),
            _ => const Center(child: CircularProgressIndicator()),
          },
        ),
      ),
    );
  }
}
