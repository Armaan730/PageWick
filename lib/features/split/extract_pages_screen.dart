import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../app/own_screen.dart';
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
    return PopScope(
      canPop: !saving,
      child: Scaffold(
        appBar: AppBar(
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
                  children: [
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
            ],
          ),
        ),
        bottomNavigationBar: _bar(l10n),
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
      gridDelegate: PageGridDelegate(context, maxPageWidth: 96),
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
    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: Tokens.space2),
            child: Semantics(
              header: true,
              child: Text(
                l10n.splitNewPdfs(groups.length),
                style: theme.textTheme.titleMedium,
              ),
            ),
          ),
        ),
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

/// One of the PDFs Split will make: its first pages, fanned as on Folders,
/// which pages it has and how many; ticked once it's [saved].
class _Part extends ConsumerWidget {
  const _Part({required this.pdf, required this.pages, required this.saved});

  final OpenedPdf? pdf;
  final List<int> pages;
  final bool saved;

  static const _pageSize = Size(34, 48);
  static const _step = 6.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final decor = PageWickDecor.of(context);
    final thumbnail = ref.watch(pageThumbnailProvider);
    final shown = pages.take(3).toList();
    final described = describePages(pages);
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: Tokens.space2),
        child: Row(
          children: [
            ExcludeSemantics(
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
                            color: Colors.white,
                            foregroundDecoration: BoxDecoration(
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
            ),
            const SizedBox(width: Tokens.space4),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    pages.length == 1
                        ? l10n.splitPartOne(described)
                        : l10n.splitPart(described),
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
