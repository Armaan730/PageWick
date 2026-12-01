import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../core/storage/tables.dart';
import '../../l10n/app_localizations.dart';
import '../opening/open_document.dart';
import '../settings/keep_screen_on_provider.dart';
import 'go_to_page_dialog.dart';
import 'reader_controller.dart';

/// The reader. Its parts are separate widgets so that a page change only
/// rebuilds the page counter, never the `PdfViewer` (PLAN.md, rule 5).
class ReaderScreen extends ConsumerStatefulWidget {
  const ReaderScreen({super.key, required this.document});

  final OpenedDocument document;

  @override
  ConsumerState<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends ConsumerState<ReaderScreen> {
  // The document was opened by the pipeline; this screen owns it from now on
  // and disposes it, so the ref must not dispose it too.
  late final _documentRef = PdfDocumentRefDirect(
    widget.document.pdf.document,
    autoDispose: false,
  );

  /// The controller of the viewer currently on screen. A new viewer (and
  /// controller) is made when the mode or fit changes; see [_Viewer].
  final _viewerController = ValueNotifier<PdfViewerController?>(null);

  @override
  void initState() {
    super.initState();
    if (ref.read(keepScreenOnProvider)) WakelockPlus.enable();
  }

  @override
  void dispose() {
    WakelockPlus.disable();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    _viewerController.dispose();
    widget.document.pdf.document.dispose();
    super.dispose();
  }

  Future<void> _goToPage() async {
    final page = await showGoToPageDialog(
      context,
      pageCount: widget.document.pdf.pageCount,
    );
    if (page != null) {
      await _viewerController.value?.goToPage(pageNumber: page);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Full screen while the bars are hidden. `listen` reacts without
    // rebuilding this widget.
    ref.listen(
      readerProvider(widget.document).select((s) => s.barsVisible),
      (_, visible) => SystemChrome.setEnabledSystemUIMode(
        visible ? SystemUiMode.edgeToEdge : SystemUiMode.immersiveSticky,
      ),
    );
    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(
            child: _Viewer(
              document: widget.document,
              documentRef: _documentRef,
              controllerSlot: _viewerController,
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: _TopBar(document: widget.document, onGoToPage: _goToPage),
          ),
        ],
      ),
    );
  }
}

/// The `PdfViewer`. Rebuilt only when the mode or fit changes.
class _Viewer extends ConsumerWidget {
  const _Viewer({
    required this.document,
    required this.documentRef,
    required this.controllerSlot,
  });

  final OpenedDocument document;
  final PdfDocumentRef documentRef;
  final ValueNotifier<PdfViewerController?> controllerSlot;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = readerProvider(document);
    final mode = ref.watch(provider.select((s) => s.mode));
    final fit = ref.watch(provider.select((s) => s.effectiveFit));
    return _ViewerInstance(
      // A new key makes a new viewer with its own controller. pdfrx detaches
      // a controller when its old viewer is disposed, so one controller
      // can't be handed from viewer to viewer.
      key: ValueKey((mode, fit)),
      document: document,
      documentRef: documentRef,
      controllerSlot: controllerSlot,
      mode: mode,
      fit: fit,
      initialPage: ref.read(provider).pageNumber,
    );
  }
}

class _ViewerInstance extends ConsumerStatefulWidget {
  const _ViewerInstance({
    super.key,
    required this.document,
    required this.documentRef,
    required this.controllerSlot,
    required this.mode,
    required this.fit,
    required this.initialPage,
  });

  final OpenedDocument document;
  final PdfDocumentRef documentRef;
  final ValueNotifier<PdfViewerController?> controllerSlot;
  final ScrollMode mode;
  final ReaderFit fit;
  final int initialPage;

  @override
  ConsumerState<_ViewerInstance> createState() => _ViewerInstanceState();
}

class _ViewerInstanceState extends ConsumerState<_ViewerInstance> {
  final _controller = PdfViewerController();

  @override
  void initState() {
    super.initState();
    widget.controllerSlot.value = _controller;
  }

  bool _onTap(
    BuildContext context,
    PdfViewerController controller,
    PdfViewerGeneralTapHandlerDetails details,
  ) {
    switch (details.type) {
      case PdfViewerGeneralTapType.tap:
        // Links are handled before this is called, so a tap on a link
        // never toggles the bars.
        ref.read(readerProvider(widget.document).notifier).toggleBars();
        return true;
      case PdfViewerGeneralTapType.doubleTap:
        // coverScale is the "home" zoom of the current fit.
        final home = controller.coverScale;
        final zoomedIn = controller.currentZoom > home * 1.1;
        controller.zoomOnLocalPosition(
          localPosition: details.localPosition,
          newZoom: zoomedIn ? home : home * 2.5,
        );
        return true;
      default:
        return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final paged = widget.mode == ScrollMode.paged;
    // Room for the top bar above the first page, so it doesn't cover the
    // page's top. Read from the window, not MediaQuery: MediaQuery's padding
    // changes when the bars hide, and every PdfViewer rebuild relays out.
    final view = View.of(context);
    final topBar = view.viewPadding.top / view.devicePixelRatio + kToolbarHeight;
    return PdfViewer(
      widget.documentRef,
      controller: _controller,
      initialPageNumber: widget.initialPage,
      params: PdfViewerParams(
        boundaryMargin: paged ? null : EdgeInsets.only(top: topBar),
        layoutStrategy: SequentialPagesLayout(
          scrollDirection: paged ? Axis.horizontal : Axis.vertical,
          fitMode: widget.fit == ReaderFit.width
              ? PdfFitMode.fill
              : PdfFitMode.fit,
        ),
        paging: paged ? const PdfPaging() : null,
        onPageChanged: (page) {
          if (page != null) {
            ref.read(readerProvider(widget.document).notifier).setPage(page);
          }
        },
        onGeneralTap: _onTap,
        viewerOverlayBuilder: (context, size, handleLinkTap) => [
          PdfViewerScrollThumb(
            controller: _controller,
            orientation: paged
                ? ScrollbarOrientation.bottom
                : ScrollbarOrientation.right,
          ),
        ],
      ),
    );
  }
}

/// File name, page counter and view options. Slides away in full screen.
class _TopBar extends ConsumerWidget {
  const _TopBar({required this.document, required this.onGoToPage});

  final OpenedDocument document;
  final VoidCallback onGoToPage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = readerProvider(document);
    final visible = ref.watch(provider.select((s) => s.barsVisible));
    return IgnorePointer(
      ignoring: !visible,
      child: AnimatedSlide(
        offset: visible ? Offset.zero : const Offset(0, -1),
        duration: const Duration(milliseconds: 200),
        child: AppBar(
          title: Text(document.displayName, overflow: TextOverflow.ellipsis),
          actions: [
            _PageIndicator(document: document, onTap: onGoToPage),
            _ViewOptionsButton(document: document),
          ],
        ),
      ),
    );
  }
}

/// "12 / 240". The only widget that rebuilds on every page change.
class _PageIndicator extends ConsumerWidget {
  const _PageIndicator({required this.document, required this.onTap});

  final OpenedDocument document;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final page = ref.watch(
      readerProvider(document).select((s) => s.pageNumber),
    );
    return Tooltip(
      message: l10n.goToPageTitle,
      child: TextButton(
        onPressed: onTap,
        child: Text(l10n.pageIndicator(page, document.pdf.pageCount)),
      ),
    );
  }
}

class _ViewOptionsButton extends ConsumerWidget {
  const _ViewOptionsButton({required this.document});

  final OpenedDocument document;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final provider = readerProvider(document);
    final state = ref.watch(provider);
    final controller = ref.read(provider.notifier);
    final continuous = state.mode == ScrollMode.continuous;
    return PopupMenuButton<VoidCallback>(
      icon: const Icon(Icons.tune),
      tooltip: l10n.viewOptionsTooltip,
      onSelected: (action) => action(),
      itemBuilder: (_) => [
        CheckedPopupMenuItem(
          value: () => controller.setMode(ScrollMode.continuous),
          checked: continuous,
          child: Text(l10n.modeContinuous),
        ),
        CheckedPopupMenuItem(
          value: () => controller.setMode(ScrollMode.paged),
          checked: !continuous,
          child: Text(l10n.modePaged),
        ),
        const PopupMenuDivider(),
        CheckedPopupMenuItem(
          value: () => controller.setFit(ReaderFit.width),
          checked: state.effectiveFit == ReaderFit.width,
          // One-page mode always shows the whole page.
          enabled: continuous,
          child: Text(l10n.fitWidth),
        ),
        CheckedPopupMenuItem(
          value: () => controller.setFit(ReaderFit.page),
          checked: state.effectiveFit == ReaderFit.page,
          enabled: continuous,
          child: Text(l10n.fitPage),
        ),
      ],
    );
  }
}
