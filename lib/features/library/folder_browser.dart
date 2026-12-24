import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../app/error_view.dart';
import '../../app/parts/large_app_bar.dart';
import '../../app/readable_width.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';
import '../../core/platform/document_source.dart';
import '../../core/storage/database.dart';
import '../../l10n/app_localizations.dart';
import 'all_pdfs.dart';
import 'folder_cards.dart';
import 'folder_listing.dart';
import 'folder_overview.dart';
import 'folder_view.dart' show SortButton;
import 'folders_tab.dart' show FolderRow;
import 'home_cards.dart' show CardProgress;
import 'pdf_grid.dart';
import 'pdf_groups.dart' show compareNames;
import 'pdf_row.dart';
import 'pdf_selection.dart';
import 'storage_access.dart';

/// Inside a folder, opened from Folders: the path as a row of buttons
/// (Storage › Download › Bills) with Show as grid / Show as list, then
/// the subfolders under Folders and the PDFs under PDFs, in All PDFs' rows
/// or grid without the folder's name. One screen for the whole walk: going
/// into a subfolder slides it in from the right, going back from the left.
/// Back goes up one folder at a time, but not above [path], the folder it
/// was opened on; the path row goes anywhere above. Holding a PDF selects
/// it, with the same bar as All PDFs.
class FolderBrowserScreen extends ConsumerStatefulWidget {
  const FolderBrowserScreen({super.key, required this.path});

  /// The folder opened from Folders (or a storage's top folder).
  final String path;

  @override
  ConsumerState<FolderBrowserScreen> createState() =>
      _FolderBrowserScreenState();
}

class _FolderBrowserScreenState extends ConsumerState<FolderBrowserScreen> {
  late String _path = widget.path;

  /// Whether the last move went into a folder (slides from the right) or
  /// out of one (from the left).
  bool _deeper = true;

  void _go(String path) {
    if (path == _path) return;
    setState(() {
      _deeper = p.isWithin(_path, path);
      _path = path;
    });
  }

  /// Back goes up while below the folder the screen opened on.
  bool get _canGoUp => p.isWithin(widget.path, _path);

  /// After a move or delete: a folder with nothing left in it closes back
  /// to its parent (above the folder the screen opened on, back to
  /// Folders). A storage's top folder stays, and so does a folder that was
  /// empty to begin with.
  Future<void> _closeIfEmpty() async {
    final path = _path;
    final roots = ref.read(storageRootsProvider).value ?? const [];
    if (storageRootOf(roots, path)?.path == path) return;
    final List<FolderEntry> entries;
    try {
      entries = await ref.read(folderContentsProvider(path).future);
    } catch (_) {
      return;
    }
    if (!mounted || path != _path || entries.isNotEmpty) return;
    if (_canGoUp) {
      _go(p.dirname(path));
    } else {
      // pop, not maybePop: Back's rule would go up instead.
      Navigator.of(context).pop();
    }
  }

  /// The top where bars float: Back, pin, Sort and the view switch, with
  /// the folder's name under them, or between them on a short screen.
  PreferredSizeWidget _largeTop(
    AppLocalizations l10n,
    String title, {
    required bool selecting,
    required bool storage,
  }) {
    if (selecting) {
      return selectionAppBar(
        context,
        ref,
        all: () => folderPdfs(
          ref.read(folderContentsProvider(_path)).value ?? const [],
          ref.read(allPdfsProvider).value ?? const [],
          ref.read(folderSortProvider),
        ),
      );
    }
    final decor = PageWickDecor.of(context);
    final indexed = ref.watch(allPdfsProvider).value ?? const [];
    final pinned = ref.watch(pinnedFoldersProvider).contains(_path);
    return largeAppBar(
      context,
      leading: IconButton(
        icon: const BackButtonIcon(),
        tooltip: MaterialLocalizations.of(context).backButtonTooltip,
        onPressed: () => Navigator.of(context).maybePop(),
      ),
      title: isShortScreen(context) ? Text(title) : null,
      actions: [
        // Only a folder that Folders would list.
        if (!storage && PdfFolder.within(_path, indexed).pdfs.isNotEmpty)
          IconButton(
            isSelected: pinned,
            icon: const Icon(Icons.push_pin_outlined),
            selectedIcon: const Icon(Icons.push_pin),
            style: pinned
                ? IconButton.styleFrom(
                    backgroundColor: decor.barMark,
                    foregroundColor: decor.onBarMark,
                  )
                : null,
            tooltip: pinned ? l10n.foldersUnpin(title) : l10n.foldersPin(title),
            onPressed: () =>
                ref.read(pinnedFoldersProvider.notifier).toggle(_path),
          ),
        const SortButton(),
        const PdfViewSwitch(),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final roots = ref.watch(storageRootsProvider).value ?? const [];
    final floating = PageWickDecor.of(context).floatingBars;
    final selecting = ref.watch(pdfSelectionProvider).isNotEmpty;
    final title = folderLabel(l10n, roots, _path);
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;

    return PopScope(
      canPop: !selecting && !_canGoUp,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (selecting) {
          ref.read(pdfSelectionProvider.notifier).clear();
        } else {
          _go(p.dirname(_path));
        }
      },
      child: Scaffold(
        extendBody: floating,
        appBar: floating
            ? _largeTop(
                l10n,
                title,
                selecting: selecting,
                storage: storageRootOf(roots, _path)?.path == _path,
              )
            : AppBar(title: Text(title), actions: const [SortButton()]),
        body: Column(
          children: [
            if (floating && !isShortScreen(context))
              Padding(
                padding: readableInsets(
                  context,
                  const EdgeInsets.symmetric(horizontal: Tokens.space4),
                ),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Semantics(
                    header: true,
                    namesRoute: true,
                    // As far as a title in a top bar grows.
                    child: MediaQuery.withClampedTextScaling(
                      maxScaleFactor: 1.34,
                      child: Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: largeTitleStyle(context),
                      ),
                    ),
                  ),
                ),
              ),
            _PathRow(
              path: _path,
              roots: roots,
              onGo: _go,
              trailing: floating ? null : const PdfViewSwitch(),
            ),
            if (!floating)
              Divider(
                height: 1,
                thickness: 1,
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
            Expanded(
              child: ClipRect(
                child: AnimatedSwitcher(
                  duration: still
                      ? Duration.zero
                      : const Duration(milliseconds: 200),
                  switchInCurve: Tokens.enterCurve,
                  switchOutCurve: Tokens.enterCurve,
                  transitionBuilder: (child, animation) {
                    // The new list comes in from one side, the old one
                    // leaves by the other.
                    final incoming = child.key == ValueKey(_path);
                    final from = (incoming == _deeper) ? 1.0 : -1.0;
                    return SlideTransition(
                      position: Tween(
                        begin: Offset(from, 0),
                        end: Offset.zero,
                      ).animate(animation),
                      child: child,
                    );
                  },
                  child: _FolderContents(
                    key: ValueKey(_path),
                    path: _path,
                    onOpenFolder: _go,
                  ),
                ),
              ),
            ),
          ],
        ),
        bottomNavigationBar: selecting
            ? SelectionBar(onFilesGone: _closeIfEmpty)
            : null,
      ),
    );
  }
}

/// A part of the path where bars float: a pill, green for this folder.
class _PathPill extends StatelessWidget {
  const _PathPill({required this.here, required this.child});

  final bool here;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!PageWickDecor.of(context).floatingBars) return child;
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: here ? scheme.primaryContainer : scheme.surfaceContainer,
          shape: const StadiumBorder(),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          child: child,
        ),
      ),
    );
  }
}

/// Storage › Download › Bills: each folder above a button back to it, the
/// current one last in `ink`, semibold. A long path slides sideways and
/// starts at its end. With an SD card, the first part is a menu choosing
/// the storage.
class _PathRow extends StatefulWidget {
  const _PathRow({
    required this.path,
    required this.roots,
    required this.onGo,
    required this.trailing,
  });

  final String path;
  final List<StorageRoot> roots;
  final ValueChanged<String> onGo;
  final Widget? trailing;

  @override
  State<_PathRow> createState() => _PathRowState();
}

class _PathRowState extends State<_PathRow> {
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _showEnd();
  }

  @override
  void didUpdateWidget(_PathRow old) {
    super.didUpdateWidget(old);
    if (old.path != widget.path) _showEnd();
  }

  void _showEnd() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
  });

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final floating = PageWickDecor.of(context).floatingBars;
    final root = storageRootOf(widget.roots, widget.path);
    // Each folder from the storage's top down to this one.
    final parts = <(String, String)>[];
    if (root != null) {
      // Walking up keeps the path as the phone wrote it (a joined path
      // would get this computer's separator in tests).
      for (var at = widget.path; at != root.path; at = p.dirname(at)) {
        if (!p.isWithin(root.path, at)) break;
        parts.insert(0, (at, p.basename(at)));
      }
      parts.insert(0, (root.path, storageLabel(l10n, root)));
    } else {
      parts.add((widget.path, p.basename(widget.path)));
    }
    final linkStyle = theme.textTheme.titleSmall?.copyWith(
      color: scheme.primary,
      fontWeight: FontWeight.w500,
    );
    final hereStyle = theme.textTheme.titleSmall?.copyWith(
      color: scheme.onSurface,
      fontWeight: FontWeight.w600,
    );
    Widget separator() => ExcludeSemantics(
      child: Icon(
        Icons.chevron_right,
        size: 18,
        color: scheme.onSurfaceVariant,
      ),
    );
    final last = parts.length - 1;
    return Semantics(
      container: true,
      label: l10n.folderPathLabel,
      explicitChildNodes: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Padding(
          padding: readableInsets(
            context,
            EdgeInsets.only(left: floating ? Tokens.space4 : Tokens.space2),
          ),
          child: Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  controller: _scroll,
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (var i = 0; i <= last; i++) ...[
                        if (i > 0) separator(),
                        if (i == 0 && widget.roots.length > 1)
                          _StorageMenu(
                            label: parts[0].$2,
                            style: i == last ? hereStyle : linkStyle,
                            here: i == last,
                            roots: widget.roots,
                            onGo: widget.onGo,
                          )
                        else if (i == last)
                          _PathPill(
                            here: true,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: Tokens.space2,
                              ),
                              child: Text(parts[i].$2, style: hereStyle),
                            ),
                          )
                        else
                          TextButton(
                            onPressed: () => widget.onGo(parts[i].$1),
                            style: TextButton.styleFrom(
                              padding: EdgeInsets.symmetric(
                                horizontal: floating ? 0 : Tokens.space2,
                              ),
                              minimumSize: const Size(48, 48),
                            ),
                            child: _PathPill(
                              here: false,
                              child: Padding(
                                padding: EdgeInsets.symmetric(
                                  horizontal: floating ? Tokens.space2 : 0,
                                ),
                                child: Text(parts[i].$2, style: linkStyle),
                              ),
                            ),
                          ),
                      ],
                    ],
                  ),
                ),
              ),
              ?widget.trailing,
            ],
          ),
        ),
      ),
    );
  }
}

/// The first part of the path when there's an SD card: Storage or SD card,
/// each going to its top folder.
class _StorageMenu extends StatelessWidget {
  const _StorageMenu({
    required this.label,
    required this.style,
    required this.here,
    required this.roots,
    required this.onGo,
  });

  final String label;
  final TextStyle? style;

  /// Whether this storage's top folder is the one shown.
  final bool here;
  final List<StorageRoot> roots;
  final ValueChanged<String> onGo;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return PopupMenuButton<String>(
      tooltip: l10n.folderChooseStorage,
      onSelected: onGo,
      itemBuilder: (_) => [
        for (final root in roots)
          PopupMenuItem(
            value: root.path,
            child: Text(storageLabel(l10n, root)),
          ),
      ],
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Padding(
          padding: EdgeInsetsDirectional.only(
            start: PageWickDecor.of(context).floatingBars ? 0 : Tokens.space2,
          ),
          child: _PathPill(
            here: here,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(label, style: style),
                Icon(Icons.arrow_drop_down, color: style?.color),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The PDFs among a folder's [entries], in its order. Android's index
/// ([indexed]) gives the same details, so the same first pages, as All PDFs.
List<PdfFileInfo> folderPdfs(
  List<FolderEntry> entries,
  List<PdfFileInfo> indexed,
  FolderSort sort,
) {
  final byPath = {for (final pdf in indexed) pdf.path: pdf};
  return [
    for (final entry in entries)
      if (!entry.isDirectory)
        byPath[entry.path] ??
            PdfFileInfo(
              path: entry.path,
              name: entry.name,
              sizeBytes: entry.sizeBytes,
              modified: entry.modified,
            ),
  ]..sort(
    (a, b) => switch (sort) {
      FolderSort.name => compareNames(a.name, b.name),
      FolderSort.date => b.modified.compareTo(a.modified),
    },
  );
}

/// What's in one folder: its subfolders, then its PDFs.
class _FolderContents extends ConsumerWidget {
  const _FolderContents({
    super.key,
    required this.path,
    required this.onOpenFolder,
  });

  final String path;
  final ValueChanged<String> onOpenFolder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return ref
        .watch(folderContentsProvider(path))
        .when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => ErrorView(message: l10n.folderReadError),
          data: (entries) => _list(context, ref, l10n, entries),
        );
  }

  Widget _list(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    List<FolderEntry> entries,
  ) {
    // Android's index gives the counts under subfolders.
    final indexed = ref.watch(allPdfsProvider).value ?? const [];
    final library = ref.watch(libraryByPathProvider).value ?? const {};
    final sort = ref.watch(folderSortProvider);
    final grid = ref.watch(allPdfsGridProvider);
    final pinnedPaths = ref.watch(pinnedFoldersProvider);

    final folders = sortFolders([
      for (final entry in entries)
        if (entry.isDirectory) PdfFolder.within(entry.path, indexed),
    ], sort);
    final pdfs = folderPdfs(entries, indexed, sort);
    final floating = PageWickDecor.of(context).floatingBars;
    final metrics = PdfListMetrics.of(context);
    final insets = readableInsets(context);

    Future<void> refresh() {
      ref.invalidate(folderContentsProvider(path));
      return ref.refresh(allPdfsProvider.future);
    }

    if (folders.isEmpty && pdfs.isEmpty) {
      return RefreshIndicator(
        onRefresh: refresh,
        // Scrollable, so pull-to-refresh still works.
        child: ListView(
          children: [
            Padding(
              padding: const EdgeInsets.all(Tokens.space8),
              child: Text(l10n.folderEmpty, textAlign: TextAlign.center),
            ),
          ],
        ),
      );
    }

    Widget pdfSliver(double width) {
      if (!grid) {
        return SliverList.builder(
          itemCount: pdfs.length,
          itemBuilder: (context, i) => PdfRow(
            pdf: pdfs[i],
            document: libraryRowFor(library, pdfs[i]),
            metrics: metrics,
            showFolder: false,
            index: i,
            count: pdfs.length,
          ),
        );
      }
      final cards = GridMetrics(
        width: width - 2 * Tokens.space4,
        scaler: MediaQuery.textScalerOf(context),
        progress: CardProgress.heightIn(context),
      );
      return SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: Tokens.space4),
        sliver: SliverGrid(
          gridDelegate: cards.delegate,
          delegate: SliverChildBuilderDelegate(
            (context, i) => PdfGridCard(
              pdf: pdfs[i],
              document: libraryRowFor(library, pdfs[i]),
              metrics: cards,
            ),
            childCount: pdfs.length,
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: refresh,
      child: LayoutBuilder(
        builder: (context, constraints) => CustomScrollView(
          slivers: [
            SliverPadding(
              padding: insets.copyWith(
                top: 0,
                bottom: Tokens.space4 + dockInset(context),
              ),
              sliver: SliverMainAxisGroup(
                slivers: [
                  if (folders.isNotEmpty) ...[
                    SliverToBoxAdapter(
                      child: PdfGroupHeading(
                        label: l10n.folderSubfolders,
                        metrics: metrics,
                      ),
                    ),
                    SliverList.builder(
                      itemCount: folders.length,
                      itemBuilder: (context, i) => floating
                          ? Padding(
                              padding: EdgeInsets.fromLTRB(
                                Tokens.space4,
                                i == 0 ? 0 : Tokens.space2,
                                Tokens.space4,
                                0,
                              ),
                              child: SubfolderCard(
                                folder: folders[i],
                                library: library,
                                onTap: () => onOpenFolder(folders[i].path),
                              ),
                            )
                          : _subfolder(ref, folders[i], library, pinnedPaths),
                    ),
                  ],
                  if (pdfs.isNotEmpty) ...[
                    SliverToBoxAdapter(
                      child: PdfGroupHeading(
                        label: floating
                            ? l10n.pdfCount(pdfs.length)
                            : l10n.foldersLoosePdfs,
                        metrics: metrics,
                      ),
                    ),
                    pdfSliver(constraints.maxWidth - insets.horizontal),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// A subfolder, as on Folders: pinnable when it holds PDFs, and it opens
  /// even without (this is where every folder can be reached).
  Widget _subfolder(
    WidgetRef ref,
    PdfFolder folder,
    Map<String, List<Document>> library,
    List<String> pinnedPaths,
  ) => FolderRow(
    folder: folder,
    title: folder.name,
    library: library,
    pinned: folder.pdfs.isEmpty ? null : pinnedPaths.contains(folder.path),
    onPin: () => ref.read(pinnedFoldersProvider.notifier).toggle(folder.path),
    onTap: () => onOpenFolder(folder.path),
  );
}
