import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/parts/pop.dart';
import '../../app/parts/windows_parts.dart';
import '../../app/theme/page_colour.dart';
import '../../app/windows_icons.dart';
import '../../core/storage/database.dart';
import '../../l10n/app_localizations.dart';
import '../annotations/annotation_history.dart';
import '../annotations/annotation_list.dart';
import '../annotations/annotations_repository.dart';
import '../annotations/mark_colours.dart';
import '../annotations/pen.dart';
import '../annotations/text_marks.dart';
import '../bookmarks/bookmarks_controller.dart';
import '../forms/form_filling.dart';
import '../opening/open_document.dart';
import '../settings/reading_defaults_provider.dart';
import '../sign/signature.dart';
import '../sign/signing.dart';
import '../sign/stamps.dart';
import 'page_colour_sheet.dart' show pageColourName;
import 'reader_controller.dart';
import 'reader_menu.dart';
import 'windows_menu.dart';

/// What the toolbar's buttons do. The reader screen does the work.
class WindowsReaderActions {
  const WindowsReaderActions({
    required this.onBack,
    required this.onGoToPage,
    required this.onZoom,
    required this.onFit,
    required this.onHighlight,
    required this.onNote,
    required this.onDraw,
    required this.onFind,
    required this.onCancelEdit,
    required this.onDone,
    required this.onColour,
    required this.onComment,
    required this.onDelete,
    required this.onAddSignature,
    required this.onAddDate,
    required this.onStopSigning,
    required this.onSaveSigned,
    required this.onStopForm,
    required this.onSaveForm,
    required this.menu,
  });

  /// Leaves the reader.
  final VoidCallback onBack;
  final ValueChanged<int> onGoToPage;
  final void Function({required bool up}) onZoom;

  /// Fits the pages to the window's width, or whole when they already are.
  final VoidCallback onFit;

  /// Highlights the selected text, or else turns Highlight on or off.
  final VoidCallback onHighlight;
  final VoidCallback onNote;
  final VoidCallback onDraw;

  /// Opens or closes Find.
  final VoidCallback onFind;

  /// Stops drawing or lets go of a mark, without or with what was changed.
  final VoidCallback onCancelEdit;
  final VoidCallback onDone;

  /// For the selected mark.
  final void Function(Annotation row, Color colour) onColour;
  final ValueChanged<Annotation> onComment;
  final ValueChanged<Annotation> onDelete;
  final ValueChanged<SignatureKind> onAddSignature;
  final VoidCallback onAddDate;
  final VoidCallback onStopSigning;
  final VoidCallback onSaveSigned;
  final VoidCallback onStopForm;
  final VoidCallback onSaveForm;

  /// The ⋯ menu's.
  final ReaderMenuActions menu;
}

/// The Windows reader's toolbar: Back, the PDF's name, the page and the zoom
/// on the left, the tools for marking in the middle, and what's looked up on
/// the right. While drawing, changing a mark, signing or filling in a form,
/// the middle has the tools for that, with Done or Save.
class WindowsToolbar extends ConsumerWidget {
  const WindowsToolbar({
    super.key,
    required this.document,
    required this.history,
    required this.actions,
    required this.zoom,
    required this.fitsWidth,
    required this.sideOpen,
    required this.onToggleSide,
    required this.annotationsOpen,
    required this.onToggleAnnotations,
  });

  final OpenedDocument document;
  final AnnotationHistory history;
  final WindowsReaderActions actions;

  /// In percent of the pages' size on paper; null until they're shown.
  final ValueListenable<int?> zoom;

  /// Whether the pages are as wide as the window.
  final ValueListenable<bool> fitsWidth;
  final bool sideOpen;
  final VoidCallback onToggleSide;
  final bool annotationsOpen;
  final VoidCallback onToggleAnnotations;

  static const height = 48.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final reader = readerProvider(document);
    final (searching, drawing, selected) = ref.watch(
      reader.select((s) => (s.searchOpen, s.drawing, s.selected)),
    );
    final (signing, typing) = ref.watch(
      signingProvider(document).select((s) => (s.active, s.typing)),
    );
    final filling = ref.watch(
      formFillingProvider(document).select((s) => s.active),
    );
    final scale = math.max(
      1.0,
      MediaQuery.textScalerOf(context).scale(14) / 14,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        // Names go first when there's little room, then the zoom.
        final room = constraints.maxWidth / scale;
        final named = room >= 1000;
        final reading = !drawing && selected == null && !signing && !filling;
        // The tools for one thing take more room.
        final zooming = room >= (reading ? 760 : 960);
        final Widget middle;
        if (filling) {
          middle = _FormTools(document: document, actions: actions);
        } else if (signing) {
          middle = typing
              ? _TypingTools(document: document, actions: actions)
              : _SignTools(document: document, actions: actions, named: named);
        } else if (drawing) {
          middle = _DrawingTools(
            history: history,
            actions: actions,
            named: named,
          );
        } else if (selected != null) {
          middle = _MarkTools(
            document: document,
            id: selected,
            actions: actions,
            named: named,
          );
        } else {
          middle = _ReadingTools(
            document: document,
            actions: actions,
            named: named,
          );
        }
        final bar = SizedBox(
          height: height * math.min(scale, 1.4),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: _ThreeParts(
              start: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 2,
                children: [
                  if (reading) ...[
                    IconButton(
                      icon: const Icon(WindowsIcons.back),
                      tooltip: MaterialLocalizations.of(context)
                          .backButtonTooltip,
                      onPressed: actions.onBack,
                    ),
                    if (room >= 860)
                      Flexible(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 260),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            child: Text(
                              _withoutPdf(document.displayName),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                  IconButton(
                    isSelected: sideOpen,
                    icon: const Icon(WindowsIcons.sidePanel),
                    tooltip: l10n.readerSidePanel,
                    onPressed: onToggleSide,
                  ),
                  if (reading || zooming) const _Line(),
                  if (reading)
                    _PageBox(document: document, onGo: actions.onGoToPage),
                  if (zooming)
                    _Zoom(zoom: zoom, fitsWidth: fitsWidth, actions: actions),
                ],
              ),
              middle: middle,
              end: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 2,
                children: [
                  if (reading) ...[
                    IconButton(
                      isSelected: searching,
                      icon: const Icon(WindowsIcons.search),
                      tooltip: l10n.readerFind,
                      onPressed: actions.onFind,
                    ),
                    _BookmarkButton(document: document),
                  ],
                  const _PageColourButton(),
                  IconButton(
                    isSelected: annotationsOpen,
                    icon: const Icon(WindowsIcons.comment),
                    tooltip: l10n.annotationsTitle,
                    onPressed: onToggleAnnotations,
                  ),
                  if (reading)
                    WindowsReaderMenu(
                      document: document,
                      history: history,
                      actions: actions.menu,
                    ),
                ],
              ),
            ),
          ),
        );
        // A window smaller than all of that can scroll to it.
        final least = (reading ? 640.0 : 760.0) * scale;
        return Semantics(
          container: true,
          explicitChildNodes: true,
          label: l10n.readerToolsLabel,
          child: constraints.maxWidth >= least
              ? bar
              : SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: SizedBox(width: least, child: bar),
                ),
        );
      },
    );
  }

  static String _withoutPdf(String name) => name.toLowerCase().endsWith('.pdf')
      ? name.substring(0, name.length - 4)
      : name;
}

/// [middle] in the middle of the bar if the others leave it room there, and
/// otherwise right before [end]. [start] gets what the others leave.
class _ThreeParts extends StatelessWidget {
  const _ThreeParts({
    required this.start,
    required this.middle,
    required this.end,
  });

  final Widget start;
  final Widget middle;
  final Widget end;

  @override
  Widget build(BuildContext context) => CustomMultiChildLayout(
    delegate: _ThreePartsLayout(),
    children: [
      LayoutId(id: 0, child: start),
      LayoutId(id: 1, child: middle),
      LayoutId(id: 2, child: end),
    ],
  );
}

class _ThreePartsLayout extends MultiChildLayoutDelegate {
  static const _gap = 8.0;

  @override
  void performLayout(Size size) {
    final loose = BoxConstraints.loose(size);
    final end = layoutChild(2, loose);
    final middle = layoutChild(1, loose);
    final start = layoutChild(
      0,
      loose.copyWith(
        maxWidth: math.max(0, size.width - end.width - middle.width - 2 * _gap),
      ),
    );
    void place(int id, Size child, double x) =>
        positionChild(id, Offset(x, (size.height - child.height) / 2));
    place(0, start, 0);
    place(2, end, size.width - end.width);
    final last = size.width - end.width - _gap - middle.width;
    final centred = (size.width - middle.width) / 2;
    place(1, middle, math.min(last, math.max(centred, start.width + _gap)));
  }

  @override
  bool shouldRelayout(_ThreePartsLayout old) => false;
}

/// Between groups of buttons.
class _Line extends StatelessWidget {
  const _Line();

  @override
  Widget build(BuildContext context) => Container(
    width: 1,
    height: 20,
    margin: const EdgeInsets.symmetric(horizontal: 6),
    color: Theme.of(context).colorScheme.outlineVariant,
  );
}

/// A tool with its name beside it, or only its icon when it isn't [named].
class _Tool extends StatelessWidget {
  const _Tool({
    required this.icon,
    required this.name,
    this.named = true,
    this.on,
    required this.onPressed,
  });

  final IconData icon;
  final String name;
  final bool named;

  /// Null for something that isn't turned on and off.
  final bool? on;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    if (!named) {
      return IconButton(
        isSelected: on,
        icon: Icon(icon),
        tooltip: name,
        onPressed: onPressed,
      );
    }
    final scheme = Theme.of(context).colorScheme;
    return MergeSemantics(
      child: Semantics(
        selected: on,
        child: TextButton.icon(
          style: TextButton.styleFrom(
            minimumSize: const Size(0, 36),
            padding: const EdgeInsets.symmetric(horizontal: 10),
            iconSize: 20,
            foregroundColor: scheme.onSurface,
            iconColor: scheme.onSurface,
            backgroundColor: on ?? false ? scheme.primaryContainer : null,
          ),
          icon: Icon(icon),
          label: Text(name),
          onPressed: onPressed,
        ),
      ),
    );
  }
}

/// The number of the page being read, which can be typed over, and how many
/// there are.
class _PageBox extends ConsumerStatefulWidget {
  const _PageBox({required this.document, required this.onGo});

  final OpenedDocument document;
  final ValueChanged<int> onGo;

  @override
  ConsumerState<_PageBox> createState() => _PageBoxState();
}

class _PageBoxState extends ConsumerState<_PageBox> {
  final _text = TextEditingController();
  final _focus = FocusNode();

  int get _page => ref.read(readerProvider(widget.document)).pageNumber;

  @override
  void initState() {
    super.initState();
    _text.text = '$_page';
    _focus.addListener(() {
      if (_focus.hasFocus) {
        _text.selection = TextSelection(
          baseOffset: 0,
          extentOffset: _text.text.length,
        );
      } else {
        // What was typed but not gone to.
        _text.text = '$_page';
      }
    });
  }

  @override
  void dispose() {
    _focus.dispose();
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final count = widget.document.pdf.pageCount;
    ref.listen(readerProvider(widget.document).select((s) => s.pageNumber), (
      _,
      page,
    ) {
      if (!_focus.hasFocus) _text.text = '$page';
    });
    final digits = '$count'.length;
    final scale = MediaQuery.textScalerOf(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: math.max(44, scale.scale(9) * digits + 20),
          child: Semantics(
            label: l10n.readerPageField,
            child: TextField(
              controller: _text,
              focusNode: _focus,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 14, height: 20 / 14),
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(digits),
              ],
              decoration: windowsTextBox(context).copyWith(
                contentPadding: const EdgeInsets.symmetric(vertical: 7),
              ),
              onSubmitted: (text) {
                final page = parsePageNumber(text, count);
                // A number there's no page for goes back to the page's own.
                _focus.unfocus();
                if (page != null) widget.onGo(page);
              },
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          l10n.readerPagesOf(count),
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(width: 6),
      ],
    );
  }
}

class _Zoom extends StatelessWidget {
  const _Zoom({
    required this.zoom,
    required this.fitsWidth,
    required this.actions,
  });

  final ValueListenable<int?> zoom;
  final ValueListenable<bool> fitsWidth;
  final WindowsReaderActions actions;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          icon: const Icon(WindowsIcons.subtract),
          tooltip: l10n.readerZoomOut,
          onPressed: () => actions.onZoom(up: false),
        ),
        ConstrainedBox(
          constraints: BoxConstraints(
            minWidth: MediaQuery.textScalerOf(context).scale(42),
          ),
          child: ValueListenableBuilder(
            valueListenable: zoom,
            builder: (context, percent, _) => Text(
              percent == null ? '' : l10n.readerZoom(percent),
              textAlign: TextAlign.center,
            ),
          ),
        ),
        IconButton(
          icon: const Icon(WindowsIcons.add),
          tooltip: l10n.readerZoomIn,
          onPressed: () => actions.onZoom(up: true),
        ),
        ValueListenableBuilder(
          valueListenable: fitsWidth,
          builder: (context, fits, _) => IconButton(
            icon: Icon(fits ? WindowsIcons.fitPage : WindowsIcons.fitWidth),
            tooltip: fits ? l10n.menuFitPage : l10n.menuFitWidth,
            onPressed: actions.onFit,
          ),
        ),
      ],
    );
  }
}

/// Highlight, Note, Draw and Sign.
class _ReadingTools extends ConsumerWidget {
  const _ReadingTools({
    required this.document,
    required this.actions,
    required this.named,
  });

  final OpenedDocument document;
  final WindowsReaderActions actions;
  final bool named;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final (marking, placing) = ref.watch(
      readerProvider(document).select((s) => (s.marking, s.placingNote)),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 2,
      children: [
        _Tool(
          icon: WindowsIcons.highlight,
          name: l10n.markHighlight,
          named: named,
          on: marking,
          onPressed: actions.onHighlight,
        ),
        _Tool(
          icon: WindowsIcons.note,
          name: l10n.noteTitle,
          named: named,
          on: placing,
          onPressed: actions.onNote,
        ),
        _Tool(
          icon: WindowsIcons.pen,
          name: l10n.drawStart,
          named: named,
          onPressed: actions.onDraw,
        ),
        _Tool(
          icon: WindowsIcons.sign,
          name: l10n.signMenu,
          named: named,
          onPressed: actions.menu.onSign,
        ),
      ],
    );
  }
}

/// ✕ and the button that keeps what was done.
class _EndTools extends StatelessWidget {
  const _EndTools({
    required this.cancel,
    required this.onCancel,
    required this.done,
    required this.onDone,
  });

  final String cancel;
  final VoidCallback onCancel;
  final String done;
  final VoidCallback? onDone;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      const _Line(),
      IconButton(
        icon: const Icon(WindowsIcons.clear),
        tooltip: cancel,
        onPressed: onCancel,
      ),
      const SizedBox(width: 6),
      FilledButton(onPressed: onDone, child: Text(done)),
    ],
  );
}

/// The pen and the eraser, the pen's colours and widths, Undo and Redo.
class _DrawingTools extends ConsumerWidget {
  const _DrawingTools({
    required this.history,
    required this.actions,
    required this.named,
  });

  final AnnotationHistory history;
  final WindowsReaderActions actions;
  final bool named;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final pen = ref.watch(penProvider);
    final pens = ref.read(penProvider.notifier);
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: l10n.drawToolsLabel,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _Tool(
            icon: WindowsIcons.pen,
            name: l10n.penTool,
            named: named,
            on: pen.tool == PenTool.pen,
            onPressed: () => pens.setTool(PenTool.pen),
          ),
          const SizedBox(width: 2),
          _Tool(
            icon: WindowsIcons.eraser,
            name: l10n.eraserTool,
            named: named,
            on: pen.tool == PenTool.eraser,
            onPressed: () => pens.setTool(PenTool.eraser),
          ),
          const _Line(),
          _Dots(
            colours: lineColours,
            chosen: pen.colour.color,
            label: l10n.penColourLabel,
            onChosen: (colour) => pens.setColour(
              PenColour.values.firstWhere((c) => c.color == colour),
            ),
          ),
          const _Line(),
          for (final width in PenWidth.values)
            IconButton(
              isSelected: width == pen.width,
              tooltip: l10n.penWidthLabel(width.label(l10n)),
              icon: Center(
                child: Container(
                  width: 18,
                  height: switch (width) {
                    PenWidth.fine => 1.5,
                    PenWidth.medium => 3,
                    PenWidth.bold => 6,
                  },
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.onSurface,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
              onPressed: () => pens.setWidth(width),
            ),
          const _Line(),
          ListenableBuilder(
            listenable: history,
            builder: (context, _) => Row(
              children: [
                IconButton(
                  icon: const Icon(WindowsIcons.undo),
                  tooltip: l10n.undo,
                  onPressed: history.canUndo ? actions.menu.onUndo : null,
                ),
                IconButton(
                  icon: const Icon(WindowsIcons.redo),
                  tooltip: l10n.redo,
                  onPressed: history.canRedo ? actions.menu.onRedo : null,
                ),
              ],
            ),
          ),
          _EndTools(
            cancel: l10n.drawCancel,
            onCancel: actions.onCancelEdit,
            done: l10n.selectionDone,
            onDone: actions.onDone,
          ),
        ],
      ),
    );
  }
}

/// Colours in a row; the one in use has a ring round it.
class _Dots extends StatelessWidget {
  const _Dots({
    required this.colours,
    required this.chosen,
    required this.label,
    required this.onChosen,
  });

  final List<NamedColour> colours;
  final Color chosen;

  /// What a screen reader says for a colour's name.
  final String Function(String name) label;
  final ValueChanged<Color> onChosen;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final colour in colours)
          IconButton(
            isSelected: colour.color == chosen,
            tooltip: label(colour.name(l10n)),
            style: IconButton.styleFrom(
              minimumSize: const Size(30, 32),
              padding: const EdgeInsets.all(3),
              backgroundColor: Colors.transparent,
            ),
            icon: Container(
              width: 24,
              height: 24,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: colour.color == chosen
                    ? Border.all(color: scheme.onSurface, width: 1.5)
                    : null,
              ),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: colour.color,
                  shape: BoxShape.circle,
                  // Black ink on a dark bar, yellow on a pale one.
                  border: Border.all(color: scheme.outline),
                ),
              ),
            ),
            onPressed: () => onChosen(colour.color),
          ),
      ],
    );
  }
}

/// What can be done to the mark that was clicked: another colour, a comment
/// (marked text only) or Delete.
class _MarkTools extends ConsumerWidget {
  const _MarkTools({
    required this.document,
    required this.id,
    required this.actions,
    required this.named,
  });

  final OpenedDocument document;
  final int id;
  final WindowsReaderActions actions;
  final bool named;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final row = ref
        .watch(annotationsProvider(document.hash))
        .value
        ?.where((a) => a.id == id)
        .firstOrNull;
    // Deleted (or undone) a moment ago: the reader is about to deselect it.
    if (row == null) return const SizedBox.shrink();
    final listed = coloursFor(row.kind);
    final colours = [
      if (!listed.any((c) => c.color.toARGB32() == row.color))
        NamedColour(Color(row.color), (l) => l.colourOther),
      ...listed,
    ];
    final name = annotationKindName(l10n, row.kind);
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: name,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (named)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: ExcludeSemantics(
                child: Text(
                  name,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ),
          if (colours.length > 1)
            _Dots(
              colours: colours,
              chosen: Color(row.color),
              label: l10n.annotationColour,
              onChosen: (colour) => actions.onColour(row, colour),
            ),
          const _Line(),
          if (textMarkKinds.contains(row.kind))
            _Tool(
              icon: WindowsIcons.comment,
              name: l10n.commentTitle,
              named: named,
              onPressed: () => actions.onComment(row),
            ),
          _Tool(
            icon: WindowsIcons.delete,
            name: l10n.noteDelete,
            named: named,
            onPressed: () => actions.onDelete(row),
          ),
          _EndTools(
            cancel: l10n.annotationCancelEdit,
            onCancel: actions.onCancelEdit,
            done: l10n.selectionDone,
            onDone: actions.onDone,
          ),
        ],
      ),
    );
  }
}

/// In the tools' place while a copy is being written.
class _Saving extends StatelessWidget {
  const _Saving(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    spacing: 12,
    children: [
      const SizedBox.square(
        dimension: 16,
        child: CircularProgressIndicator(strokeWidth: 2),
      ),
      Semantics(liveRegion: true, child: Text(text)),
    ],
  );
}

/// How much has been added or filled in.
class _Count extends StatelessWidget {
  const _Count(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 8),
    child: Semantics(
      liveRegion: true,
      child: Text(
        text,
        style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
      ),
    ),
  );
}

/// Signature, Initials and Date.
class _SignTools extends ConsumerWidget {
  const _SignTools({
    required this.document,
    required this.actions,
    required this.named,
  });

  final OpenedDocument document;
  final WindowsReaderActions actions;
  final bool named;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final (holding, added, saving) = ref.watch(
      signingProvider(document)
          .select((s) => (s.holding, s.placed.length, s.saving)),
    );
    if (saving) return _Saving(l10n.signSaving);
    bool held(SignatureKind kind) =>
        holding is SignatureStamp && holding.signature.kind == kind;
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 2,
      children: [
        _Tool(
          icon: WindowsIcons.sign,
          name: l10n.signSignature,
          named: named,
          on: held(SignatureKind.signature),
          onPressed: () => actions.onAddSignature(SignatureKind.signature),
        ),
        _Tool(
          icon: WindowsIcons.initials,
          name: l10n.signInitials,
          named: named,
          on: held(SignatureKind.initials),
          onPressed: () => actions.onAddSignature(SignatureKind.initials),
        ),
        _Tool(
          icon: WindowsIcons.date,
          name: l10n.signDate,
          named: named,
          on: holding is DateStamp,
          onPressed: actions.onAddDate,
        ),
        if (added > 0 && named) _Count(l10n.signAdded(added)),
        _EndTools(
          cancel: l10n.signStop,
          onCancel: actions.onStopSigning,
          done: l10n.signSave,
          onDone: added == 0 ? null : actions.onSaveSigned,
        ),
      ],
    );
  }
}

/// Text or a tick, for a form without fields.
class _TypingTools extends ConsumerWidget {
  const _TypingTools({required this.document, required this.actions});

  final OpenedDocument document;
  final WindowsReaderActions actions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final provider = signingProvider(document);
    final (tool, added, saving) = ref.watch(
      provider.select((s) => (s.tool, s.placed.length, s.saving)),
    );
    if (saving) return _Saving(l10n.formSaving);
    final signing = ref.read(provider.notifier);
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: l10n.formFlatTools,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 2,
        children: [
          _Tool(
            icon: WindowsIcons.text,
            name: l10n.formFlatText,
            on: tool == TypeTool.text,
            onPressed: () => signing.setTool(TypeTool.text),
          ),
          _Tool(
            icon: WindowsIcons.tick,
            name: l10n.formFlatTick,
            on: tool == TypeTool.tick,
            onPressed: () => signing.setTool(TypeTool.tick),
          ),
          if (added > 0) _Count(l10n.signAdded(added)),
          _EndTools(
            cancel: l10n.formStop,
            onCancel: actions.onStopSigning,
            done: l10n.formSave,
            onDone: added == 0 ? null : actions.onSaveSigned,
          ),
        ],
      ),
    );
  }
}

/// From field to field, and how many are filled in.
class _FormTools extends ConsumerWidget {
  const _FormTools({required this.document, required this.actions});

  final OpenedDocument document;
  final WindowsReaderActions actions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final provider = formFillingProvider(document);
    final state = ref.watch(provider);
    if (state.saving) return _Saving(l10n.formSaving);
    final form = ref.read(provider.notifier);
    final fields = state.textFieldsAndLists;
    // Before the first when none has been opened yet.
    final at = fields.indexWhere((f) => f.name == state.lastTyped);
    VoidCallback? go(int to) =>
        to < 0 || to >= fields.length ? null : () => form.type(fields[to].name);
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 2,
      children: [
        if (fields.isNotEmpty) ...[
          IconButton(
            icon: const Icon(WindowsIcons.chevronUp),
            tooltip: l10n.formPreviousField,
            onPressed: go(at - 1),
          ),
          IconButton(
            icon: const Icon(WindowsIcons.chevronDown),
            tooltip: l10n.formNextField,
            onPressed: go(at + 1),
          ),
        ],
        _Count(
          // Only tick boxes: there's nothing to be "0 of 0" of.
          state.answerable == 0
              ? l10n.formTickedCount(state.tickedCount)
              : l10n.formFilledCount(state.filledCount, state.answerable),
        ),
        IconButton(
          icon: const Icon(WindowsIcons.undo),
          tooltip: l10n.undo,
          onPressed: state.canUndo ? form.undo : null,
        ),
        _EndTools(
          cancel: l10n.formStop,
          onCancel: actions.onStopForm,
          done: l10n.formSave,
          onDone: state.changed ? actions.onSaveForm : null,
        ),
      ],
    );
  }
}

/// Bookmarks the page being read, or removes its bookmark.
class _BookmarkButton extends ConsumerWidget {
  const _BookmarkButton({required this.document});

  final OpenedDocument document;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final page = ref.watch(
      readerProvider(document).select((s) => s.pageNumber),
    );
    final provider = bookmarksProvider(document.hash);
    final (loaded, marked) = ref.watch(
      provider.select(
        (pages) => (pages.hasValue, pages.value?.contains(page) ?? false),
      ),
    );
    return IconButton(
      icon: Pop(
        // Not when another page comes, or the bookmarks have been read.
        key: ValueKey((page, loaded)),
        on: marked,
        child: marked
            ? Icon(
                WindowsIcons.bookmarkFilled,
                color: Theme.of(context).colorScheme.primary,
              )
            : const Icon(WindowsIcons.bookmark),
      ),
      tooltip: marked ? l10n.bookmarkRemove : l10n.bookmarkAdd,
      onPressed: () => ref.read(provider.notifier).toggle(page),
    );
  }
}

/// The page colours, in a flyout under the button.
class _PageColourButton extends ConsumerWidget {
  const _PageColourButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final current = ref.watch(pageColourProvider);
    return MenuAnchor(
      menuChildren: [
        for (final colour in PageColour.values)
          MenuItemButton(
            leadingIcon: Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                color: colour.apply(Colors.white),
                shape: BoxShape.circle,
                border: Border.all(color: scheme.outline),
              ),
            ),
            trailingIcon: SizedBox(
              width: 16,
              child: colour == current
                  ? const Icon(WindowsIcons.check, size: 16)
                  : null,
            ),
            onPressed: () => ref.read(pageColourProvider.notifier).set(colour),
            child: Semantics(
              selected: colour == current,
              child: Text(pageColourName(l10n, colour)),
            ),
          ),
      ],
      builder: (context, menu, _) => IconButton(
        icon: const Icon(WindowsIcons.pageColour),
        tooltip: l10n.pageColourTitle,
        onPressed: () => menu.isOpen ? menu.close() : menu.open(),
      ),
    );
  }
}
