import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';
import '../../core/storage/tables.dart';
import '../../l10n/app_localizations.dart';
import '../annotations/annotation_history.dart';
import '../annotations/annotations_repository.dart';
import '../earlier_versions/earlier_versions_screen.dart';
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
  final action = await showModalBottomSheet<VoidCallback>(
    context: context,
    showDragHandle: true,
    // As tall as its content, up to the status bar, then it scrolls.
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) =>
        ReaderMenuSheet(document: document, history: history, actions: actions),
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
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
                  // One-page mode always shows the whole page.
                  onSelectionChanged: mode == ScrollMode.continuous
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
                      foregroundColor: Theme.of(context).colorScheme.onSurface,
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
    return Semantics(
      header: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          Tokens.space6,
          Tokens.space2,
          Tokens.space6,
          Tokens.space1,
        ),
        child: Text(
          text,
          style: theme.textTheme.titleSmall?.copyWith(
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
