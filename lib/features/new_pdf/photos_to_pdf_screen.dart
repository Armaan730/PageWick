import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui show Image;
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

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
import '../thumbnails/thumbnails_screen.dart' show ThumbnailGrid;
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

/// Photos from the photo picker, or with [scan] pages from the scanner, as
/// copies in the cache (the old ones deleted first when [fresh]). Empty when
/// the user backs out, or when it failed, which [messenger] says.
Future<List<String>> _getPhotos(
  WidgetRef ref,
  AppLocalizations l10n,
  ScaffoldMessengerState messenger, {
  required bool scan,
  bool fresh = false,
}) async {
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
  }
  return const [];
}

/// The photos about to become a PDF, shown as the pages they'll make, with
/// the page size and quality to make them at (PLAN.md, Phase 10). Tap a
/// page to crop, turn, move or remove it; hold it to drag it somewhere else.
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
  late final List<PhotoPage> _pages = [
    for (final path in widget.photos) PhotoPage(path),
  ];

  /// Every copy this screen has had, removed pages included (Undo may bring
  /// them back), so all of them are deleted at the end.
  late final Set<String> _copies = {...widget.photos};

  /// The page whose tools show in the bottom bar, by path.
  String? _selected;

  /// True once the pages differ from what was picked, so Back asks first.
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

  int get _selectedIndex => _pages.indexWhere((p) => p.path == _selected);

  void _select(String path) =>
      setState(() => _selected = _selected == path ? null : path);

  void _change(void Function() change) => setState(() {
    change();
    _edited = true;
  });

  void _rotate() {
    final i = _selectedIndex;
    _change(() => _pages[i] = _pages[i].rotated());
  }

  Future<void> _crop() async {
    final page = _pages[_selectedIndex];
    final crop = await cropPhoto(context, page);
    if (crop == null || crop == page.crop || !mounted) return;
    // Found again by path: nothing else can change while cropping, but
    // that's cheap to be sure of.
    final i = _pages.indexWhere((p) => p.path == page.path);
    if (i >= 0) _change(() => _pages[i] = _pages[i].cropped(crop));
  }

  /// Moves the selected page [by] places (-1 earlier, 1 later).
  void _step(int by) {
    final i = _selectedIndex;
    _change(() => _pages.insert(i + by, _pages.removeAt(i)));
  }

  /// While dragging [path] over another page: it takes that page's place.
  void _moveTo(String path, String over) {
    final from = _pages.indexWhere((p) => p.path == path);
    final to = _pages.indexWhere((p) => p.path == over);
    if (from < 0 || to < 0 || from == to) return;
    _change(() => _pages.insert(to, _pages.removeAt(from)));
  }

  void _remove() {
    final l10n = AppLocalizations.of(context);
    final i = _selectedIndex;
    final page = _pages[i];
    _change(() {
      _pages.removeAt(i);
      _selected = null;
    });
    _removedMessage = true;
    _messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(l10n.newPdfPageRemoved),
          action: SnackBarAction(
            label: l10n.undo,
            onPressed: () {
              if (!mounted) return;
              setState(() => _pages.insert(math.min(i, _pages.length), page));
            },
          ),
        ),
      );
  }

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
      _pages.addAll([for (final path in added) PhotoPage(path)]);
      _selected = null;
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

  /// Back: first lets go of the selected page, then asks before throwing
  /// away pages the user has worked on.
  Future<void> _back() async {
    if (_selected != null) {
      setState(() => _selected = null);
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
    final count = _pages.length;
    final selected = _selectedIndex;
    return PopScope(
      canPop: _selected == null && !_edited,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(l10n.newPdfTitle),
          actions: [
            if (ref.watch(scannerAvailableProvider).value ?? false)
              IconButton(
                icon: const Icon(Icons.document_scanner_outlined),
                tooltip: l10n.newPdfScanMore,
                onPressed: () => _add(scan: true),
              ),
            IconButton(
              icon: const Icon(Icons.add_photo_alternate_outlined),
              tooltip: l10n.newPdfAddPhotos,
              onPressed: _add,
            ),
          ],
        ),
        body: LayoutBuilder(
          builder: (context, constraints) => CustomScrollView(
            controller: _scroll,
            slivers: [
              SliverPadding(
                padding: readableInsets(
                  context,
                  const EdgeInsets.only(top: Tokens.space2),
                ),
                sliver: SliverList.list(
                  children: [
                    _Labeled(
                      label: l10n.newPdfPageSize,
                      child: SegmentedButton<PageSize>(
                        showSelectedIcon: false,
                        segments: [
                          for (final size in PageSize.values)
                            ButtonSegment(
                              value: size,
                              label: Text(pageSizeName(l10n, size)),
                            ),
                        ],
                        selected: {_size},
                        onSelectionChanged: (selection) {
                          setState(() => _size = selection.single);
                          _settings.setNewPdfPageSize(_size);
                        },
                      ),
                    ),
                    _Labeled(
                      label: l10n.newPdfQuality,
                      child: SegmentedButton<PhotoQuality>(
                        showSelectedIcon: false,
                        segments: [
                          for (final quality in PhotoQuality.values)
                            ButtonSegment(
                              value: quality,
                              label: Text(qualityName(l10n, quality)),
                            ),
                        ],
                        selected: {_quality},
                        onSelectionChanged: (selection) {
                          setState(() => _quality = selection.single);
                          _settings.setNewPdfQuality(_quality);
                        },
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        Tokens.space4,
                        Tokens.space4,
                        Tokens.space4,
                        0,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l10n.newPdfPageCount(count),
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                          const SizedBox(height: Tokens.space1),
                          Text(
                            count == 0 ? l10n.newPdfEmpty : l10n.newPdfHint,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              SliverPadding(
                padding: readableInsets(
                  context,
                  const EdgeInsets.all(ThumbnailGrid.padding),
                ),
                sliver: SliverGrid.builder(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: ThumbnailGrid.columnsFor(
                      constraints.maxWidth.clamp(0, Tokens.readableWidth),
                    ),
                    mainAxisSpacing: ThumbnailGrid.spacing,
                    crossAxisSpacing: ThumbnailGrid.spacing,
                    childAspectRatio: ThumbnailGrid.tileAspectRatio,
                  ),
                  itemCount: count,
                  // Pages keep their tile (and its loaded preview) as they
                  // move, and a page being dragged keeps its drag.
                  findChildIndexCallback: (key) {
                    final i = _pages.indexWhere((p) => ValueKey(p.path) == key);
                    return i < 0 ? null : i;
                  },
                  itemBuilder: (context, index) {
                    final page = _pages[index];
                    return _PageTile(
                      key: ValueKey(page.path),
                      page: page,
                      size: _size,
                      number: index + 1,
                      pageCount: count,
                      selected: page.path == _selected,
                      onTap: () => _select(page.path),
                      onDragOver: (dragged) => _moveTo(dragged, page.path),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
        // Padding, not ReadableWidth: its Center would fill the whole height.
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: readableInsets(
              context,
              const EdgeInsets.symmetric(
                horizontal: Tokens.space4,
                vertical: Tokens.space3,
              ),
            ),
            child: selected < 0
                ? FilledButton.icon(
                    onPressed: count == 0 ? null : _create,
                    icon: const Icon(Icons.picture_as_pdf_outlined),
                    label: Text(l10n.newPdfCreate),
                  )
                : _PageTools(
                    number: selected + 1,
                    onCrop: _crop,
                    onRotate: _rotate,
                    onEarlier: selected > 0 ? () => _step(-1) : null,
                    onLater: selected < count - 1 ? () => _step(1) : null,
                    onRemove: _remove,
                    onDone: () => setState(() => _selected = null),
                  ),
          ),
        ),
      ),
    );
  }

  Future<void> _create() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final pages = List.of(_pages);
    final total = pages.length;
    final done = ValueNotifier(0);
    final progress = showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => PopScope(
        canPop: false,
        child: AlertDialog(
          title: Text(l10n.newPdfMaking),
          content: ValueListenableBuilder(
            valueListenable: done,
            builder: (context, done, _) => Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LinearProgressIndicator(value: done / total),
                const SizedBox(height: Tokens.space3),
                Text(l10n.newPdfProgress(done, total)),
              ],
            ),
          ),
        ),
      ),
    );
    String? path;
    String? failure;
    try {
      path = await ref
          .read(photoPdfMakerProvider)
          .make(
            pages,
            size: _size,
            quality: _quality,
            name: photosPdfName(DateTime.now(), scan: widget.scanned),
            onProgress: (n) => done.value = n,
          );
    } on PhotoUnreadable catch (e, stack) {
      ref.read(loggerProvider).error(e, stack, context: 'photos to pdf');
      failure = l10n.newPdfPhotoUnreadable(e.index + 1);
      // Its tools are right there, to remove it.
      if (mounted) setState(() => _selected = pages[e.index].path);
    } on Object catch (e, stack) {
      ref.read(loggerProvider).error(e, stack, context: 'photos to pdf');
      failure =
          e is DocumentAccessException &&
              e.failure == DocumentAccessFailure.noSpace
          ? l10n.errorNoSpace
          : l10n.newPdfFailed;
    }
    navigator.pop(); // the progress dialog
    await progress;
    if (path != null) {
      // The new PDF takes this screen's place, so Back goes home.
      await navigator.pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => OpenDocumentScreen(request: OpenPath(path!)),
        ),
      );
    } else if (failure != null) {
      messenger.showSnackBar(SnackBar(content: Text(failure)));
    }
  }
}

/// The selected page's tools, in place of Create PDF.
class _PageTools extends StatelessWidget {
  const _PageTools({
    required this.number,
    required this.onCrop,
    required this.onRotate,
    required this.onEarlier,
    required this.onLater,
    required this.onRemove,
    required this.onDone,
  });

  final int number;
  final VoidCallback onCrop;
  final VoidCallback onRotate;
  final VoidCallback? onEarlier;
  final VoidCallback? onLater;
  final VoidCallback onRemove;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final name = l10n.newPdfPageNumber(number);
    final style = Theme.of(context).textTheme.titleSmall;
    final label = Text(name, style: style, overflow: TextOverflow.ellipsis);
    final tools = [
      IconButton(
        icon: const Icon(Icons.crop),
        tooltip: l10n.newPdfCrop,
        onPressed: onCrop,
      ),
      IconButton(
        icon: const Icon(Icons.rotate_right),
        tooltip: l10n.newPdfRotate,
        onPressed: onRotate,
      ),
      IconButton(
        icon: const Icon(Icons.arrow_back),
        tooltip: l10n.newPdfMoveEarlier,
        onPressed: onEarlier,
      ),
      IconButton(
        icon: const Icon(Icons.arrow_forward),
        tooltip: l10n.newPdfMoveLater,
        onPressed: onLater,
      ),
      IconButton(
        icon: const Icon(Icons.delete_outline),
        tooltip: l10n.newPdfRemove,
        onPressed: onRemove,
      ),
      IconButton(
        icon: const Icon(Icons.check),
        tooltip: l10n.selectionDone,
        onPressed: onDone,
      ),
    ];
    return LayoutBuilder(
      builder: (context, box) {
        // Six 48 dp buttons leave a narrow phone little room for "Page 12",
        // more so with large text: then it goes above them.
        final painter = TextPainter(
          text: TextSpan(text: name, style: style),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          maxLines: 1,
        )..layout();
        final labelWidth = painter.width;
        painter.dispose();
        if (labelWidth + Tokens.space2 + tools.length * 48 <= box.maxWidth) {
          return Row(
            children: [
              Expanded(child: label),
              ...tools,
            ],
          );
        }
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            label,
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: tools,
            ),
          ],
        );
      },
    );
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

/// A small label above a control.
class _Labeled extends StatelessWidget {
  const _Labeled({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      Tokens.space4,
      Tokens.space2,
      Tokens.space4,
      Tokens.space2,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.bodyMedium),
        const SizedBox(height: Tokens.space2),
        SizedBox(width: double.infinity, child: child),
      ],
    ),
  );
}

/// One photo as the page it will become, with its page number underneath.
/// Tap to select it; hold to drag it to another place.
class _PageTile extends StatelessWidget {
  const _PageTile({
    super.key,
    required this.page,
    required this.size,
    required this.number,
    required this.pageCount,
    required this.selected,
    required this.onTap,
    required this.onDragOver,
  });

  final PhotoPage page;
  final PageSize size;
  final int number;
  final int pageCount;
  final bool selected;
  final VoidCallback onTap;

  /// Another page, by path, is being dragged over this one.
  final void Function(String dragged) onDragOver;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colours = Theme.of(context).colorScheme;
    final labels = Theme.of(context).textTheme.labelMedium!.copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
      color: selected ? colours.primary : null,
      fontWeight: selected ? FontWeight.w700 : null,
    );
    return LayoutBuilder(
      builder: (context, box) {
        final preview = PagePreview(
          path: page.path,
          quarterTurns: page.quarterTurns,
          crop: page.crop,
          size: size,
          selected: selected,
        );
        return DragTarget<String>(
          onWillAcceptWithDetails: (details) {
            if (details.data != page.path) onDragOver(details.data);
            return true;
          },
          builder: (context, _, _) => LongPressDraggable<String>(
            data: page.path,
            // The page lifted under the finger, at its size in the grid.
            feedback: SizedBox(
              width: box.maxWidth,
              height: box.maxHeight * 0.85,
              child: Opacity(opacity: 0.9, child: preview),
            ),
            childWhenDragging: Opacity(
              opacity: 0.3,
              child: Column(
                children: [
                  Expanded(child: preview),
                  const SizedBox(height: Tokens.space1),
                  Text('$number', style: labels),
                ],
              ),
            ),
            // One TalkBack stop per page: "Page 3 of 5", selected or not.
            child: MergeSemantics(
              child: Semantics(
                selected: selected,
                child: InkWell(
                  onTap: onTap,
                  borderRadius: BorderRadius.circular(Tokens.space1),
                  child: Column(
                    children: [
                      Expanded(child: preview),
                      const SizedBox(height: Tokens.space1),
                      Text(
                        '$number',
                        semanticsLabel: l10n.pageOfCount(number, pageCount),
                        style: labels,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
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

  /// Outlined, as the page whose tools are showing.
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
    final decor = PageWickDecor.of(context);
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
    return Center(
      child: AspectRatio(
        aspectRatio: page.width / page.height,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: Colors.white,
            boxShadow: [?decor.pageShadow],
          ),
          position: DecorationPosition.background,
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: widget.selected
                  ? Border.all(
                      color: Theme.of(context).colorScheme.primary,
                      width: 3,
                    )
                  : Border.all(color: decor.thumbnailBorder, width: 0.5),
            ),
            position: DecorationPosition.foreground,
            child: LayoutBuilder(
              builder: (context, box) {
                if (_failed) {
                  return const Center(
                    child: Icon(
                      Icons.broken_image_outlined,
                      color: Colors.grey,
                    ),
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
          ),
        ),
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
