import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/windows_icons.dart';
import '../../core/storage/tables.dart';
import '../../l10n/app_localizations.dart';
import '../annotations/annotation_history.dart';
import '../annotations/annotations_repository.dart';
import '../earlier_versions/earlier_versions_screen.dart';
import '../library/library_repository.dart';
import '../library/recent_list.dart' show recentDocumentsProvider;
import '../ocr/ocr_job.dart';
import '../opening/open_document.dart';
import '../settings/reading_defaults_provider.dart';
import 'page_layouts.dart';
import 'reader_controller.dart';
import 'reader_menu.dart';

/// The ⋯ button of the Windows reader, with the same commands as the sheet
/// on Android (`ReaderMenuSheet`), as a menu under it. A new command goes in
/// both.
class WindowsReaderMenu extends ConsumerWidget {
  const WindowsReaderMenu({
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
    final provider = readerProvider(document);
    final controller = ref.read(provider.notifier);
    final (page, mode) = ref.watch(
      provider.select((s) => (s.pageNumber, s.mode)),
    );
    final row = ref.watch(
      recentDocumentsProvider.select(
        (all) => all.value?.where((d) => d.hash == document.hash).firstOrNull,
      ),
    );
    final hasEarlierVersions =
        ref.watch(hasEarlierVersionsProvider(document.path)).value ?? false;
    final hasAnnotations = ref.watch(
      annotationsProvider(document.hash)
          .select((annotations) => annotations.value?.isNotEmpty ?? false),
    );
    final canRecognise = canRecogniseText(ref, document, page);
    final canSaveSearchable = canSaveSearchableCopy(ref, document);
    final twoPages = ref.watch(twoPagesProvider);
    final paged = mode == ScrollMode.paged;

    Widget item(
      IconData icon,
      String name,
      VoidCallback onPressed, {
      bool? on,
      MenuSerializableShortcut? shortcut,
    }) => MenuItemButton(
      leadingIcon: Icon(icon),
      // Said, not taken: the reader has its own keys.
      shortcut: shortcut,
      trailingIcon: on ?? false
          ? const Icon(WindowsIcons.check, size: 16)
          : null,
      onPressed: onPressed,
      child: Semantics(checked: on, child: Text(name)),
    );
    const line = Divider(height: 9);

    return ListenableBuilder(
      listenable: history,
      builder: (context, _) => MenuAnchor(
        menuChildren: [
          if (history.canUndo)
            item(
              WindowsIcons.undo,
              l10n.undo,
              actions.onUndo,
              shortcut: const SingleActivator(
                LogicalKeyboardKey.keyZ,
                control: true,
              ),
            ),
          if (history.canRedo)
            item(
              WindowsIcons.redo,
              l10n.redo,
              actions.onRedo,
              shortcut: const SingleActivator(
                LogicalKeyboardKey.keyY,
                control: true,
              ),
            ),
          if (history.canUndo || history.canRedo) line,
          item(
            WindowsIcons.onePage,
            l10n.readerOnePage,
            () => controller.setMode(
              paged ? ScrollMode.continuous : ScrollMode.paged,
            ),
            on: paged,
          ),
          if (isWideWindow(MediaQuery.sizeOf(context)))
            item(
              WindowsIcons.twoPages,
              l10n.twoPagesMenu,
              () => ref.read(twoPagesProvider.notifier).set(!twoPages),
              on: twoPages,
            ),
          item(
            WindowsIcons.rotate,
            l10n.rotateView,
            controller.rotateClockwise,
          ),
          line,
          if (canRecognise)
            item(WindowsIcons.recognise, l10n.ocrMenu, actions.onRecogniseText),
          item(WindowsIcons.sign, l10n.signMenu, actions.onSign),
          item(WindowsIcons.form, l10n.formMenu, actions.onFillIn),
          item(WindowsIcons.organise, l10n.organiseMenu, actions.onOrganise),
          item(WindowsIcons.extract, l10n.toolExtract, actions.onExtract),
          item(WindowsIcons.combine, l10n.newPdfCombine, actions.onCombine),
          item(WindowsIcons.compress, l10n.compressMenu, actions.onCompress),
          if (hasEarlierVersions)
            item(
              WindowsIcons.history,
              l10n.earlierVersionsMenu,
              actions.onEarlierVersions,
            ),
          line,
          item(
            WindowsIcons.print,
            l10n.printDocument,
            actions.onPrint,
            shortcut: const SingleActivator(
              LogicalKeyboardKey.keyP,
              control: true,
            ),
          ),
          item(WindowsIcons.share, l10n.sharePdf, actions.onShare),
          item(
            WindowsIcons.photos,
            l10n.menuPageImage,
            actions.onSavePageImage,
          ),
          if (hasAnnotations)
            item(
              WindowsIcons.comment,
              l10n.menuAnnotatedCopy,
              actions.onSaveAnnotated,
            ),
          if (canSaveSearchable)
            item(
              WindowsIcons.search,
              l10n.menuSearchableCopy,
              actions.onSaveSearchable,
            ),
          line,
          if (row != null)
            item(
              row.isFavorite ? WindowsIcons.starFilled : WindowsIcons.star,
              row.isFavorite ? l10n.favouriteRemove : l10n.favouriteAdd,
              () => ref
                  .read(libraryRepositoryProvider)
                  .setFavorite(document.hash, !row.isFavorite),
            ),
          item(WindowsIcons.info, l10n.documentInfo, actions.onShowInfo),
        ],
        builder: (context, menu, _) => IconButton(
          icon: const Icon(WindowsIcons.more),
          tooltip: l10n.moreTooltip,
          onPressed: () => menu.isOpen ? menu.close() : menu.open(),
        ),
      ),
    );
  }
}
