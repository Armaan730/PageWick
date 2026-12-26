import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/action_message.dart';
import '../../app/error_view.dart';
import '../../app/parts/pop.dart';
import '../../app/theme/app_theme.dart';
import '../../app/readable_width.dart';
import '../../app/theme/tokens.dart';
import '../../core/platform/document_source.dart';
import '../../core/storage/database.dart';
import '../../core/util/file_hash.dart';
import '../../l10n/app_localizations.dart';
import '../opening/card_route.dart';
import '../opening/open_document.dart';
import '../opening/open_document_screen.dart';
import 'folder_view.dart' show pickPdf;
import 'library_repository.dart';
import 'storage_access.dart';

/// Documents opened before, newest first. Updates as soon as the reader
/// saves a position.
final recentDocumentsProvider = StreamProvider.autoDispose<List<Document>>(
  (ref) => ref.watch(libraryRepositoryProvider).watchRecent(),
);

/// Whether a file is still there. A provider so tests can answer without
/// touching the disk.
final fileExistsProvider = Provider<Future<bool> Function(String path)>(
  (ref) =>
      (path) => File(path).exists(),
);

/// Whether [path] is still there, checked once while something shows it.
final recentFileExistsProvider = FutureProvider.autoDispose
    .family<bool, String>((ref, path) => ref.watch(fileExistsProvider)(path));

/// Fingerprints a file picked with "Locate…". A provider so tests can fake it.
final hashFileProvider = Provider<Future<String> Function(String path)>(
  (ref) => sha256OfFile,
);

/// "Just now", "5 minutes ago", "3 hours ago", "Yesterday", or a date.
String openedAgo(AppLocalizations l10n, DateTime opened, DateTime now) {
  final age = now.difference(opened);
  if (age.inMinutes < 1) return l10n.openedJustNow;
  if (age.inHours < 1) return l10n.openedMinutesAgo(age.inMinutes);
  if (age.inDays < 1 && now.day == opened.day) {
    return l10n.openedHoursAgo(age.inHours);
  }
  final yesterday = DateTime(now.year, now.month, now.day - 1);
  if (DateUtils.isSameDay(opened, yesterday)) return l10n.openedYesterday;
  return DateFormat.yMMMd(l10n.localeName).format(opened);
}

/// Opens [document] where it was left off; out of the page on its card if
/// that's [from].
Future<void> openRecentDocument(
  BuildContext context,
  Document document, {
  CardOrigin? from,
}) {
  Widget screen(BuildContext _) =>
      OpenDocumentScreen(request: OpenRecent(document), from: from);
  return Navigator.of(context).push(
    from?.place == null
        ? MaterialPageRoute<void>(builder: screen)
        : CardRoute(from: from!, builder: screen),
  );
}

/// Takes [document] off Recent at once and offers Undo. [onUndone] runs
/// after Undo has put it back.
Future<void> removeFromRecentWithUndo(
  BuildContext context,
  WidgetRef ref,
  Document document, {
  VoidCallback? onUndone,
}) async {
  final library = ref.read(libraryRepositoryProvider);
  final messenger = ScaffoldMessenger.of(context);
  final l10n = AppLocalizations.of(context);
  final openedAt = await library.removeFromRecent(document.hash);
  messenger.hideCurrentSnackBar();
  if (openedAt == null) {
    messenger.showSnackBar(SnackBar(content: Text(l10n.recentRemoved)));
    return;
  }
  showActionMessage(
    messenger,
    text: l10n.recentRemoved,
    label: l10n.undo,
    onPressed: () async {
      await library.restoreToRecent(document.hash, openedAt);
      onUndone?.call();
    },
  );
}

/// A recent document whose file has gone: offers to remove it from Recent
/// ([onRemove]) or to find it again, then opens it.
Future<void> resolveMissingDocument(
  BuildContext context,
  WidgetRef ref,
  Document document, {
  required VoidCallback onRemove,
}) async {
  final l10n = AppLocalizations.of(context);
  final library = ref.read(libraryRepositoryProvider);
  final inRecent = document.lastOpenedAt != null;
  // A favourite stays on Home after leaving Recent, so Remove takes it off
  // both lists: the file is gone either way.
  final remove = !document.isFavorite
      ? l10n.missingRemove
      : inRecent
      ? l10n.missingRemoveBoth
      : l10n.missingRemoveFavourite;
  final choice = await showDialog<_MissingChoice>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(l10n.missingTitle),
      content: Text(
        l10n.missingBody(document.displayName, document.lastKnownPath),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(_MissingChoice.remove),
          child: Text(remove),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_MissingChoice.locate),
          child: Text(l10n.missingLocate),
        ),
      ],
    ),
  );
  if (!context.mounted) return;
  switch (choice) {
    case _MissingChoice.remove when document.isFavorite:
      await library.setFavorite(document.hash, false);
      if (inRecent) await library.removeFromRecent(document.hash);
    case _MissingChoice.remove:
      onRemove();
    case _MissingChoice.locate:
      await _locate(context, ref, document);
    case null:
      break;
  }
}

/// Lets the user find the file again; accepts it only if it's the same
/// file (same SHA-256), then re-links the entry and opens it.
Future<void> _locate(
  BuildContext context,
  WidgetRef ref,
  Document document,
) async {
  final l10n = AppLocalizations.of(context);
  final messenger = ScaffoldMessenger.of(context);
  // A large file takes a while to check, and the list may be closed by then.
  final library = ref.read(libraryRepositoryProvider);
  final hashFile = ref.read(hashFileProvider);
  final roots = await ref.read(storageRootsProvider.future);
  final internal = roots.where((r) => r.kind == StorageKind.internal);
  if (!context.mounted || internal.isEmpty) return;
  final picked = await pickPdf(
    context,
    title: l10n.locateTitle(document.displayName),
    startPath: internal.first.path,
    otherRoots: [
      for (final r in roots)
        if (r.kind == StorageKind.sdCard) r,
    ],
  );
  if (picked == null || !context.mounted) return;

  final hash = await hashFile(picked);
  if (hash != document.hash) {
    messenger.showSnackBar(SnackBar(content: Text(l10n.locateWrongFile)));
    return;
  }
  final stat = await File(picked).stat();
  await library.relink(
    document.hash,
    path: picked,
    sizeBytes: stat.size,
    mtime: stat.modified,
  );
  if (context.mounted) {
    await openRecentDocument(context, document.copyWith(path: picked));
  }
}

/// Recent or Favourites on a screen of its own (See all on Home).
class RecentListScreen extends StatelessWidget {
  const RecentListScreen({super.key, this.favouritesOnly = false});

  final bool favouritesOnly;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(favouritesOnly ? l10n.favouritesTitle : l10n.tabRecent),
      ),
      body: RecentList(
        favouritesOnly: favouritesOnly,
        onBrowseFolders: () => Navigator.of(context).pop(),
      ),
    );
  }
}

/// The Recent tab: first-page thumbnail, name, progress and when it was last
/// opened. Favourites come first, under their own heading. The star on each
/// entry makes it a favourite; swipe a recent entry away to remove it (with
/// Undo). Favourites aren't swiped away: they're unstarred.
class RecentList extends ConsumerStatefulWidget {
  const RecentList({
    super.key,
    required this.onBrowseFolders,
    this.favouritesOnly = false,
  });

  /// Switches to the Folders tab, offered when the list is empty.
  final VoidCallback onBrowseFolders;

  /// Only the favourites, without their heading.
  final bool favouritesOnly;

  @override
  ConsumerState<RecentList> createState() => _RecentListState();
}

class _RecentListState extends ConsumerState<RecentList> {
  /// Entries swiped away but not yet gone from the database stream. A
  /// dismissed tile must leave the list in the same frame, or Flutter
  /// complains; the database update arrives a moment later.
  final _hidden = <String>{};

  Future<void> _remove(Document document) async {
    setState(() => _hidden.add(document.hash));
    await removeFromRecentWithUndo(
      context,
      ref,
      document,
      onUndone: () {
        if (mounted) setState(() => _hidden.remove(document.hash));
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ref
        .watch(recentDocumentsProvider)
        .when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => const ErrorView(),
          data: (all) {
            // Forget hidden entries once the database has caught up.
            _hidden.retainAll(all.map((d) => d.hash));
            final favourites = [
              for (final d in all)
                if (d.isFavorite) d,
            ];
            final recent = [
              for (final d in all)
                if (!widget.favouritesOnly &&
                    !d.isFavorite &&
                    d.lastOpenedAt != null &&
                    !_hidden.contains(d.hash))
                  d,
            ];
            if (favourites.isEmpty && recent.isEmpty) {
              return _empty(context, l10n);
            }
            final now = DateTime.now();
            return ListView(
              padding: readableInsets(context),
              children: [
                // Without favourites the list looks as it always did.
                if (favourites.isNotEmpty) ...[
                  if (!widget.favouritesOnly)
                    _SectionHeading(l10n.favouritesTitle),
                  for (final document in favourites)
                    _RecentTile(
                      key: ValueKey(document.hash),
                      document: document,
                      now: now,
                      onRemove: () => _remove(document),
                    ),
                  if (recent.isNotEmpty)
                    _SectionHeading(l10n.recentlyOpenedTitle),
                ],
                for (final document in recent)
                  Dismissible(
                    key: ValueKey(document.hash),
                    direction: DismissDirection.endToStart,
                    background: Container(
                      color: Theme.of(context).colorScheme.errorContainer,
                      alignment: AlignmentDirectional.centerEnd,
                      padding: const EdgeInsets.symmetric(
                        horizontal: Tokens.space6,
                      ),
                      child: const Icon(Icons.delete_outline),
                    ),
                    onDismissed: (_) => _remove(document),
                    child: _RecentTile(
                      document: document,
                      now: now,
                      onRemove: () => _remove(document),
                    ),
                  ),
              ],
            );
          },
        );
  }

  Widget _empty(BuildContext context, AppLocalizations l10n) => Center(
    child: Padding(
      padding: const EdgeInsets.all(Tokens.space6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.history,
            size: Tokens.iconHero,
            color: Theme.of(context).colorScheme.outline,
          ),
          const SizedBox(height: Tokens.space4),
          Text(l10n.recentEmpty, textAlign: TextAlign.center),
          const SizedBox(height: Tokens.space4),
          FilledButton.tonal(
            onPressed: widget.onBrowseFolders,
            child: Text(l10n.recentBrowse),
          ),
        ],
      ),
    ),
  );
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        Tokens.space4,
        Tokens.space4,
        Tokens.space4,
        Tokens.space1,
      ),
      child: Semantics(
        header: true,
        child: Text(
          text,
          style: theme.textTheme.titleSmall?.copyWith(
            color: theme.colorScheme.primary,
          ),
        ),
      ),
    );
  }
}

class _RecentTile extends ConsumerStatefulWidget {
  const _RecentTile({
    super.key,
    required this.document,
    required this.now,
    required this.onRemove,
  });

  final Document document;
  final DateTime now;
  final VoidCallback onRemove;

  @override
  ConsumerState<_RecentTile> createState() => _RecentTileState();
}

class _RecentTileState extends ConsumerState<_RecentTile> {
  // Checked once per path, not on every rebuild.
  late Future<bool> _exists = _checkExists();

  Future<bool> _checkExists() =>
      ref.read(fileExistsProvider)(widget.document.path);

  @override
  void didUpdateWidget(_RecentTile old) {
    super.didUpdateWidget(old);
    if (old.document.path != widget.document.path) _exists = _checkExists();
  }

  void _open(Document document) => openRecentDocument(context, document);

  Future<void> _onMissing() => resolveMissingDocument(
    context,
    ref,
    widget.document,
    onRemove: widget.onRemove,
  );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final decor = PageWickDecor.of(context);
    final document = widget.document;
    final pages = document.pageCount ?? 0;
    final page = document.lastPage.clamp(1, pages < 1 ? 1 : pages);
    final openedAt = document.lastOpenedAt;
    return FutureBuilder(
      future: _exists,
      builder: (context, snapshot) {
        final missing = snapshot.data == false;
        return ListTile(
          leading: ListThumbnail(path: document.thumbPath, faded: missing),
          title: Text(
            document.displayName,
            overflow: TextOverflow.ellipsis,
            style: missing
                ? decor.documentTitle.copyWith(color: theme.disabledColor)
                : decor.documentTitle,
          ),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                [
                  if (missing)
                    l10n.recentMissing
                  else if (pages > 0)
                    l10n.recentProgress(page, pages),
                  if (openedAt != null) openedAgo(l10n, openedAt, widget.now),
                ].join(', '),
                style: missing
                    ? TextStyle(color: theme.colorScheme.error)
                    : null,
              ),
              if (!missing && pages > 0) ...[
                const SizedBox(height: Tokens.space2),
                // The line above says the page in words.
                ExcludeSemantics(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(2),
                    child: LinearProgressIndicator(
                      value: page / pages,
                      minHeight: 3,
                      color: decor.progressFill,
                      backgroundColor: decor.progressTrack,
                    ),
                  ),
                ),
              ],
            ],
          ),
          trailing: IconButton(
            isSelected: document.isFavorite,
            icon: Pop(
              key: ValueKey(document.hash),
              on: document.isFavorite,
              child: document.isFavorite
                  ? Icon(Icons.star, color: decor.progressFill)
                  : const Icon(Icons.star_border),
            ),
            tooltip: document.isFavorite
                ? l10n.favouriteRemove
                : l10n.favouriteAdd,
            onPressed: () => ref
                .read(libraryRepositoryProvider)
                .setFavorite(document.hash, !document.isFavorite),
          ),
          onTap: missing ? _onMissing : () => _open(document),
        );
      },
    );
  }
}

enum _MissingChoice { remove, locate }

/// A first-page picture in a list row (40 × 56), or a PDF icon until there
/// is one.
class ListThumbnail extends StatelessWidget {
  const ListThumbnail({
    super.key,
    required this.path,
    this.faded = false,
    this.size = const Size(40, 56),
  });

  final String? path;
  final bool faded;
  final Size size;

  @override
  Widget build(BuildContext context) {
    final path = this.path;
    final icon = SizedBox.fromSize(
      size: size,
      child: Icon(
        Icons.picture_as_pdf_outlined,
        color: Theme.of(context).colorScheme.outline,
      ),
    );
    if (path == null) return icon;
    final decor = PageWickDecor.of(context);
    final radius = BorderRadius.circular(Tokens.radiusSmall);
    return Opacity(
      opacity: faded ? 0.4 : 1,
      child: Container(
        width: size.width,
        height: size.height,
        foregroundDecoration: BoxDecoration(
          borderRadius: radius,
          border: Border.all(color: decor.thumbnailBorder),
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: Image.file(
            File(path),
            fit: BoxFit.cover,
            alignment: Alignment.topCenter,
            errorBuilder: (_, _, _) => icon,
          ),
        ),
      ),
    );
  }
}
