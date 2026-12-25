import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/parts/large_app_bar.dart';
import '../../app/parts/shape_badge.dart';
import '../../app/readable_width.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';
import '../../l10n/app_localizations.dart';
import '../library/folder_view.dart' show formatBytes;
import '../library/library_repository.dart';
import '../library/thumbnail_cache.dart';
import 'imported_copies.dart';
import 'settings_group.dart';

/// Settings → Imported copies: what PageWick copied from other apps, how much
/// space it takes, and a way to delete it.
class ImportedCopiesScreen extends ConsumerWidget {
  const ImportedCopiesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final copies = ref.watch(importedCopiesProvider);
    return Scaffold(
      appBar: titleAppBar(context, l10n.importedCopiesTitle),
      body: switch (copies) {
        AsyncData(value: final list) when list.isEmpty => Center(
          child: Padding(
            padding: const EdgeInsets.all(Tokens.space8),
            child: Text(l10n.importedCopiesEmpty, textAlign: TextAlign.center),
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
              child: Text(
                l10n.importedCopiesTotal(
                  list.length,
                  formatBytes(list.fold(0, (sum, c) => sum + c.sizeBytes)),
                ),
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
            if (PageWickDecor.of(context).floatingBars)
              SettingsGroup(
                title: null,
                badge: BadgeShape.circle,
                children: [for (final copy in list) _CopyTile(copy: copy)],
              )
            else
              for (final copy in list) _CopyTile(copy: copy),
          ],
        ),
        AsyncError() => Center(child: Text(l10n.errorTitle)),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }
}

class _CopyTile extends ConsumerWidget {
  const _CopyTile({required this.copy});

  final ImportedCopy copy;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final date = DateFormat.yMMMd(locale).format(copy.modified);
    return ListTile(
      leading: const SettingsIcon(Icons.picture_as_pdf_outlined),
      title: Text(copy.name),
      subtitle: Text('${formatBytes(copy.sizeBytes)}, $date'),
      trailing: IconButton(
        icon: const Icon(Icons.delete_outline),
        tooltip: l10n.importedDeleteTooltip,
        onPressed: () => _confirmDelete(context, ref),
      ),
    );
  }

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    // Read everything that needs `ref` or `context` before the first await.
    final library = ref.read(libraryRepositoryProvider);
    final thumbnails = ref.read(thumbnailCacheProvider);
    final messenger = ScaffoldMessenger.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.importedDeleteTitle(copy.name)),
        content: Text(l10n.importedDeleteBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.delete),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await deleteImportedCopy(copy, library: library, thumbnails: thumbnails);
    ref.invalidate(importedCopiesProvider);
    messenger.showSnackBar(SnackBar(content: Text(l10n.importedDeleted)));
  }
}
