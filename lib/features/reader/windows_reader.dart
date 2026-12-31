import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../core/storage/settings_store.dart';
import '../annotations/annotation_history.dart';
import '../annotations/annotation_list.dart';
import '../annotations/annotations_panel.dart' show AnnotationExportFormat;
import '../opening/open_document.dart';
import 'reader_controller.dart';
import 'windows_panels.dart';
import 'windows_toolbar.dart';

/// The Windows reader round its pages: the toolbar over them, a list on the
/// left (contents, bookmarks, small pages, or Find) and the annotations on
/// the right. In a narrower window only one of the two stands beside the
/// pages, and in a very narrow one it lies over them until something in it
/// is chosen.
class WindowsReader extends ConsumerStatefulWidget {
  const WindowsReader({
    super.key,
    required this.document,
    required this.history,
    required this.actions,
    required this.zoom,
    required this.fitsWidth,
    required this.loadOutline,
    required this.openedSections,
    required this.onDest,
    required this.onPage,
    required this.findPanel,
    required this.onAnnotation,
    required this.onExport,
    required this.pages,
  });

  final OpenedDocument document;
  final AnnotationHistory history;
  final WindowsReaderActions actions;

  /// See [WindowsToolbar].
  final ValueListenable<int?> zoom;
  final ValueListenable<bool> fitsWidth;

  /// Called the first time the contents are needed.
  final Future<List<PdfOutlineNode>> Function() loadOutline;
  final Set<PdfOutlineNode> openedSections;
  final ValueChanged<PdfDest> onDest;
  final ValueChanged<int> onPage;

  /// In the list's place while searching.
  final Widget findPanel;
  final ValueChanged<AnnotationEntry> onAnnotation;
  final void Function(AnnotationExportFormat, List<AnnotationEntry>) onExport;

  /// The viewer and what lies on it. The same widget at every build here, so
  /// opening a list doesn't rebuild the `PdfViewer`.
  final Widget pages;

  static const sideWidth = 288.0;
  static const annotationsWidth = 276.0;

  /// From this width both lists fit beside the pages, and from this one, one
  /// of them.
  static const bothFrom = 1044.0;
  static const oneFrom = 800.0;

  @override
  ConsumerState<WindowsReader> createState() => _WindowsReaderState();
}

class _WindowsReaderState extends ConsumerState<WindowsReader> {
  late final SettingsStore _settings = ref.read(settingsStoreProvider);

  /// The list on the left, kept for the next PDF; null while it's closed.
  late WindowsSide? _side = switch (_settings.readerSide) {
    null => WindowsSide.contents,
    final name => WindowsSide.values.asNameMap()[name],
  };

  /// The one it had when it was closed.
  late WindowsSide _lastSide = _side ?? WindowsSide.contents;

  /// Whether a list was chosen here, rather than taken from last time.
  bool _chosen = false;
  late bool _annotations = _settings.readerAnnotations;

  /// In a very narrow window, what's open over the pages.
  bool _sideOver = false;
  bool _annotationsOver = false;

  List<PdfOutlineNode>? _outline;
  bool _outlineAsked = false;

  void _loadOutline() {
    if (_outlineAsked) return;
    _outlineAsked = true;
    widget
        .loadOutline()
        .then((nodes) => nodes, onError: (_) => <PdfOutlineNode>[])
        .then((nodes) {
          if (mounted) setState(() => _outline = nodes);
        });
  }

  void _setSide(WindowsSide? side) {
    setState(() {
      _side = side;
      if (side != null) {
        _lastSide = side;
        _chosen = true;
      }
    });
    _settings.setReaderSide(side?.name ?? '');
  }

  void _setAnnotations(bool open) {
    setState(() => _annotations = open);
    _settings.setReaderAnnotations(open);
  }

  @override
  Widget build(BuildContext context) {
    final searching = ref.watch(
      readerProvider(widget.document).select((s) => s.searchOpen),
    );
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final wider = scale.clamp(1.0, 1.35);
    return LayoutBuilder(
      builder: (context, constraints) {
        final room = constraints.maxWidth / wider;
        final over = room < WindowsReader.oneFrom;
        final both = room >= WindowsReader.bothFrom;
        final side = over ? _sideOver : _side != null;
        final left = searching || side;
        final right = over
            ? _annotationsOver && !searching
            : _annotations && (both || !left);
        if (left && !searching) _loadOutline();

        void toggleSide() {
          final open = searching || !side;
          if (searching) widget.actions.onFind();
          if (over) {
            setState(() {
              _sideOver = open;
              _annotationsOver = false;
            });
          } else {
            _setSide(open ? _lastSide : null);
          }
        }

        void toggleAnnotations() {
          final open = !right;
          // Only one of the two fits: this one.
          if (open && !both && searching) widget.actions.onFind();
          if (over) {
            setState(() {
              _annotationsOver = open;
              _sideOver = false;
            });
          } else {
            if (open && !both && _side != null) _setSide(null);
            _setAnnotations(open);
          }
        }

        final sidePanel = left
            ? searching
                  ? widget.findPanel
                  : WindowsSidePanel(
                      document: widget.document,
                      side: _shownSide,
                      onSide: _setSide,
                      outline: _outline,
                      opened: widget.openedSections,
                      onDest: (dest) {
                        setState(() => _sideOver = false);
                        widget.onDest(dest);
                      },
                      onPage: (page) {
                        setState(() => _sideOver = false);
                        widget.onPage(page);
                      },
                    )
            : null;
        final annotations = right
            ? WindowsAnnotations(
                document: widget.document,
                onSelect: (entry) {
                  setState(() => _annotationsOver = false);
                  widget.onAnnotation(entry);
                },
                onExport: widget.onExport,
              )
            : null;
        double wide(double width) =>
            math.min(width * wider, math.max(0, constraints.maxWidth - 16));

        return Column(
          children: [
            WindowsToolbar(
              document: widget.document,
              history: widget.history,
              actions: widget.actions,
              zoom: widget.zoom,
              fitsWidth: widget.fitsWidth,
              sideOpen: side && !searching,
              onToggleSide: toggleSide,
              annotationsOpen: right,
              onToggleAnnotations: toggleAnnotations,
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (sidePanel != null && !over)
                      Container(
                        key: const ValueKey('side'),
                        width: wide(WindowsReader.sideWidth),
                        padding: const EdgeInsetsDirectional.only(end: 8),
                        // Tab goes through one part after another, not from
                        // side to side.
                        child: FocusTraversalGroup(child: sidePanel),
                      ),
                    Expanded(
                      // Keeps the viewer while the lists come and go.
                      key: const ValueKey('pages'),
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: FocusTraversalGroup(child: widget.pages),
                            ),
                          ),
                          if (sidePanel != null && over)
                            _Over(
                              start: true,
                              width: wide(WindowsReader.sideWidth),
                              child: sidePanel,
                            ),
                          if (annotations != null && over)
                            _Over(
                              start: false,
                              width: wide(WindowsReader.annotationsWidth),
                              child: annotations,
                            ),
                        ],
                      ),
                    ),
                    if (annotations != null && !over)
                      Container(
                        key: const ValueKey('annotations'),
                        width: wide(WindowsReader.annotationsWidth),
                        padding: const EdgeInsetsDirectional.only(start: 8),
                        child: FocusTraversalGroup(child: annotations),
                      ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  /// The contents, unless the PDF has none and nobody asked for them: then
  /// its pages.
  WindowsSide get _shownSide {
    final side = _side ?? _lastSide;
    final none = _outline?.isEmpty ?? false;
    return side == WindowsSide.contents && none && !_chosen
        ? WindowsSide.pages
        : side;
  }
}

/// A list lying over the pages, at the start or the end.
class _Over extends StatelessWidget {
  const _Over({required this.start, required this.width, required this.child});

  final bool start;
  final double width;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return PositionedDirectional(
      start: start ? 0 : null,
      end: start ? null : 0,
      top: 0,
      bottom: 0,
      width: width,
      child: Material(
        color: scheme.surface,
        elevation: 6,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: scheme.outlineVariant),
          borderRadius: BorderRadius.circular(8),
        ),
        clipBehavior: Clip.antiAlias,
        child: Padding(padding: const EdgeInsets.all(8), child: child),
      ),
    );
  }
}
