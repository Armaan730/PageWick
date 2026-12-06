import 'dart:io';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/readable_width.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';
import '../../core/platform/document_source.dart';
import '../../core/storage/settings_store.dart';
import '../../core/util/logger.dart';
import '../../l10n/app_localizations.dart';
import '../opening/open_document.dart';
import '../opening/open_document_screen.dart';
import '../thumbnails/thumbnails_screen.dart' show ThumbnailGrid;
import 'page_setup.dart';
import 'photo_pdf_maker.dart';

/// Home → New PDF: lets the user pick photos, then opens [PhotosToPdfScreen]
/// with them. Does nothing if they pick none.
Future<void> startPhotosToPdf(BuildContext context, WidgetRef ref) async {
  final l10n = AppLocalizations.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context);
  final List<String> photos;
  try {
    photos = await ref.read(documentSourceProvider).pickImages(fresh: true);
  } on DocumentAccessException catch (e, stack) {
    ref.read(loggerProvider).error(e, stack, context: 'pick photos');
    messenger.showSnackBar(SnackBar(content: Text(l10n.newPdfPickFailed)));
    return;
  }
  if (photos.isEmpty) return;
  await navigator.push(
    MaterialPageRoute<void>(builder: (_) => PhotosToPdfScreen(photos: photos)),
  );
}

/// The photos about to become a PDF, shown as the pages they'll make, with
/// the page size and quality to make them at (PLAN.md, Phase 10).
class PhotosToPdfScreen extends ConsumerStatefulWidget {
  const PhotosToPdfScreen({super.key, required this.photos});

  /// Copies of the chosen photos in the app's cache. They're deleted when
  /// the screen closes.
  final List<String> photos;

  @override
  ConsumerState<PhotosToPdfScreen> createState() => _PhotosToPdfScreenState();
}

class _PhotosToPdfScreenState extends ConsumerState<PhotosToPdfScreen> {
  late final SettingsStore _settings;
  late PageSize _size;
  late PhotoQuality _quality;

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
  void dispose() {
    // The PDF has what it needs; the copies only take up space.
    for (final path in widget.photos) {
      File(path).delete().ignore();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final count = widget.photos.length;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.newPdfTitle)),
      body: LayoutBuilder(
        builder: (context, constraints) => CustomScrollView(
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
                    child: Text(
                      l10n.newPdfPageCount(count),
                      style: Theme.of(context).textTheme.titleSmall,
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
                itemBuilder: (context, index) => _PageTile(
                  path: widget.photos[index],
                  size: _size,
                  page: index + 1,
                  pageCount: count,
                ),
              ),
            ),
          ],
        ),
      ),
      // Padding, not ReadableWidth: its Center would fill the whole height.
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: readableInsets(context, const EdgeInsets.all(Tokens.space4)),
          child: FilledButton.icon(
            onPressed: _create,
            icon: const Icon(Icons.picture_as_pdf_outlined),
            label: Text(l10n.newPdfCreate),
          ),
        ),
      ),
    );
  }

  Future<void> _create() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final total = widget.photos.length;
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
            widget.photos,
            size: _size,
            quality: _quality,
            name: photosPdfName(DateTime.now()),
            onProgress: (n) => done.value = n,
          );
    } on PhotoUnreadable catch (e, stack) {
      ref.read(loggerProvider).error(e, stack, context: 'photos to pdf');
      failure = l10n.newPdfPhotoUnreadable(e.index + 1);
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
class _PageTile extends StatelessWidget {
  const _PageTile({
    required this.path,
    required this.size,
    required this.page,
    required this.pageCount,
  });

  final String path;
  final PageSize size;
  final int page;
  final int pageCount;

  @override
  Widget build(BuildContext context) {
    final labels = Theme.of(context).textTheme.labelMedium!
        .copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
    // One TalkBack stop per page: "Page 3 of 5".
    return MergeSemantics(
      child: Column(
        children: [
          Expanded(
            child: PagePreview(path: path, size: size),
          ),
          const SizedBox(height: Tokens.space1),
          Text(
            '$page',
            semanticsLabel: AppLocalizations.of(context)
                .pageOfCount(page, pageCount),
            style: labels,
          ),
        ],
      ),
    );
  }
}

/// The page a photo will make: white paper of [size], turned to suit the
/// photo, with the photo where [layoutPage] puts it.
class PagePreview extends StatefulWidget {
  const PagePreview({super.key, required this.path, required this.size});

  final String path;
  final PageSize size;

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
    final layout = image == null
        ? null
        : layoutPage(
            Size(image.width.toDouble(), image.height.toDouble()),
            widget.size,
          );
    // Until the photo has loaded, a blank portrait page.
    final page = layout?.page ?? (widget.size.paper ?? PageSize.a4.paper!);
    return Center(
      child: AspectRatio(
        aspectRatio: page.width / page.height,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: Colors.white,
            boxShadow: [?decor.pageShadow],
            border: Border.all(color: decor.thumbnailBorder, width: 0.5),
          ),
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
                    child: RawImage(image: image, fit: BoxFit.fill),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
