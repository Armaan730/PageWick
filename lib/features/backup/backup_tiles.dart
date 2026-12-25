import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/own_screen.dart';
import '../../app/parts/shape_badge.dart';
import '../../app/theme/tokens.dart';
import '../../core/platform/document_source.dart';
import '../../core/util/logger.dart';
import '../../l10n/app_localizations.dart';
import '../settings/settings_group.dart';
import 'library_backup.dart';

/// Settings → Backup: "Back up library" and "Restore from backup".
class BackupSettings extends ConsumerWidget {
  const BackupSettings({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return SettingsGroup(
      title: l10n.settingsBackup,
      badge: BadgeShape.cookie,
      children: [
        SettingsRow(
          icon: Icons.backup_outlined,
          title: l10n.backupTitle,
          subtitle: l10n.backupSubtitle,
          onTap: () => _backUp(context, ref),
        ),
        SettingsRow(
          icon: Icons.settings_backup_restore,
          title: l10n.restoreTitle,
          subtitle: l10n.restoreSubtitle,
          onTap: () => _restore(context, ref),
        ),
      ],
    );
  }

  Future<void> _backUp(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final backup = ref.read(libraryBackupProvider);
    final source = ref.read(documentSourceProvider);
    final logger = ref.read(loggerProvider);
    final saved = await _whileBusy(context, l10n.backupWorking, () async {
      try {
        final zip = await backup.create();
        return await source.saveToDownloads(
          zip.path,
          LibraryBackup.fileName(DateTime.now()),
          mimeType: LibraryBackup.mimeType,
        );
      } on Object catch (e, stack) {
        logger.error(e, stack, context: 'backup');
        return null;
      } finally {
        await backup.cleanUp();
      }
    });
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          saved != null ? l10n.backupSaved(saved) : l10n.backupFailed,
        ),
      ),
    );
  }

  Future<void> _restore(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final messenger = ScaffoldMessenger.of(context);
    final backup = ref.read(libraryBackupProvider);
    final logger = ref.read(loggerProvider);
    void say(String text) =>
        messenger.showSnackBar(SnackBar(content: Text(text)));

    final String? picked;
    try {
      picked = await ref
          .read(documentSourceProvider)
          .pickFile(mimeTypes: LibraryBackup.pickerMimeTypes);
    } on DocumentAccessException catch (e, stack) {
      logger.error(e, stack, context: 'restore');
      return say(l10n.backupDamaged);
    }
    if (picked == null || !context.mounted) return; // cancelled

    try {
      final OpenedBackup opened;
      try {
        opened = await backup.open(picked);
      } on BackupException catch (e) {
        return say(_message(l10n, e.failure));
      }
      if (!context.mounted) return;
      final date = opened.createdAt == null
          ? '?'
          : DateFormat.yMMMd(locale).add_jm().format(opened.createdAt!);
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(l10n.restoreConfirmTitle),
          content: Text(
            l10n.restoreConfirmBody(date, opened.documentCount ?? 0),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(l10n.cancel),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(l10n.restoreConfirm),
            ),
          ],
        ),
      );
      if (confirmed != true || !context.mounted) return;

      final result = await _whileBusy(context, l10n.restoreWorking, () async {
        try {
          return await backup.restore(opened);
        } on BackupException catch (e) {
          return e;
        } on Object catch (e, stack) {
          logger.error(e, stack, context: 'restore');
          return const BackupException(BackupFailure.damaged);
        }
      });
      say(switch (result) {
        RestoreResult(:final documents, annotations: 0) => l10n.restoreDone(
          documents,
        ),
        RestoreResult(documents: 0, :final annotations) =>
          l10n.restoreDoneAnnotations(annotations),
        RestoreResult(:final documents, :final annotations) =>
          l10n.restoreDoneWithAnnotations(documents, annotations),
        _ => _message(l10n, (result! as BackupException).failure),
      });
    } finally {
      await backup.cleanUp();
      // The picker's copy is only needed until now.
      final file = File(picked);
      if (await file.exists()) await file.delete();
    }
  }

  static String _message(AppLocalizations l10n, BackupFailure failure) =>
      switch (failure) {
        BackupFailure.notBackup => l10n.backupNotBackup,
        BackupFailure.tooNew => l10n.backupTooNew,
        BackupFailure.damaged => l10n.backupDamaged,
      };

  /// Shows a small "working" dialog that can't be dismissed while [work]
  /// runs, so the user can't start a second backup or leave mid-restore.
  static Future<T?> _whileBusy<T>(
    BuildContext context,
    String label,
    Future<T> Function() work,
  ) async {
    final dialog = DialogRoute<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => PopScope(
        canPop: false,
        child: AlertDialog(
          content: Row(
            children: [
              const SizedBox.square(
                dimension: 24,
                child: CircularProgressIndicator(strokeWidth: 3),
              ),
              const SizedBox(width: Tokens.space4),
              Expanded(child: Text(label)),
            ],
          ),
        ),
      ),
    );
    Navigator.of(context).push(dialog);
    try {
      return await work();
    } finally {
      dialog.close();
    }
  }
}
