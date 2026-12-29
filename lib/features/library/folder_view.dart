import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/error_view.dart';
import '../../app/readable_width.dart';
import '../../app/theme/tokens.dart';
import '../../core/platform/document_source.dart';
import '../../core/platform/on_windows.dart';
import '../../app/theme/app_theme.dart';
import '../../l10n/app_localizations.dart';
import '../opening/open_document.dart';
import '../opening/open_document_screen.dart';
import 'folder_listing.dart';
import 'storage_access.dart';

const _pickRouteName = 'pick-pdf';

/// Asks for a PDF: in Windows' own dialog there, or by browsing the phone's
/// folders, with [title] at the top. Returns its path, or null.
Future<String?> browseForPdf(
  BuildContext context,
  WidgetRef ref, {
  required String title,
}) async {
  if (onWindows) return ref.read(documentSourceProvider).choosePdf();
  final roots = await ref.read(storageRootsProvider.future);
  final internal = roots.where((r) => r.kind == StorageKind.internal);
  if (!context.mounted || internal.isEmpty) return null;
  return pickPdf(
    context,
    title: title,
    startPath: internal.first.path,
    otherRoots: [
      for (final r in roots)
        if (r.kind == StorageKind.sdCard) r,
    ],
  );
}

/// Lets the user browse to a PDF and returns its path, or null on Back.
/// See [browseForPdf].
Future<String?> pickPdf(
  BuildContext context, {
  required String title,
  required String startPath,
  List<StorageRoot> otherRoots = const [],
}) {
  final navigator = Navigator.of(context);
  return navigator.push<String>(
    MaterialPageRoute(
      settings: const RouteSettings(name: _pickRouteName),
      builder: (_) => FolderScreen(
        path: startPath,
        title: title,
        otherRoots: otherRoots,
        // Close every folder opened while picking, then return the path.
        onPick: (path) {
          navigator.popUntil(ModalRoute.withName(_pickRouteName));
          navigator.pop(path);
        },
      ),
    ),
  );
}

/// A screen for one folder below the storage root.
class FolderScreen extends StatelessWidget {
  const FolderScreen({
    super.key,
    required this.path,
    required this.title,
    this.otherRoots = const [],
    this.onPick,
  });

  final String path;
  final String title;
  final List<StorageRoot> otherRoots;

  /// Set when picking a file instead of opening it; see [pickPdf].
  final ValueChanged<String>? onPick;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title), actions: const [SortButton()]),
      body: FolderView(path: path, otherRoots: otherRoots, onPick: onPick),
    );
  }
}

/// The list of sub-folders and PDFs in [path], or an explanation when
/// All files access is missing.
class FolderView extends ConsumerWidget {
  const FolderView({
    super.key,
    required this.path,
    this.otherRoots = const [],
    this.onPick,
  });

  final String path;

  /// Extra storage volumes (SD cards), at the top of the list.
  final List<StorageRoot> otherRoots;

  /// Set when picking a file instead of opening it; see [pickPdf].
  final ValueChanged<String>? onPick;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final hasAccess = ref.watch(storageAccessProvider).value;
    if (hasAccess == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (!hasAccess) return const NoAccessView();

    return ref
        .watch(folderContentsProvider(path))
        .when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => ErrorView(message: l10n.folderReadError),
          data: (entries) {
            final sorted = sortEntries(entries, ref.watch(folderSortProvider));
            final tiles = [
              for (final root in otherRoots)
                _FolderTile(
                  path: root.path,
                  title: l10n.sdCard,
                  icon: Icons.sd_card_outlined,
                  onPick: onPick,
                ),
              for (final entry in sorted)
                entry.isDirectory
                    ? _FolderTile(
                        path: entry.path,
                        title: entry.name,
                        onPick: onPick,
                      )
                    : _PdfTile(entry: entry, onPick: onPick),
            ];
            return RefreshIndicator(
              onRefresh: () => ref.refresh(folderContentsProvider(path).future),
              child: tiles.isEmpty
                  // A scrollable child, so pull-to-refresh still works when empty.
                  ? ListView(
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(Tokens.space8),
                          child: Text(
                            l10n.folderEmpty,
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ],
                    )
                  : ListView(padding: readableInsets(context), children: tiles),
            );
          },
        );
  }
}

class _FolderTile extends StatelessWidget {
  const _FolderTile({
    required this.path,
    required this.title,
    this.icon = Icons.folder_outlined,
    this.onPick,
  });

  final String path;
  final String title;
  final IconData icon;
  final ValueChanged<String>? onPick;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon),
      title: Text(title),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) =>
              FolderScreen(path: path, title: title, onPick: onPick),
        ),
      ),
    );
  }
}

class _PdfTile extends StatelessWidget {
  const _PdfTile({required this.entry, this.onPick});

  final FolderEntry entry;
  final ValueChanged<String>? onPick;

  @override
  Widget build(BuildContext context) {
    final locale = Localizations.localeOf(context).toLanguageTag();
    final date = DateFormat.yMMMd(locale).format(entry.modified);
    return ListTile(
      leading: const Icon(Icons.picture_as_pdf_outlined),
      title: Text(entry.name, style: PageWickDecor.of(context).documentTitle),
      subtitle: Text('${formatBytes(entry.sizeBytes)}, $date'),
      onTap: onPick != null
          ? () => onPick!(entry.path)
          : () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) =>
                    OpenDocumentScreen(request: OpenPath(entry.path)),
              ),
            ),
    );
  }
}

/// Explains that All files access is needed, with a button to grant it. On
/// Windows, that PageWick needs a folder, with a button to choose one.
/// Shared by the Folders and All PDFs tabs.
class NoAccessView extends ConsumerWidget {
  const NoAccessView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(Tokens.space6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.folder_off_outlined,
              size: Tokens.iconHero,
              color: theme.colorScheme.outline,
            ),
            const SizedBox(height: Tokens.space4),
            Text(
              onWindows ? l10n.noFoldersTitle : l10n.noAccessTitle,
              style: theme.textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: Tokens.space2),
            Text(
              onWindows ? l10n.noFoldersBody : l10n.noAccessBody,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: Tokens.space6),
            FilledButton(
              onPressed: () =>
                  ref.read(storageAccessProvider.notifier).request(),
              child: Text(onWindows ? l10n.chooseFolder : l10n.noAccessGrant),
            ),
          ],
        ),
      ),
    );
  }
}

class SortButton extends ConsumerWidget {
  const SortButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final current = ref.watch(folderSortProvider);
    return PopupMenuButton<FolderSort>(
      icon: const Icon(Icons.sort),
      tooltip: l10n.sortTooltip,
      onSelected: ref.read(folderSortProvider.notifier).set,
      itemBuilder: (_) => [
        CheckedPopupMenuItem(
          value: FolderSort.name,
          checked: current == FolderSort.name,
          child: Text(l10n.sortByName),
        ),
        CheckedPopupMenuItem(
          value: FolderSort.date,
          checked: current == FolderSort.date,
          child: Text(l10n.sortByDate),
        ),
      ],
    );
  }
}

/// 1536 → "1.5 KB". Units stay in English, like most file managers.
String formatBytes(int bytes) {
  const units = ['B', 'KB', 'MB', 'GB'];
  var size = bytes.toDouble();
  var unit = 0;
  while (size >= 1024 && unit < units.length - 1) {
    size /= 1024;
    unit++;
  }
  final digits = unit == 0 || size >= 10 ? 0 : 1;
  return '${size.toStringAsFixed(digits)} ${units[unit]}';
}
