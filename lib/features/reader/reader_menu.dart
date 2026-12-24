import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/parts/floating_panel.dart';
import '../../app/parts/joined_buttons.dart';
import '../../app/parts/shape_badge.dart';
import '../../app/parts/tool_tiles.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';
import '../../core/storage/tables.dart';
import '../../l10n/app_localizations.dart';
import '../annotations/annotation_history.dart';
import '../annotations/annotations_repository.dart';
import '../earlier_versions/earlier_versions_screen.dart';
import '../library/library_repository.dart';
import '../library/recent_list.dart';
import '../ocr/ocr_job.dart';
import '../opening/open_document.dart';
import '../settings/reading_defaults_provider.dart';
import 'draw_tools.dart';
import 'page_layouts.dart';
import 'reader_controller.dart';

/// What the ⋮ menu's buttons do. The reader screen does the work; the view
/// choices aren't here, because the sheet changes those itself.
class ReaderMenuActions {
  const ReaderMenuActions({
    required this.onUndo,
    required this.onRedo,
    required this.onShowInfo,
    required this.onRecogniseText,
    required this.onFillIn,
    required this.onSign,
    required this.onOrganise,
    required this.onExtract,
    required this.onCombine,
    required this.onEarlierVersions,
    required this.onShare,
    required this.onPrint,
    required this.onSavePageImage,
    required this.onSaveAnnotated,
    required this.onSaveSearchable,
  });

  final VoidCallback onUndo;
  final VoidCallback onRedo;
  final VoidCallback onShowInfo;

  /// Shown only for a scanned document with pages left to read.
  final VoidCallback onRecogniseText;
  final VoidCallback onFillIn;
  final VoidCallback onSign;
  final VoidCallback onOrganise;
  final VoidCallback onExtract;
  final VoidCallback onCombine;

  /// Shown only when the file has earlier versions.
  final VoidCallback onEarlierVersions;
  final VoidCallback onShare;
  final VoidCallback onPrint;
  final VoidCallback onSavePageImage;

  /// Shown only when the document has annotations.
  final VoidCallback onSaveAnnotated;

  /// Shown only for a scanned PDF with recognised text.
  final VoidCallback onSaveSearchable;
}

/// The reader's ⋮ menu, as a sheet from the bottom. A view choice changes
/// the pages behind it and leaves it open, so several can be tried; anything
/// else closes it first and then runs.
Future<void> showReaderMenu(
  BuildContext context, {
  required OpenedDocument document,
  required AnnotationHistory history,
  required ReaderMenuActions actions,
}) async {
  Widget sheet(BuildContext _) =>
      ReaderMenuSheet(document: document, history: history, actions: actions);
  final action = PageWickDecor.of(context).floatingBars
      ? await showFloatingSheet<VoidCallback>(context, builder: sheet)
      : await showModalBottomSheet<VoidCallback>(
          context: context,
          showDragHandle: true,
          // As tall as its content, up to the status bar, then it scrolls.
          isScrollControlled: true,
          useSafeArea: true,
          builder: sheet,
        );
  if (context.mounted) action?.call();
}

class ReaderMenuSheet extends ConsumerWidget {
  const ReaderMenuSheet({
    super.key,
    required this.document,
    required this.history,
    required this.actions,
  });

  final OpenedDocument document;
  final AnnotationHistory history;
  final ReaderMenuActions actions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final hasEarlierVersions =
        ref.watch(hasEarlierVersionsProvider(document.path)).value ?? false;
    final hasAnnotations = ref.watch(
      annotationsProvider(document.hash)
          .select((annotations) => annotations.value?.isNotEmpty ?? false),
    );
    final page = ref.watch(
      readerProvider(document).select((s) => s.pageNumber),
    );
    if (PageWickDecor.of(context).floatingBars) {
      return _tiles(
        context,
        l10n,
        hasEarlierVersions: hasEarlierVersions,
        hasAnnotations: hasAnnotations,
        canRecognise: canRecogniseText(ref, document, page),
        canSaveSearchable: canSaveSearchableCopy(ref, document),
      );
    }
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Outside the scrolling part, so a swipe down on it always closes
          // the sheet.
          _Header(document: document, history: history, actions: actions),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: Tokens.space2),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Heading(l10n.menuView),
                  _ViewControls(document: document),
                  _Heading(l10n.menuPages),
                  if (canRecogniseText(ref, document, page))
                    _MenuRow(
                      icon: Icons.document_scanner_outlined,
                      label: l10n.ocrMenu,
                      action: actions.onRecogniseText,
                    ),
                  _MenuRow(
                    icon: Icons.edit_note,
                    label: l10n.formMenu,
                    action: actions.onFillIn,
                  ),
                  _MenuRow(
                    icon: Icons.gesture,
                    label: l10n.signMenu,
                    action: actions.onSign,
                  ),
                  _MenuRow(
                    icon: Icons.dashboard_customize_outlined,
                    label: l10n.organiseMenu,
                    action: actions.onOrganise,
                  ),
                  _MenuRow(
                    icon: Icons.call_split,
                    label: l10n.extractMenu,
                    action: actions.onExtract,
                  ),
                  _MenuRow(
                    icon: Icons.library_add_outlined,
                    label: l10n.combineMenu,
                    action: actions.onCombine,
                  ),
                  if (hasEarlierVersions)
                    _MenuRow(
                      icon: Icons.history,
                      label: l10n.earlierVersionsMenu,
                      action: actions.onEarlierVersions,
                    ),
                  _Heading(l10n.menuShareAndSave),
                  _MenuRow(
                    icon: Icons.share_outlined,
                    label: l10n.sharePdf,
                    action: actions.onShare,
                  ),
                  _MenuRow(
                    icon: Icons.print_outlined,
                    label: l10n.printDocument,
                    action: actions.onPrint,
                  ),
                  _MenuRow(
                    icon: Icons.image_outlined,
                    label: l10n.savePageImage,
                    action: actions.onSavePageImage,
                  ),
                  if (hasAnnotations)
                    _MenuRow(
                      icon: Icons.border_color_outlined,
                      label: l10n.annotatedCopyMenu,
                      action: actions.onSaveAnnotated,
                    ),
                  if (canSaveSearchableCopy(ref, document))
                    _MenuRow(
                      icon: Icons.find_in_page_outlined,
                      label: l10n.searchableCopyMenu,
                      action: actions.onSaveSearchable,
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Where bars float: the same commands as pictures with short names. As
  /// on Home, the shapes tell apart writing on a PDF, changing its pages,
  /// and sending it on.
  Widget _tiles(
    BuildContext context,
    AppLocalizations l10n, {
    required bool hasEarlierVersions,
    required bool hasAnnotations,
    required bool canRecognise,
    required bool canSaveSearchable,
  }) {
    ToolTile tile(
      IconData icon,
      String label,
      VoidCallback action,
      BadgeShape shape,
    ) => ToolTile(icon, label, () => Navigator.pop(context, action), shape);
    Widget tools(List<ToolTile> tools) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: Tokens.space2),
      // Five fit when that saves one from a row of its own.
      child: ToolTiles(tools: tools, perRow: tools.length == 5 ? 5 : 4),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _LargeHeader(document: document, history: history, actions: actions),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: Tokens.space3),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Heading(l10n.menuView),
                _ViewControls(document: document),
                _Heading(l10n.menuPages),
                tools([
                  if (canRecognise)
                    tile(
                      Icons.document_scanner_outlined,
                      l10n.ocrMenu,
                      actions.onRecogniseText,
                      BadgeShape.cookie,
                    ),
                  tile(
                    Icons.gesture,
                    l10n.signMenu,
                    actions.onSign,
                    BadgeShape.cookie,
                  ),
                  tile(
                    Icons.edit_note,
                    l10n.formMenu,
                    actions.onFillIn,
                    BadgeShape.cookie,
                  ),
                  tile(
                    Icons.dashboard_customize_outlined,
                    l10n.organiseMenu,
                    actions.onOrganise,
                    BadgeShape.clover,
                  ),
                  tile(
                    Icons.call_split,
                    l10n.toolExtract,
                    actions.onExtract,
                    BadgeShape.clover,
                  ),
                  tile(
                    Icons.library_add_outlined,
                    l10n.newPdfCombine,
                    actions.onCombine,
                    BadgeShape.clover,
                  ),
                  if (hasEarlierVersions)
                    tile(
                      Icons.history,
                      l10n.earlierVersionsMenu,
                      actions.onEarlierVersions,
                      BadgeShape.clover,
                    ),
                ]),
                _Heading(l10n.menuShareAndSave),
                tools([
                  tile(
                    Icons.share_outlined,
                    l10n.sharePdf,
                    actions.onShare,
                    BadgeShape.circle,
                  ),
                  tile(
                    Icons.print_outlined,
                    l10n.printDocument,
                    actions.onPrint,
                    BadgeShape.circle,
                  ),
                  tile(
                    Icons.image_outlined,
                    l10n.menuPageImage,
                    actions.onSavePageImage,
                    BadgeShape.circle,
                  ),
                  if (hasAnnotations)
                    tile(
                      Icons.border_color_outlined,
                      l10n.menuAnnotatedCopy,
                      actions.onSaveAnnotated,
                      BadgeShape.circle,
                    ),
                  if (canSaveSearchable)
                    tile(
                      Icons.find_in_page_outlined,
                      l10n.menuSearchableCopy,
                      actions.onSaveSearchable,
                      BadgeShape.circle,
                    ),
                ]),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// The top of the menu where bars float: the first page, the name, the page
/// being read, and round buttons for Favourites and Document info. Undo and
/// Redo have a row of their own, once something has been changed.
class _LargeHeader extends ConsumerWidget {
  const _LargeHeader({
    required this.document,
    required this.history,
    required this.actions,
  });

  final OpenedDocument document;
  final AnnotationHistory history;
  final ReaderMenuActions actions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final page = ref.watch(
      readerProvider(document).select((s) => s.pageNumber),
    );
    final row = ref.watch(
      recentDocumentsProvider.select(
        (all) => all.value?.where((d) => d.hash == document.hash).firstOrNull,
      ),
    );
    final favourite = row?.isFavorite ?? false;
    Widget step(IconData icon, String label, VoidCallback? action) => Expanded(
      child: FilledButton.tonalIcon(
        icon: Icon(icon),
        label: Text(label),
        style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
        onPressed: action == null ? null : () => Navigator.pop(context, action),
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, Tokens.space4, Tokens.space2),
      child: Column(
        spacing: Tokens.space3,
        children: [
          IconButtonTheme(
            data: roundButtons(context),
            child: Row(
              children: [
                Transform.rotate(
                  angle: -0.07,
                  child: ListThumbnail(
                    path: row?.thumbPath,
                    size: const Size(48, 66),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        document.displayName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontSize: 20,
                          height: 24 / 20,
                        ),
                      ),
                      Text(
                        l10n.pageOfCount(page, document.pdf.pageCount),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: Tokens.space2),
                if (row != null) ...[
                  IconButton(
                    icon: Icon(favourite ? Icons.star : Icons.star_border),
                    tooltip: favourite
                        ? l10n.favouriteRemove
                        : l10n.favouriteAdd,
                    onPressed: () => ref
                        .read(libraryRepositoryProvider)
                        .setFavorite(document.hash, !favourite),
                  ),
                  const SizedBox(width: Tokens.space1),
                ],
                IconButton(
                  icon: const Icon(Icons.info_outline),
                  tooltip: l10n.documentInfo,
                  onPressed: () => Navigator.pop(context, actions.onShowInfo),
                ),
              ],
            ),
          ),
          if (history.canUndo || history.canRedo)
            Row(
              spacing: Tokens.space2,
              children: [
                step(
                  Icons.undo,
                  l10n.undo,
                  history.canUndo ? actions.onUndo : null,
                ),
                step(
                  Icons.redo,
                  l10n.redo,
                  history.canRedo ? actions.onRedo : null,
                ),
              ],
            ),
        ],
      ),
    );
  }
}

/// The PDF's name and the page being read, with Undo and Redo (once
/// something has been changed) and Document info.
class _Header extends ConsumerWidget {
  const _Header({
    required this.document,
    required this.history,
    required this.actions,
  });

  final OpenedDocument document;
  final AnnotationHistory history;
  final ReaderMenuActions actions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final page = ref.watch(
      readerProvider(document).select((s) => s.pageNumber),
    );
    return Padding(
      padding: const EdgeInsets.only(
        left: Tokens.space6,
        right: Tokens.space2,
        // Keeps rows scrolling under it (landscape) off the page number.
        bottom: Tokens.space1,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  document.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: PageWickDecor.of(context).documentTitle
                      .copyWith(fontSize: 20),
                ),
                Text(
                  l10n.pageOfCount(page, document.pdf.pageCount),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          if (history.canUndo || history.canRedo)
            UndoRedoButtons(
              history: history,
              onUndo: () => Navigator.pop(context, actions.onUndo),
              onRedo: () => Navigator.pop(context, actions.onRedo),
            ),
          IconButton(
            icon: const Icon(Icons.info_outline),
            tooltip: l10n.documentInfo,
            onPressed: () => Navigator.pop(context, actions.onShowInfo),
          ),
        ],
      ),
    );
  }
}

/// How the pages are laid out: scrolling or one at a time, the fit, turned,
/// and in pairs while the screen is sideways.
class _ViewControls extends ConsumerWidget {
  const _ViewControls({required this.document});

  final OpenedDocument document;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final provider = readerProvider(document);
    final controller = ref.read(provider.notifier);
    final mode = ref.watch(provider.select((s) => s.mode));
    final fit = ref.watch(provider.select((s) => s.effectiveFit));
    // One-page mode always shows the whole page.
    final canFit = mode == ScrollMode.continuous;
    final floating = PageWickDecor.of(context).floatingBars;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (floating)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Tokens.space4),
            child: Column(
              spacing: 6,
              children: [
                JoinedButtons(
                  fill: true,
                  choices: [
                    (ScrollMode.continuous, l10n.menuScroll),
                    (ScrollMode.paged, l10n.menuOnePage),
                  ],
                  chosen: mode,
                  onChosen: controller.setMode,
                ),
                Row(
                  spacing: 6,
                  children: [
                    Expanded(
                      child: JoinedButtons(
                        fill: true,
                        choices: [
                          (ReaderFit.width, l10n.menuFitWidth),
                          (ReaderFit.page, l10n.menuFitPage),
                        ],
                        chosen: fit,
                        onChosen: canFit ? controller.setFit : null,
                      ),
                    ),
                    IconButtonTheme(
                      data: roundButtons(context),
                      child: IconButton(
                        icon: const Icon(Icons.rotate_right),
                        tooltip: l10n.rotateView,
                        onPressed: controller.rotateClockwise,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          )
        else ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Tokens.space6),
            child: SegmentedButton<ScrollMode>(
              expandedInsets: EdgeInsets.zero,
              segments: [
                ButtonSegment(
                  value: ScrollMode.continuous,
                  icon: const Icon(Icons.swap_vert),
                  label: Text(l10n.menuScroll),
                ),
                ButtonSegment(
                  value: ScrollMode.paged,
                  icon: const Icon(Icons.crop_portrait),
                  label: Text(l10n.menuOnePage),
                ),
              ],
              selected: {mode},
              onSelectionChanged: (choice) => controller.setMode(choice.single),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(
              left: Tokens.space6,
              // The rotate button's target is 4 dp wider than it looks.
              right: Tokens.space6 - Tokens.space1,
            ),
            child: Row(
              children: [
                Expanded(
                  child: SegmentedButton<ReaderFit>(
                    expandedInsets: EdgeInsets.zero,
                    segments: [
                      ButtonSegment(
                        value: ReaderFit.width,
                        icon: const Icon(Icons.swap_horiz),
                        label: Text(l10n.menuFitWidth),
                      ),
                      ButtonSegment(
                        value: ReaderFit.page,
                        icon: const Icon(Icons.fit_screen_outlined),
                        label: Text(l10n.menuFitPage),
                      ),
                    ],
                    selected: {fit},
                    onSelectionChanged: canFit
                        ? (choice) => controller.setFit(choice.single)
                        : null,
                  ),
                ),
                const SizedBox(width: Tokens.space1),
                IconButton.outlined(
                  icon: const Icon(Icons.rotate_right),
                  tooltip: l10n.rotateView,
                  // The same corners and edge as the toggles beside it.
                  style:
                      IconButton.styleFrom(
                        foregroundColor: Theme.of(context)
                            .colorScheme
                            .onSurface,
                        side: BorderSide(
                          color: Theme.of(context).colorScheme.outline,
                        ),
                      ).copyWith(
                        shape: Theme.of(context)
                            .segmentedButtonTheme
                            .style
                            ?.shape,
                      ),
                  onPressed: controller.rotateClockwise,
                ),
              ],
            ),
          ),
        ],
        // Only offered while the screen is turned sideways, where it applies;
        // Settings has it at any time.
        if (isWideWindow(MediaQuery.sizeOf(context)))
          SwitchListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: Tokens.space6,
            ),
            title: Text(l10n.twoPagesMenu),
            value: ref.watch(twoPagesProvider),
            onChanged: ref.read(twoPagesProvider.notifier).set,
          ),
      ],
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final large = PageWickDecor.of(context).floatingBars;
    return Semantics(
      header: true,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          large ? 20 : Tokens.space6,
          Tokens.space2,
          large ? 20 : Tokens.space6,
          large ? Tokens.space2 : Tokens.space1,
        ),
        child: Text(
          text,
          style: large
              ? theme.textTheme.titleMedium?.copyWith(
                  fontSize: 18,
                  height: 22 / 18,
                )
              : theme.textTheme.titleSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
        ),
      ),
    );
  }
}

/// One command. Closes the sheet, which then runs [action].
class _MenuRow extends StatelessWidget {
  const _MenuRow({
    required this.icon,
    required this.label,
    required this.action,
  });

  final IconData icon;
  final String label;
  final VoidCallback action;

  @override
  Widget build(BuildContext context) => ListTile(
    minTileHeight: 48,
    contentPadding: const EdgeInsets.symmetric(horizontal: Tokens.space6),
    leading: Icon(icon),
    title: Text(label),
    onTap: () => Navigator.pop(context, action),
  );
}
