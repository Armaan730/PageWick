import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui show Image;
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/action_message.dart';
import '../../app/own_screen.dart';
import '../../app/parts/floating_dock.dart';
import '../../app/readable_width.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';
import '../../core/platform/document_source.dart';
import '../../core/platform/scanner_service.dart';
import '../../core/storage/settings_store.dart';
import '../../core/util/logger.dart';
import '../../l10n/app_localizations.dart';
import '../opening/open_document.dart';
import '../opening/open_document_screen.dart';
import '../tools/dashed_page.dart';
import '../tools/floating_tool.dart';
import '../tools/page_order.dart';
import '../tools/page_tile.dart';
import '../tools/tool_bar.dart';
import '../tools/tool_sheets.dart';
import 'crop_screen.dart';
import 'page_setup.dart';
import 'photo_pdf_maker.dart';

/// Home → New PDF: lets the user pick photos, or with [scan] scan pages
/// with the camera, then opens [PhotosToPdfScreen] with them. Does nothing
/// if they come back with none.
Future<void> startPhotosToPdf(
  BuildContext context,
  WidgetRef ref, {
  bool scan = false,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context);
  final photos = await _getPhotos(
    ref,
    AppLocalizations.of(context),
    messenger,
    scan: scan,
    fresh: true,
  );
  if (photos.isEmpty) return;
  await navigator.push(
    MaterialPageRoute<void>(
      builder: (_) => PhotosToPdfScreen(photos: photos, scanned: scan),
    ),
  );
}

/// True while the photo picker or the scanner is open (or opening).
bool _gettingPhotos = false;

/// Photos from the photo picker, or with [scan] pages from the scanner, as
/// copies in the cache (the old ones deleted first when [fresh]). Empty when
/// the user backs out, or when it failed, which [messenger] says.
///
/// Empty, quietly, while one is already open: a second tap before Android
/// has shown the first would otherwise be refused ("already open") and
/// reported as a failure.
Future<List<String>> _getPhotos(
  WidgetRef ref,
  AppLocalizations l10n,
  ScaffoldMessengerState messenger, {
  required bool scan,
  bool fresh = false,
}) async {
  if (_gettingPhotos) return const [];
  _gettingPhotos = true;
  try {
    return scan
        ? await ref.read(scannerServiceProvider).scan(fresh: fresh)
        : await ref.read(documentSourceProvider).pickImages(fresh: fresh);
  } on ScannerUnavailable catch (e, stack) {
    ref.read(loggerProvider).error(e, stack, context: 'scan');
    messenger.showSnackBar(SnackBar(content: Text(l10n.newPdfScanFailed)));
  } on DocumentAccessException catch (e, stack) {
    ref.read(loggerProvider).error(e, stack, context: 'pick photos');
    messenger.showSnackBar(SnackBar(content: Text(l10n.newPdfPickFailed)));
  } finally {
    _gettingPhotos = false;
  }
  return const [];
}

/// The photos about to become a PDF, shown as the pages they'll make, with
/// the page size and quality to make them at (PLAN.md, Phase 10). Tap pages
/// to select them, then crop, turn, move or remove them; hold one to drag it.
class PhotosToPdfScreen extends ConsumerStatefulWidget {
  const PhotosToPdfScreen({
    super.key,
    required this.photos,
    this.scanned = false,
  });

  /// Copies of the chosen photos in the app's cache. They, and any added
  /// later, are deleted when the screen closes.
  final List<String> photos;

  /// Started from the scanner: the PDF is called "Scan …", not "Photos …".
  final bool scanned;

  @override
  ConsumerState<PhotosToPdfScreen> createState() => _PhotosToPdfScreenState();
}

class _PhotosToPdfScreenState extends ConsumerState<PhotosToPdfScreen> {
  late final SettingsStore _settings;
  late PageSize _size;
  late PhotoQuality _quality;
  List<PhotoPage> _pages = [];

  /// The new PDF's name; tapped in the bar to change it.
  late String _name = photosPdfName(DateTime.now(), scan: widget.scanned);

  /// Every copy this screen has had, removed pages included (Undo may bring
  /// them back), so all of them are deleted at the end.
  late final Set<String> _copies = {...widget.photos};

  /// The selected pages, by path.
  final _selected = <String>{};

  /// While creating the PDF: how many pages are done.
  int? _done;

  /// True once the pages differ from what was picked, or the PDF has been
  /// named, so Back asks first.
  bool _edited = false;

  final _scroll = ScrollController();
  ScaffoldMessengerState? _messenger;

  /// True once "Page removed" has been shown, so it's taken away on leaving.
  bool _removedMessage = false;

  @override
  void initState() {
    super.initState();
    _settings = ref.read(settingsStoreProvider);
    _size =
        _settings.newPdfPageSize ??
        defaultPageSize(PlatformDispatcher.instance.locale.countryCode);
    _quality = _settings.newPdfQuality;
    _pages = [for (final path in widget.photos) PhotoPage(path)];
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _messenger = ScaffoldMessenger.of(context);
  }

  @override
  void dispose() {
    // "Page removed" and its Undo mean nothing once the screen is gone. The
    // messenger can't change during dispose, so after this frame.
    final messenger = _messenger;
    if (_removedMessage && messenger != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        // Not if the whole app is going (the messenger goes with it).
        if (messenger.mounted) messenger.hideCurrentSnackBar();
      });
    }
    _scroll.dispose();
    // The PDF has what it needs; the copies only take up space.
    for (final path in _copies) {
      File(path).delete().ignore();
    }
    super.dispose();
  }

  bool _isSelected(PhotoPage page) => _selected.contains(page.path);

  void _select(String path) => setState(() {
    if (!_selected.remove(path)) _selected.add(path);
  });

  void _unselect() => setState(_selected.clear);

  void _change(void Function() change) => setState(() {
    change();
    _edited = true;
  });

  void _rotate() => _change(
    () => _pages = [
      for (final page in _pages) _isSelected(page) ? page.rotated() : page,
    ],
  );

  /// Crops the one page selected.
  Future<void> _crop() async {
    final page = _pages.firstWhere(_isSelected);
    final crop = await cropPhoto(context, page);
    if (crop == null || crop == page.crop || !mounted) return;
    _change(
      () => _pages = [
        for (final other in _pages)
          other.path == page.path ? other.cropped(crop) : other,
      ],
    );
  }

  Future<void> _move() async {
    final after = await askWhereToMove(
      context,
      count: _selected.length,
      pageCount: _pages.length,
    );
    if (after == null || !mounted) return;
    _change(() {
      _pages = movedAfter(_pages, _pages.where(_isSelected).toSet(), after);
      _selected.clear();
    });
  }

  /// While dragging page [path] over page [over]: it takes that page's
  /// place, along with the selected pages.
  void _dragOver(String path, String over) {
    PhotoPage? find(String path) =>
        _pages.where((page) => page.path == path).firstOrNull;
    final (dragged, target) = (find(path), find(over));
    if (dragged == null || target == null) return;
    final moved = movedOver(
      _pages,
      group: {dragged, ..._pages.where(_isSelected)},
      dragged: dragged,
      over: target,
    );
    if (!identical(moved, _pages)) _change(() => _pages = moved);
  }

  void _remove() {
    final l10n = AppLocalizations.of(context);
    final removed = _pages.indexed.where((p) => _isSelected(p.$2)).toList();
    _change(() {
      _pages = [
        for (final page in _pages)
          if (!_isSelected(page)) page,
      ];
      _selected.clear();
    });
    _removedMessage = true;
    final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
    showActionMessage(
      messenger,
      text: l10n.newPdfPagesRemoved(removed.length),
      label: l10n.undo,
      onPressed: () {
        if (!mounted || _done != null) return;
        // First to last, so each goes back to the place it had.
        final pages = List.of(_pages);
        for (final (i, page) in removed) {
          pages.insert(math.min(i, pages.length), page);
        }
        setState(() => _pages = pages);
      },
    );
  }

  Future<void> _rename() async {
    final name = await askPdfName(context, _name);
    if (name == null || name == _name || !mounted) return;
    setState(() {
      _name = name;
      _edited = true;
    });
  }

  Future<void> _options() => showToolSheet<void>(
    context,
    title: AppLocalizations.of(context).newPdfOptions,
    children: (_) => [
      _PageOptions(
        size: _size,
        quality: _quality,
        onSize: (size) {
          setState(() => _size = size);
          _settings.setNewPdfPageSize(size);
        },
        onQuality: (quality) {
          setState(() => _quality = quality);
          _settings.setNewPdfQuality(quality);
        },
      ),
    ],
  );

  /// Adds photos, or with [scan] scanned pages, at the end.
  Future<void> _add({bool scan = false}) async {
    final messenger = _messenger;
    if (messenger == null) return;
    final added = await _getPhotos(
      ref,
      AppLocalizations.of(context),
      messenger,
      scan: scan,
    );
    if (added.isEmpty || !mounted) return;
    _copies.addAll(added);
    _change(() {
      _pages = [..._pages, for (final path in added) PhotoPage(path)];
      _selected.clear();
    });
    // Show where they went: at the end.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: Tokens.pageEnter,
          curve: Tokens.enterCurve,
        );
      }
    });
  }

  /// Back: first lets go of the selected pages, then asks before throwing
  /// away pages the user has worked on.
  Future<void> _back() async {
    if (_done != null) return;
    if (_selected.isNotEmpty) {
      _unselect();
      return;
    }
    final l10n = AppLocalizations.of(context);
    final navigator = Navigator.of(context);
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.newPdfDiscardTitle),
        content: Text(l10n.newPdfDiscardBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.newPdfDiscard),
          ),
        ],
      ),
    );
    if (discard == true && mounted) navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final creating = _done != null;
    final floating = PageWickDecor.of(context).floatingBars;
    return PopScope(
      canPop: _selected.isEmpty && !_edited && !creating,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        extendBody: floating,
        appBar: floating
            ? floatingToolTop(
                context,
                title: l10n.newPdfTitle,
                selected: _selected.length,
                onStop: _unselect,
                option: _OptionsPill(
                  size: _size,
                  quality: _quality,
                  onTap: _options,
                ),
              )
            : AppBar(
                toolbarHeight: ToolTitle.height(context),
                title: ToolTitle(
                  title: l10n.newPdfTitle,
                  subtitle: l10n.newPdfPhotoCount(_pages.length),
                ),
              ),
        body: AbsorbPointer(
          absorbing: creating,
          child: CustomScrollView(
            controller: _scroll,
            slivers: [
              SliverPadding(
                padding: readableInsets(
                  context,
                  const EdgeInsets.fromLTRB(
                    Tokens.space4,
                    Tokens.space2,
                    Tokens.space4,
                    0,
                  ),
                ),
                sliver: SliverList.list(
                  children: [
                    if (floating) ...[
                      ToolHeader(
                        title: l10n.newPdfTitle,
                        subtitle: l10n.newPdfPhotoCount(_pages.length),
                      ),
                      const SizedBox(height: Tokens.space4),
                      ToolNameCard(name: _name, onTap: _rename),
                    ] else
                      _OptionsRow(
                        size: _size,
                        quality: _quality,
                        onTap: _options,
                      ),
                    const SizedBox(height: Tokens.space4),
                    Text(
                      _pages.isEmpty ? l10n.newPdfEmpty : l10n.newPdfTapHint,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              ..._grid(l10n),
              const SliverDockSpace(),
            ],
          ),
        ),
        bottomNavigationBar: _bar(l10n),
      ),
    );
  }

  bool get _canScan => ref.watch(scannerAvailableProvider).value ?? false;

  /// The pages, then Add photos and Scan more: a dashed page after the last
  /// one, or under the pages when the text is too large for that.
  List<Widget> _grid(AppLocalizations l10n) {
    final count = _pages.length;
    // On the dock instead, where bars float.
    final floating = PageWickDecor.of(context).floatingBars;
    final add = _AddTile(
      onPhotos: _add,
      onScan: _canScan ? () => _add(scan: true) : null,
      below: MediaQuery.textScalerOf(context).scale(14) > 14 * 1.3,
    );
    return [
      SliverPadding(
        padding: readableInsets(context, const EdgeInsets.all(Tokens.space4)),
        sliver: SliverGrid.builder(
          gridDelegate: PageGridDelegate(
            context,
            maxPageWidth: floating ? 190 : 132,
          ),
          itemCount: count + (add.below || floating ? 0 : 1),
          // Pages keep their tile (and its loaded preview) as they move,
          // and a page being dragged keeps its drag.
          findChildIndexCallback: (key) {
            final i = _pages.indexWhere((p) => ValueKey(p.path) == key);
            return i < 0 ? null : i;
          },
          itemBuilder: (context, index) {
            if (index == count) return add;
            final page = _pages[index];
            final selected = _isSelected(page);
            return PageTile<String>(
              key: ValueKey(page.path),
              id: page.path,
              page: PagePreview(
                path: page.path,
                quarterTurns: page.quarterTurns,
                crop: page.crop,
                size: _size,
                selected: selected,
              ),
              number: index + 1,
              pageCount: count,
              selected: selected,
              dragged: _selected.length + (selected ? 0 : 1),
              onTap: () => _select(page.path),
              onDragOver: (dragged) => _dragOver(dragged, page.path),
            );
          },
        ),
      ),
      if (add.below && !floating)
        SliverPadding(
          padding: readableInsets(
            context,
            const EdgeInsets.fromLTRB(
              Tokens.space4,
              0,
              Tokens.space4,
              Tokens.space4,
            ),
          ),
          sliver: SliverToBoxAdapter(child: add),
        ),
    ];
  }

  Widget _bar(AppLocalizations l10n) {
    final count = _pages.length;
    if (_done case final done?) {
      return ToolBarProgress(
        label: l10n.newPdfProgress(done, count),
        value: done / count,
      );
    }
    final tools = [
      BarAction(
        icon: Icons.crop,
        label: l10n.newPdfCrop,
        disabledReason: _selected.length > 1 ? l10n.newPdfCropOne : null,
        onTap: _crop,
      ),
      BarAction(
        icon: Icons.rotate_right,
        label: l10n.newPdfRotate,
        onTap: _rotate,
      ),
      BarAction(
        icon: Icons.low_priority,
        label: l10n.allPdfsMove,
        onTap: _move,
      ),
      BarAction(
        icon: Icons.delete_outline,
        label: l10n.newPdfRemove,
        onTap: _remove,
      ),
    ];
    if (PageWickDecor.of(context).floatingBars) {
      return FloatingDock(
        label: _selected.isEmpty ? l10n.newPdfTitle : l10n.pageToolsLabel,
        tools: _selected.isNotEmpty
            ? dockTools(tools)
            : [
                DockTool(
                  icon: const Icon(Icons.add_photo_alternate_outlined),
                  label: l10n.newPdfAddPhotos,
                  roomy: true,
                  onPressed: _add,
                ),
                if (_canScan)
                  DockTool(
                    icon: const Icon(Icons.document_scanner_outlined),
                    label: l10n.newPdfScanMoreShort,
                    roomy: true,
                    onPressed: () => _add(scan: true),
                  ),
              ],
        button: MainButton(
          icon: Icons.check,
          label: l10n.newPdfCreateShort,
          name: MainButtonName.under,
          round: true,
          onPressed: count == 0 ? null : _create,
        ),
      );
    }
    if (_selected.isEmpty) {
      return ToolBar(
        title: _name,
        detail: l10n.pagesWhere(count),
        onEditTitle: _rename,
        actions: [
          ToolBarButton(
            label: l10n.newPdfCreate,
            onPressed: count == 0 ? null : _create,
          ),
        ],
      );
    }
    return SelectionActionsBar(
      count: _selected.length,
      onStop: _unselect,
      tall: true,
      actions: tools,
    );
  }

  Future<void> _create() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final screen = ModalRoute.of(context)!;
    final pages = List.of(_pages);
    setState(() => _done = 0);
    String? path;
    String? failure;
    try {
      path = await ref
          .read(photoPdfMakerProvider)
          .make(
            pages,
            size: _size,
            quality: _quality,
            name: _name,
            onProgress: (n) {
              if (mounted) setState(() => _done = n);
            },
          );
    } on PhotoUnreadable catch (e, stack) {
      ref.read(loggerProvider).error(e, stack, context: 'photos to pdf');
      failure = l10n.newPdfPhotoUnreadable(e.index + 1);
      // Its tools are right there, to remove it.
      _selected.add(pages[e.index].path);
    } on Object catch (e, stack) {
      ref.read(loggerProvider).error(e, stack, context: 'photos to pdf');
      failure =
          e is DocumentAccessException &&
              e.failure == DocumentAccessFailure.noSpace
          ? l10n.errorNoSpace
          : l10n.newPdfFailed;
    }
    if (path != null) {
      // The new PDF takes this screen's place, so Back goes home.
      screen.replaceWith(
        MaterialPageRoute<void>(
          builder: (_) => OpenDocumentScreen(request: OpenPath(path!)),
        ),
      );
    } else if (failure != null) {
      if (mounted) setState(() => _done = null);
      messenger.showSnackBar(SnackBar(content: Text(failure)));
    }
  }
}

String pageSizeName(AppLocalizations l10n, PageSize size) => switch (size) {
  PageSize.a4 => l10n.pageSizeA4,
  PageSize.letter => l10n.pageSizeLetter,
  PageSize.fit => l10n.pageSizeFit,
};

String qualityName(AppLocalizations l10n, PhotoQuality quality) =>
    switch (quality) {
      PhotoQuality.smaller => l10n.qualitySmaller,
      PhotoQuality.standard => l10n.qualityStandard,
      PhotoQuality.best => l10n.qualityBest,
    };

/// "A4 pages, standard quality".
String _optionsText(
  AppLocalizations l10n,
  PageSize size,
  PhotoQuality quality,
) {
  final word = qualityName(l10n, quality).toLowerCase();
  return size == PageSize.fit
      ? l10n.newPdfOptionsFit(word)
      : l10n.newPdfOptionsPaper(pageSizeName(l10n, size), word);
}

/// [_OptionsRow] where bars float: a pill at the top.
class _OptionsPill extends StatelessWidget {
  const _OptionsPill({
    required this.size,
    required this.quality,
    required this.onTap,
  });

  final PageSize size;
  final PhotoQuality quality;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return FilledButton(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 48),
        padding: const EdgeInsetsDirectional.only(start: 16, end: 20),
        backgroundColor: scheme.tertiaryContainer,
        foregroundColor: scheme.onTertiaryContainer,
      ),
      onPressed: onTap,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: Tokens.space2,
        children: [
          const Icon(Icons.tune, size: 22),
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                _optionsText(AppLocalizations.of(context), size, quality),
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// "A4 pages, standard quality": opens the sheet to choose them in.
class _OptionsRow extends StatelessWidget {
  const _OptionsRow({
    required this.size,
    required this.quality,
    required this.onTap,
  });

  final PageSize size;
  final PhotoQuality quality;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colours = theme.colorScheme;
    return Material(
      color: colours.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: colours.outlineVariant),
        borderRadius: BorderRadius.circular(
          PageWickDecor.of(context).cardRadius,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: MergeSemantics(
        child: Semantics(
          button: true,
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: Tokens.space4,
                  vertical: Tokens.space2,
                ),
                child: Row(
                  children: [
                    Icon(Icons.tune, color: colours.onSurfaceVariant),
                    const SizedBox(width: Tokens.space4),
                    Expanded(
                      child: Text(
                        _optionsText(l10n, size, quality),
                        style: theme.textTheme.bodyLarge,
                      ),
                    ),
                    Icon(Icons.expand_more, color: colours.onSurfaceVariant),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The page sizes and picture qualities, each with what it means.
class _PageOptions extends StatefulWidget {
  const _PageOptions({
    required this.size,
    required this.quality,
    required this.onSize,
    required this.onQuality,
  });

  final PageSize size;
  final PhotoQuality quality;
  final ValueChanged<PageSize> onSize;
  final ValueChanged<PhotoQuality> onQuality;

  @override
  State<_PageOptions> createState() => _PageOptionsState();
}

class _PageOptionsState extends State<_PageOptions> {
  late PageSize _size = widget.size;
  late PhotoQuality _quality = widget.quality;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    Widget heading(String text) => Padding(
      padding: const EdgeInsets.only(top: Tokens.space2),
      child: Semantics(
        header: true,
        child: Text(text, style: Theme.of(context).textTheme.titleSmall),
      ),
    );
    Widget choice<T>(T value, String name, String note) => RadioListTile<T>(
      value: value,
      contentPadding: EdgeInsets.zero,
      title: Text(name),
      subtitle: Text(note),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        heading(l10n.newPdfPageSize),
        RadioGroup<PageSize>(
          groupValue: _size,
          onChanged: (size) {
            if (size == null) return;
            setState(() => _size = size);
            widget.onSize(size);
          },
          child: Column(
            children: [
              for (final size in PageSize.values)
                choice(size, pageSizeName(l10n, size), switch (size) {
                  PageSize.a4 => l10n.pageSizeA4Note,
                  PageSize.letter => l10n.pageSizeLetterNote,
                  PageSize.fit => l10n.pageSizeFitNote,
                }),
            ],
          ),
        ),
        heading(l10n.newPdfQuality),
        RadioGroup<PhotoQuality>(
          groupValue: _quality,
          onChanged: (quality) {
            if (quality == null) return;
            setState(() => _quality = quality);
            widget.onQuality(quality);
          },
          child: Column(
            children: [
              for (final quality in PhotoQuality.values)
                choice(quality, qualityName(l10n, quality), switch (quality) {
                  PhotoQuality.smaller => l10n.qualitySmallerNote,
                  PhotoQuality.standard => l10n.qualityStandardNote,
                  PhotoQuality.best => l10n.qualityBestNote,
                }),
            ],
          ),
        ),
      ],
    );
  }
}

/// Add photos and Scan more: in a dashed page after the last one, or with
/// [below] one under the other, as wide as the screen.
class _AddTile extends StatelessWidget {
  const _AddTile({
    required this.onPhotos,
    required this.onScan,
    required this.below,
  });

  final VoidCallback onPhotos;

  /// Null on phones without the scanner.
  final VoidCallback? onScan;
  final bool below;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colour = theme.colorScheme.primary;
    Widget button(IconData icon, String label, VoidCallback onTap) {
      final text = Text(
        label,
        textAlign: TextAlign.center,
        style: theme.textTheme.labelLarge?.copyWith(color: colour),
      );
      return MergeSemantics(
        child: Semantics(
          button: true,
          child: InkWell(
            onTap: onTap,
            child: below
                ? Padding(
                    padding: const EdgeInsets.all(Tokens.space3),
                    child: Row(
                      children: [
                        Icon(icon, color: colour),
                        const SizedBox(width: Tokens.space3),
                        Flexible(child: text),
                      ],
                    ),
                  )
                : Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Icon(icon, color: colour),
                      const SizedBox(height: Tokens.space1),
                      text,
                    ],
                  ),
          ),
        ),
      );
    }

    final photos = button(
      Icons.add_photo_alternate_outlined,
      l10n.newPdfAddPhotos,
      onPhotos,
    );
    final scan = onScan == null
        ? null
        : button(
            Icons.document_scanner_outlined,
            l10n.newPdfScanMoreShort,
            onScan!,
          );
    final line = Divider(
      height: 1,
      indent: Tokens.space4,
      endIndent: Tokens.space4,
      color: theme.colorScheme.outlineVariant,
    );
    if (below) {
      return DashedPage(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            photos,
            if (scan != null) ...[line, scan],
          ],
        ),
      );
    }
    // Level with the pages beside it, which have a number underneath.
    return Padding(
      padding: EdgeInsets.only(
        bottom: PageTile.labelGap + MediaQuery.textScalerOf(context).scale(16),
      ),
      child: DashedPage(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: photos),
            if (scan != null) ...[line, Expanded(child: scan)],
          ],
        ),
      ),
    );
  }
}

/// The page a photo will make: white paper of [size], turned to suit the
/// photo, with the photo (cut to [crop], turned [quarterTurns] times) where
/// [layoutPage] puts it.
class PagePreview extends StatefulWidget {
  const PagePreview({
    super.key,
    required this.path,
    required this.size,
    this.quarterTurns = 0,
    this.crop = PhotoPage.fullCrop,
    this.selected = false,
  });

  final String path;
  final PageSize size;
  final int quarterTurns;

  /// See [PhotoPage.crop].
  final Rect crop;

  /// Outlined and ticked.
  final bool selected;

  /// Pixels across the preview is decoded at; enough for a grid tile.
  static const decodeWidth = 360;

  @override
  State<PagePreview> createState() => _PagePreviewState();
}

class _PagePreviewState extends State<PagePreview> {
  ImageStream? _stream;
  late final _listener = ImageStreamListener(
    (info, _) => setState(() {
      _image?.dispose();
      _image = info;
    }),
    onError: (_, _) => setState(() => _failed = true),
  );
  ImageInfo? _image;
  bool _failed = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolve();
  }

  @override
  void didUpdateWidget(PagePreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path) _resolve();
  }

  void _resolve() {
    final stream = ResizeImage(
      FileImage(File(widget.path)),
      width: PagePreview.decodeWidth,
    ).resolve(createLocalImageConfiguration(context));
    if (stream.key == _stream?.key) return;
    _stream?.removeListener(_listener);
    _stream = stream..addListener(_listener);
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final image = _image?.image;
    final photo = image == null
        ? null
        : PhotoPage(
            widget.path,
            quarterTurns: widget.quarterTurns,
            crop: widget.crop,
          ).shownSize(Size(image.width.toDouble(), image.height.toDouble()));
    final layout = photo == null ? null : layoutPage(photo, widget.size);
    // Until the photo has loaded, a blank portrait page.
    final page = layout?.page ?? (widget.size.paper ?? PageSize.a4.paper!);
    return PageSheet(
      aspectRatio: page.width / page.height,
      selected: widget.selected,
      child: LayoutBuilder(
        builder: (context, box) {
          if (_failed) {
            return const Center(
              child: Icon(Icons.broken_image_outlined, color: Colors.grey),
            );
          }
          if (layout == null) return const SizedBox.expand();
          final scale = box.maxWidth / layout.page.width;
          final rect = layout.image;
          return Stack(
            children: [
              Positioned(
                left: rect.left * scale,
                top: rect.top * scale,
                width: rect.width * scale,
                height: rect.height * scale,
                child: RotatedBox(
                  quarterTurns: widget.quarterTurns,
                  child: CustomPaint(
                    painter: PhotoPartPainter(image!, widget.crop),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Paints [crop] (see [PhotoPage.crop]) of [image], stretched over the
/// whole canvas.
class PhotoPartPainter extends CustomPainter {
  const PhotoPartPainter(this.image, this.crop);

  final ui.Image image;
  final Rect crop;

  @override
  void paint(Canvas canvas, Size size) {
    final whole = Size(image.width.toDouble(), image.height.toDouble());
    canvas.drawImageRect(
      image,
      partOf(whole, crop),
      Offset.zero & size,
      Paint()..filterQuality = FilterQuality.medium,
    );
  }

  @override
  bool shouldRepaint(PhotoPartPainter old) =>
      old.image != image || old.crop != crop;
}
