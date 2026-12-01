import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../core/storage/tables.dart';
import '../../l10n/app_localizations.dart';
import '../opening/open_document.dart';
import '../outline/outline_sheet.dart';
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

  /// The pages as stored in the file. View rotation always starts from
  /// these, so rotating four times returns exactly to them.
  late final List<PdfPage> _originalPages = List.of(
    widget.document.pdf.document.pages,
  );

  /// Loaded the first time the contents are opened.
  Future<List<PdfOutlineNode>>? _outline;

  ReaderController get _reader =>
      ref.read(readerProvider(widget.document).notifier);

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

  /// Remembers the current place for Back, then runs [go].
  Future<void> _jump(Future<void> Function(PdfViewerController c) go) async {
    final controller = _viewerController.value;
    if (controller == null || !controller.isReady) return;
    final state = ref.read(readerProvider(widget.document));
    _reader.recordJump(
      ReaderJump(
        pageNumber: state.pageNumber,
        viewMatrix: controller.value.clone(),
        layout: state.layout,
      ),
    );
    await go(controller);
  }

  /// Back after a jump: return to exactly where the reader was, or to that
  /// page if the layout has changed since (mode, fit or rotation).
  Future<void> _goBack() async {
    final jump = _reader.popJump();
    final controller = _viewerController.value;
    if (jump == null || controller == null) return;
    if (jump.layout == ref.read(readerProvider(widget.document)).layout) {
      await controller.goTo(jump.viewMatrix);
    } else {
      await controller.goToPage(pageNumber: jump.pageNumber);
    }
  }

  Future<void> _goToPage() async {
    final page = await showGoToPageDialog(
      context,
      pageCount: widget.document.pdf.pageCount,
    );
    if (page != null) await _jump((c) => c.goToPage(pageNumber: page));
  }

  Future<void> _showContents() async {
    _outline ??= widget.document.pdf.document.loadOutline();
    final node = await showOutlineSheet(context, outline: _outline!);
    final dest = node?.dest;
    if (dest != null) await _jump((c) => c.goToDest(dest));
  }

  void _onLinkTap(PdfLink link) {
    final dest = link.dest;
    final url = link.url;
    if (dest != null) {
      _jump((c) => c.goToDest(dest));
    } else if (url != null) {
      _openWebLink(url);
    }
  }

  /// Web links leave the app, so ask first (PLAN.md, Phase 3).
  Future<void> _openWebLink(Uri url) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    void cannotOpen() =>
        messenger.showSnackBar(SnackBar(content: Text(l10n.linkCannotOpen)));

    if (!isOpenableLink(url)) return cannotOpen();
    final open = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.openLinkTitle),
        content: Text(l10n.openLinkBody(url.toString())),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.openLinkOpen),
          ),
        ],
      ),
    );
    if (open != true) return;
    try {
      if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
        cannotOpen();
      }
    } on PlatformException {
      cannotOpen();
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
    // View-only rotation: swap in rotated copies of the original pages.
    // Nothing is written to the file.
    ref.listen(
      readerProvider(widget.document).select((s) => s.rotationTurns),
      (_, turns) => widget.document.pdf.document.pages = [
        for (final page in _originalPages)
          page.rotatedBy(PdfPageRotation.values[turns]),
      ],
    );
    return _BackStepsThroughJumps(
      document: widget.document,
      onBack: _goBack,
      child: Scaffold(
        body: Stack(
          children: [
            Positioned.fill(
              child: _Viewer(
                document: widget.document,
                documentRef: _documentRef,
                controllerSlot: _viewerController,
                onLinkTap: _onLinkTap,
              ),
            ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: _TopBar(
                document: widget.document,
                onGoToPage: _goToPage,
                onShowContents: _showContents,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// While there are jumps to undo, Back returns to where the reader was
/// before the last one, instead of leaving the reader.
class _BackStepsThroughJumps extends ConsumerWidget {
  const _BackStepsThroughJumps({
    required this.document,
    required this.onBack,
    required this.child,
  });

  final OpenedDocument document;
  final VoidCallback onBack;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final depth = ref.watch(
      readerProvider(document).select((s) => s.historyDepth),
    );
    // [child] is the same widget each time, so this rebuild doesn't reach
    // the PdfViewer inside it.
    return PopScope(
      canPop: depth == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) onBack();
      },
      child: child,
    );
  }
}

/// The `PdfViewer`. Rebuilt only when the mode, fit or rotation changes.
class _Viewer extends ConsumerWidget {
  const _Viewer({
    required this.document,
    required this.documentRef,
    required this.controllerSlot,
    required this.onLinkTap,
  });

  final OpenedDocument document;
  final PdfDocumentRef documentRef;
  final ValueNotifier<PdfViewerController?> controllerSlot;
  final ValueChanged<PdfLink> onLinkTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = readerProvider(document);
    final mode = ref.watch(provider.select((s) => s.mode));
    final fit = ref.watch(provider.select((s) => s.effectiveFit));
    // Rotation changes the pages' shape; a fresh viewer fits them anew
    // (the old one would keep its zoom and cut the page off).
    final turns = ref.watch(provider.select((s) => s.rotationTurns));
    return _ViewerInstance(
      // A new key makes a new viewer with its own controller. pdfrx detaches
      // a controller when its old viewer is disposed, so one controller
      // can't be handed from viewer to viewer.
      key: ValueKey((mode, fit, turns)),
      document: document,
      documentRef: documentRef,
      controllerSlot: controllerSlot,
      onLinkTap: onLinkTap,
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
    required this.onLinkTap,
    required this.mode,
    required this.fit,
    required this.initialPage,
  });

  final OpenedDocument document;
  final PdfDocumentRef documentRef;
  final ValueNotifier<PdfViewerController?> controllerSlot;
  final ValueChanged<PdfLink> onLinkTap;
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
    final topBar =
        view.viewPadding.top / view.devicePixelRatio + kToolbarHeight;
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
        linkHandlerParams: PdfLinkHandlerParams(onLinkTap: widget.onLinkTap),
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
  const _TopBar({
    required this.document,
    required this.onGoToPage,
    required this.onShowContents,
  });

  final OpenedDocument document;
  final VoidCallback onGoToPage;
  final VoidCallback onShowContents;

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
            IconButton(
              icon: const Icon(Icons.toc),
              tooltip: AppLocalizations.of(context).contentsTooltip,
              onPressed: onShowContents,
            ),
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
        const PopupMenuDivider(),
        PopupMenuItem(
          value: controller.rotateClockwise,
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.rotate_right),
            title: Text(l10n.rotateView),
          ),
        ),
      ],
    );
  }
}
