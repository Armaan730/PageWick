import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../app/own_screen.dart';
import '../../app/parts/floating_dock.dart';
import '../../app/parts/joined_buttons.dart';
import '../../app/parts/shape_badge.dart';
import '../../app/readable_width.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';
import '../../core/pdf/pdf_service.dart';
import '../../core/saving/document_saver.dart';
import '../../core/saving/page_map.dart';
import '../../core/util/logger.dart';
import '../../l10n/app_localizations.dart';
import '../opening/open_document.dart';
import '../organise/organise_pages_screen.dart' show pageThumbnailProvider;
import '../tools/floating_tool.dart';
import '../tools/page_tile.dart';
import '../tools/tool_bar.dart';
import 'page_ranges.dart';
import 'picked_pages.dart';

/// Extract some pages into one new PDF, or split all of them into several.
enum ExtractMode { extract, split }

/// How Split divides the pages.
enum SplitBy { everyN, ranges }

/// "Book (pages 1-3, 7).pdf" or "Book (page 4).pdf": the name of a PDF made of [pages] of
/// [displayName]. Not translated, like the names New PDF gives.
String extractedPdfName(String displayName, List<int> pages) {
  final stem = p.basenameWithoutExtension(displayName);
  final described = describePages(pages);
  // A long list of pages would make an unwieldy file name.
  if (described.length > 40) return '$stem (selected pages).pdf';
  return pages.length == 1
      ? '$stem (page $described).pdf'
      : '$stem (pages $described).pdf';
}

/// Reader → ⋮ → Extract or split (PLAN.md, Phase 11). The pages to extract
/// are tapped in a grid or typed, each following the other; Split lists the
/// PDFs it will make. Saves new PDFs in Documents/PageWick and leaves the
/// document as it is; each new PDF takes
/// the bookmarks and annotations of its pages along. Closes with the paths
/// saved, or null.
class ExtractPagesScreen extends ConsumerStatefulWidget {
  const ExtractPagesScreen({super.key, required this.document});

  final OpenedDocument document;

  @override
  ConsumerState<ExtractPagesScreen> createState() => _ExtractPagesScreenState();
}

class _ExtractPagesScreenState extends ConsumerState<ExtractPagesScreen> {
  ExtractMode _mode = ExtractMode.extract;
  SplitBy _splitBy = SplitBy.everyN;
  final _pages = TextEditingController();
  late final _size = TextEditingController(
    text: '${_defaultSize(widget.document.pdf.pageCount)}',
  );
  final _ranges = TextEditingController();

  /// While saving: how many PDFs are done, of how many.
  (int, int)? _progress;
  bool _cancelled = false;

  /// This screen's own copy of the file, for the pictures of its pages: the
  /// reader's may be turned for viewing. Null until opened, and if it can't
  /// be: typing page numbers still works.
  OpenedPdf? _pdf;

  /// The pages chosen, in the order typed. Kept while what's typed makes no
  /// sense, so a tap then doesn't start again from nothing.
  List<int> _picked = const [];

  /// The page last tapped, where holding another page starts from.
  int _lastTapped = 1;

  int get _pageCount => widget.document.pdf.pageCount;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final pdf = await ref
          .read(pdfServiceProvider)
          .open(widget.document.path, () async => widget.document.password);
      if (!mounted) {
        await pdf.document.dispose();
        return;
      }
      setState(() => _pdf = pdf);
    } catch (e, stack) {
      ref.read(loggerProvider).error(e, stack, context: 'extract pages');
    }
  }

  /// Ten pages each for a long document, else one page each.
  static int _defaultSize(int pageCount) => pageCount > 10 ? 10 : 1;

  @override
  void dispose() {
    _pages.dispose();
    _size.dispose();
    _ranges.dispose();
    _pdf?.document.dispose();
    super.dispose();
  }

  /// The PDFs to make, each as its pages; empty while what's typed isn't
  /// usable.
  List<List<int>> get _groups {
    switch ((_mode, _splitBy)) {
      case (ExtractMode.extract, _):
        final parsed = parsePageRanges(_pages.text, _pageCount);
        return parsed.isValid ? [parsed.pages] : const [];
      case (ExtractMode.split, SplitBy.everyN):
        final size = int.tryParse(_size.text.trim());
        if (size == null || size < 1) return const [];
        return everyNPages(_pageCount, size);
      case (ExtractMode.split, SplitBy.ranges):
        final parsed = parsePageRanges(_ranges.text, _pageCount);
        return parsed.isValid ? parsed.ranges : const [];
    }
  }

  String? _rangeError(AppLocalizations l10n, TextEditingController field) {
    if (field.text.trim().isEmpty) return null; // not typed yet
    return switch (parsePageRanges(field.text, _pageCount).error) {
      null || PageRangeError.empty => null,
      PageRangeError.notUnderstood => l10n.pageRangesNotUnderstood,
      PageRangeError.outOfRange => l10n.pageRangesOutOfRange(_pageCount),
    };
  }

  String? _sizeError(AppLocalizations l10n) {
    final text = _size.text.trim();
    if (text.isEmpty) return null;
    final size = int.tryParse(text);
    return size == null || size < 1 ? l10n.splitSizeInvalid : null;
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final screen = ModalRoute.of(context)!;
    final saver = ref.read(documentSaverProvider);
    final pdf = ref.read(pdfServiceProvider);
    final document = widget.document;
    final groups = _groups;
    FocusScope.of(context).unfocus();
    setState(() {
      _progress = (0, groups.length);
      _cancelled = false;
    });
    final saved = <String>[];
    try {
      for (final group in groups) {
        if (_cancelled) break;
        final file = await saver.saveCopy(
          name: extractedPdfName(document.displayName, group),
          oldHash: document.hash,
          pages: PageMap(group),
          write: (path) => pdf.writeArranged(document.path, path, [
            for (final page in group) ArrangedPage(page),
          ], password: document.password),
          password: document.password,
        );
        saved.add(file.path);
        if (mounted) setState(() => _progress = (saved.length, groups.length));
      }
    } catch (e, stack) {
      ref.read(loggerProvider).error(e, stack, context: 'extract');
      final failure = e is SaveFailed && e.failure == SaveFailure.noSpace
          ? l10n.saveFailedNoSpace
          : l10n.extractFailed;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            saved.isEmpty
                ? failure
                : '$failure ${l10n.extractSavedBefore(saved.length)}',
          ),
        ),
      );
      if (mounted) setState(() => _progress = null);
      return;
    }
    screen.close(saved);
  }

  /// What's typed has changed.
  void _typed() => setState(() {
    final parsed = parsePageRanges(_pages.text, _pageCount);
    if (parsed.isValid || parsed.error == PageRangeError.empty) {
      _picked = parsed.pages;
    }
  });

  void _pick(List<int> pages) => setState(() {
    _picked = pages;
    _pages.text = describePages(pages);
  });

  void _tapPage(int page) {
    _lastTapped = page;
    _pick(togglePage(_picked, page));
  }

  void _holdPage(int page) {
    _pick(addPagesBetween(_picked, _lastTapped, page));
    _lastTapped = page;
  }

  /// Split: [by] more (or fewer) pages in each PDF.
  void _step(int by) {
    final size = int.tryParse(_size.text.trim()) ?? _defaultSize(_pageCount);
    setState(() => _size.text = '${(size + by).clamp(1, _pageCount)}');
  }

  void _submit() {
    if (_groups.isNotEmpty && _progress == null) _save();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final saving = _progress != null;
    final floating = PageWickDecor.of(context).floatingBars;
    return PopScope(
      canPop: !saving,
      child: Scaffold(
        extendBody: floating,
        appBar: floating
            ? floatingToolTop(context, title: l10n.extractTitle)
            : AppBar(
                toolbarHeight: ToolTitle.height(context),
                title: ToolTitle(
                  title: l10n.extractTitle,
                  subtitle: l10n.extractSubtitle(
                    widget.document.displayName,
                    _pageCount,
                  ),
                ),
              ),
        body: AbsorbPointer(
          absorbing: saving,
          child: CustomScrollView(
            slivers: [
              SliverPadding(
                padding: readableInsets(
                  context,
                  const EdgeInsets.fromLTRB(
                    Tokens.space4,
                    Tokens.space2,
                    Tokens.space4,
                    Tokens.space3,
                  ),
                ),
                sliver: SliverList.list(
                  children: floating
                      ? _floatingControls(l10n)
                      : [
                          SegmentedButton<ExtractMode>(
                            showSelectedIcon: false,
                            segments: [
                              ButtonSegment(
                                value: ExtractMode.extract,
                                label: Text(l10n.extractModeExtract),
                              ),
                              ButtonSegment(
                                value: ExtractMode.split,
                                label: Text(l10n.extractModeSplit),
                              ),
                            ],
                            selected: {_mode},
                            onSelectionChanged: (selection) =>
                                setState(() => _mode = selection.single),
                          ),
                          const SizedBox(height: Tokens.space4),
                          ...switch (_mode) {
                            ExtractMode.extract => [
                              _rangeField(
                                l10n,
                                _pages,
                                label: l10n.extractPagesLabel,
                                example: l10n.pageRangesExample,
                                hint: l10n.extractTapHint,
                                onChanged: _typed,
                              ),
                            ],
                            ExtractMode.split => _splitControls(l10n),
                          },
                        ],
                ),
              ),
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
                sliver: _mode == ExtractMode.extract ? _grid() : _parts(l10n),
              ),
              const SliverDockSpace(),
            ],
          ),
        ),
        bottomNavigationBar: floating && !saving
            ? _floatingSave(l10n)
            : _bar(l10n),
      ),
    );
  }

  /// The top of the list where bars float: the three ways side by side, then
  /// the pages to type, or how many go in each PDF.
  List<Widget> _floatingControls(AppLocalizations l10n) {
    const ways = [
      (ExtractMode.extract, SplitBy.everyN),
      (ExtractMode.split, SplitBy.everyN),
      (ExtractMode.split, SplitBy.ranges),
    ];
    final way = _mode == ExtractMode.extract ? ways.first : (_mode, _splitBy);
    final groups = _groups;
    return [
      ToolHeader(
        title: l10n.extractTitle,
        subtitle: l10n.extractSubtitle(widget.document.displayName, _pageCount),
      ),
      const SizedBox(height: Tokens.space4),
      JoinedButtons(
        fill: true,
        choices: [
          (ways[0], l10n.extractModeExtract),
          (ways[1], l10n.splitEveryN),
          (ways[2], l10n.splitByRanges),
        ],
        chosen: way,
        onChosen: (way) => setState(() {
          _mode = way.$1;
          _splitBy = way.$2;
        }),
      ),
      const SizedBox(height: Tokens.space6),
      if (_mode == ExtractMode.extract)
        _rangeField(
          l10n,
          _pages,
          label: l10n.extractPagesLabel,
          example: l10n.pageRangesExample,
          // The name it will get, once there's something to save.
          hint: groups.isEmpty
              ? l10n.extractTapHint
              : '${extractedPdfName(widget.document.displayName, groups.single)}'
                    '\n${l10n.pagesWhere(groups.single.length)}',
          onChanged: _typed,
        )
      else if (_splitBy == SplitBy.everyN)
        _BigPagesEach(
          controller: _size,
          error: _sizeError(l10n),
          onChanged: () => setState(() {}),
          onSubmitted: _submit,
          onStep: _step,
        )
      else
        _rangeField(
          l10n,
          _ranges,
          label: l10n.splitRangesLabel,
          example: l10n.splitRangesExample,
          hint: l10n.splitRangesHint,
          onChanged: () => setState(() {}),
        ),
    ];
  }

  /// The one button where bars float, which says what it will do.
  Widget _floatingSave(AppLocalizations l10n) {
    final groups = _groups;
    final extracts = _mode == ExtractMode.extract;
    return Padding(
      // Above the keyboard.
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        minimum: readableInsets(context, const EdgeInsets.all(Tokens.space4)),
        child: Align(
          heightFactor: 1,
          alignment: AlignmentDirectional.centerEnd,
          child: MainButton(
            icon: extracts ? Icons.save_outlined : Icons.call_split,
            label: extracts
                ? l10n.extractCount(groups.firstOrNull?.length ?? 0)
                : l10n.splitInto(groups.length),
            name: MainButtonName.beside,
            onPressed: groups.isEmpty ? null : _save,
          ),
        ),
      ),
    );
  }

  Widget _rangeField(
    AppLocalizations l10n,
    TextEditingController controller, {
    required String label,
    required String example,
    required String hint,
    required VoidCallback onChanged,
  }) => TextField(
    controller: controller,
    decoration: InputDecoration(
      labelText: label,
      hintText: example,
      helperText: hint,
      helperMaxLines: 5,
      errorText: _rangeError(l10n, controller),
      errorMaxLines: 5,
      border: const OutlineInputBorder(),
    ),
    onChanged: (_) => onChanged(),
    onSubmitted: (_) => _submit(),
  );

  List<Widget> _splitControls(AppLocalizations l10n) => [
    Wrap(
      spacing: Tokens.space2,
      children: [
        for (final (by, label) in [
          (SplitBy.everyN, l10n.splitEveryN),
          (SplitBy.ranges, l10n.splitByRanges),
        ])
          ChoiceChip(
            label: Text(label),
            showCheckmark: false,
            selected: _splitBy == by,
            onSelected: (_) => setState(() => _splitBy = by),
          ),
      ],
    ),
    const SizedBox(height: Tokens.space3),
    if (_splitBy == SplitBy.everyN)
      _PagesEach(
        controller: _size,
        error: _sizeError(l10n),
        onChanged: () => setState(() {}),
        onSubmitted: _submit,
        onStep: _step,
      )
    else
      _rangeField(
        l10n,
        _ranges,
        label: l10n.splitRangesLabel,
        example: l10n.splitRangesExample,
        hint: l10n.splitRangesHint,
        onChanged: () => setState(() {}),
      ),
  ];

  /// Extract: every page, to tap.
  Widget _grid() {
    final pdf = _pdf;
    if (pdf == null) return const SliverToBoxAdapter();
    final picked = _picked.toSet();
    final thumbnail = ref.watch(pageThumbnailProvider);
    return SliverGrid.builder(
      gridDelegate: PageGridDelegate(
        context,
        maxPageWidth: PageWickDecor.of(context).floatingBars ? 132 : 96,
      ),
      itemCount: _pageCount,
      itemBuilder: (context, index) {
        final number = index + 1;
        final page = pdf.document.pages[index];
        final selected = picked.contains(number);
        return PageTile<int>(
          id: number,
          page: PageSheet(
            aspectRatio: page.width / page.height,
            selected: selected,
            child: thumbnail(pdf.document, number, page.rotation),
          ),
          number: number,
          pageCount: _pageCount,
          selected: selected,
          onTap: () => _tapPage(number),
          onHold: () => _holdPage(number),
        );
      },
    );
  }

  /// Split: the PDFs it will make.
  Widget _parts(AppLocalizations l10n) {
    final groups = _groups;
    final theme = Theme.of(context);
    final saved = _progress?.$1 ?? 0;
    if (groups.isEmpty) return const SliverToBoxAdapter();
    final floating = PageWickDecor.of(context).floatingBars;
    final scaler = MediaQuery.textScalerOf(context);
    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: Tokens.space2),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.end,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    l10n.splitNewPdfs(groups.length),
                    style: floating
                        ? theme.textTheme.titleMedium?.copyWith(fontSize: 18)
                        : theme.textTheme.titleMedium,
                  ),
                ),
                // The bar says it in the other styles.
                if (floating)
                  Text(
                    l10n.splitWhere,
                    style: TextStyle(
                      fontSize: 13,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (floating)
          SliverGrid.builder(
            gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
              // One to a row once large text needs the width.
              maxCrossAxisExtent: scaler.scale(16) > 16 * 1.3 ? 600 : 260,
              mainAxisExtent:
                  _PartCard.roomForPages +
                  scaler.scale(16) * 1.3 +
                  scaler.scale(13) * 1.4,
              mainAxisSpacing: Tokens.space2,
              crossAxisSpacing: Tokens.space2,
            ),
            itemCount: groups.length,
            itemBuilder: (context, index) => _PartCard(
              pdf: _pdf,
              pages: groups[index],
              saved: index < saved,
            ),
          )
        else
          SliverList.builder(
            itemCount: groups.length,
            itemBuilder: (context, index) =>
                _Part(pdf: _pdf, pages: groups[index], saved: index < saved),
          ),
      ],
    );
  }

  Widget _bar(AppLocalizations l10n) {
    if (_progress case (final done, final total)) {
      return ToolBarProgress(
        label: l10n.extractProgress(done, total),
        value: done / total,
        canCancel: total > 1,
        onCancel: _cancelled ? null : () => setState(() => _cancelled = true),
      );
    }
    final groups = _groups;
    final (title, detail) = switch (_mode) {
      _ when groups.isEmpty => (
        _mode == ExtractMode.extract ? l10n.extractNothing : l10n.splitNothing,
        l10n.extractNothingDetail,
      ),
      ExtractMode.extract => (
        extractedPdfName(widget.document.displayName, groups.single),
        l10n.pagesWhere(groups.single.length),
      ),
      ExtractMode.split => (l10n.splitNewPdfs(groups.length), l10n.splitWhere),
    };
    return ToolBar(
      title: title,
      detail: detail,
      aboveKeyboard: true,
      actions: [
        ToolBarButton(
          label: l10n.organiseSave,
          onPressed: groups.isEmpty ? null : _save,
        ),
      ],
    );
  }
}

/// "Pages in each PDF", with a number to type or step up and down.
class _PagesEach extends StatelessWidget {
  const _PagesEach({
    required this.controller,
    required this.error,
    required this.onChanged,
    required this.onSubmitted,
    required this.onStep,
  });

  final TextEditingController controller;
  final String? error;
  final VoidCallback onChanged;
  final VoidCallback onSubmitted;
  final ValueChanged<int> onStep;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLowest,
        border: Border.all(color: theme.colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(
          PageWickDecor.of(context).cardRadius,
        ),
      ),
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(
          Tokens.space4,
          Tokens.space2,
          Tokens.space1,
          Tokens.space2,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  // The field says it to TalkBack.
                  child: ExcludeSemantics(
                    child: Text(
                      l10n.splitSizeLabel,
                      style: theme.textTheme.bodyLarge,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.remove),
                  tooltip: l10n.splitFewer,
                  onPressed: () => onStep(-1),
                ),
                SizedBox(
                  width: math.max(48, scaler.scale(16) * 3),
                  child: Semantics(
                    label: l10n.splitSizeLabel,
                    child: TextField(
                      controller: controller,
                      textAlign: TextAlign.center,
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(4),
                      ],
                      style: theme.textTheme.titleMedium,
                      decoration: const InputDecoration(
                        border: InputBorder.none,
                        constraints: BoxConstraints(minHeight: 48),
                      ),
                      onChanged: (_) => onChanged(),
                      onSubmitted: (_) => onSubmitted(),
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.add),
                  tooltip: l10n.splitMore,
                  onPressed: () => onStep(1),
                ),
              ],
            ),
            if (error case final error?)
              Text(
                error,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// [_PagesEach] where bars float: the number, large, between two round
/// buttons. It can still be typed.
class _BigPagesEach extends StatelessWidget {
  const _BigPagesEach({
    required this.controller,
    required this.error,
    required this.onChanged,
    required this.onSubmitted,
    required this.onStep,
  });

  final TextEditingController controller;
  final String? error;
  final VoidCallback onChanged;
  final VoidCallback onSubmitted;
  final ValueChanged<int> onStep;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final decor = PageWickDecor.of(context);
    Widget step(IconData icon, String name, int by) => IconButton(
      icon: Icon(icon),
      tooltip: name,
      style: IconButton.styleFrom(
        fixedSize: const Size.square(64),
        backgroundColor: decor.barBackground,
        foregroundColor: decor.onBar,
        side: decor.barEdge,
      ),
      onPressed: () => onStep(by),
    );
    // Four digits have to fit too.
    final size = switch (controller.text.length) {
      <= 2 => 60.0,
      3 => 48.0,
      _ => 38.0,
    };
    return Column(
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              step(Icons.remove, l10n.splitFewer, -1),
              Container(
                width: 156,
                height: 156,
                decoration: ShapeDecoration(
                  color: decor.barMark,
                  shape: cookieShape(),
                ),
                padding: const EdgeInsets.symmetric(horizontal: Tokens.space6),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Semantics(
                      label: l10n.splitSizeLabel,
                      child: MediaQuery.withNoTextScaling(
                        child: TextField(
                          controller: controller,
                          textAlign: TextAlign.center,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(4),
                          ],
                          cursorColor: decor.onBarMark,
                          style: TextStyle(
                            fontSize: size,
                            height: 1,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.04 * size,
                            color: decor.onBarMark,
                          ),
                          decoration: const InputDecoration(
                            border: InputBorder.none,
                            isCollapsed: true,
                            constraints: BoxConstraints(
                              minHeight: 64,
                              maxHeight: 64,
                            ),
                          ),
                          onChanged: (_) => onChanged(),
                          onSubmitted: (_) => onSubmitted(),
                        ),
                      ),
                    ),
                    // The field says it to TalkBack.
                    ExcludeSemantics(
                      child: FittedBox(
                        child: Text(
                          l10n.splitInEach(int.tryParse(controller.text) ?? 0),
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: decor.onBarMark,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              step(Icons.add, l10n.splitMore, 1),
            ],
          ),
        ),
        if (error case final error?)
          Padding(
            padding: const EdgeInsets.only(top: Tokens.space2),
            child: Text(
              error,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ),
      ],
    );
  }
}

/// The first pages of one of the PDFs Split will make, fanned as on Folders.
class _PartPages extends ConsumerWidget {
  const _PartPages({required this.pdf, required this.pages});

  final OpenedPdf? pdf;
  final List<int> pages;

  static const _pageSize = Size(34, 48);
  static const _step = 6.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final decor = PageWickDecor.of(context);
    final thumbnail = ref.watch(pageThumbnailProvider);
    final shown = pages.take(3).toList();
    final radius = decor.floatingBars
        ? BorderRadius.circular(5)
        : BorderRadius.zero;
    return ExcludeSemantics(
      child: SizedBox(
        width: _pageSize.width + 2 * _step + Tokens.space1,
        height: 56,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            for (var i = shown.length - 1; i >= 0; i--)
              PositionedDirectional(
                start: i * _step,
                top: (2 - i) * 4,
                child: Transform.rotate(
                  angle: i * 3 * math.pi / 180,
                  child: Container(
                    width: _pageSize.width,
                    height: _pageSize.height,
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: radius,
                    ),
                    foregroundDecoration: BoxDecoration(
                      borderRadius: radius,
                      border: Border.all(color: decor.thumbnailBorder),
                    ),
                    child: switch (pdf) {
                      final pdf? => thumbnail(
                        pdf.document,
                        shown[i],
                        pdf.document.pages[shown[i] - 1].rotation,
                      ),
                      null => null,
                    },
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

String _partName(AppLocalizations l10n, List<int> pages) {
  final described = describePages(pages);
  return pages.length == 1
      ? l10n.splitPartOne(described)
      : l10n.splitPart(described);
}

/// [_Part] where bars float: a card, which turns green once it's [saved].
class _PartCard extends StatelessWidget {
  const _PartCard({
    required this.pdf,
    required this.pages,
    required this.saved,
  });

  final OpenedPdf? pdf;
  final List<int> pages;
  final bool saved;

  static const _fan = 72.0;

  /// The card's height without its two lines of words.
  static const roomForPages = 2 * Tokens.space4 + _fan + Tokens.space3;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final onColour = saved ? scheme.onPrimaryContainer : null;
    return MergeSemantics(
      child: Material(
        color: saved ? scheme.primaryContainer : scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(32),
        child: Padding(
          padding: const EdgeInsets.all(Tokens.space4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    height: _fan,
                    child: FittedBox(
                      child: _PartPages(pdf: pdf, pages: pages),
                    ),
                  ),
                  if (saved)
                    Semantics(
                      label: l10n.splitPartSaved,
                      child: const ShapeBadge(
                        icon: Icons.check,
                        shape: BadgeShape.bright,
                        size: 34,
                      ),
                    ),
                ],
              ),
              const Spacer(),
              Text(
                _partName(l10n, pages),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 16,
                  height: 1.3,
                  fontWeight: FontWeight.w700,
                  color: onColour ?? scheme.onSurface,
                ),
              ),
              Text(
                l10n.newPdfPageCount(pages.length),
                maxLines: 1,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.4,
                  color: onColour ?? scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One of the PDFs Split will make: its first pages, which pages it has and
/// how many; ticked once it's [saved].
class _Part extends StatelessWidget {
  const _Part({required this.pdf, required this.pages, required this.saved});

  final OpenedPdf? pdf;
  final List<int> pages;
  final bool saved;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final decor = PageWickDecor.of(context);
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: Tokens.space2),
        child: Row(
          children: [
            _PartPages(pdf: pdf, pages: pages),
            const SizedBox(width: Tokens.space4),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _partName(l10n, pages),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: decor.documentTitle,
                  ),
                  Text(
                    l10n.newPdfPageCount(pages.length),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            if (saved)
              Icon(
                Icons.check_circle,
                color: theme.colorScheme.primary,
                semanticLabel: l10n.splitPartSaved,
              ),
          ],
        ),
      ),
    );
  }
}
