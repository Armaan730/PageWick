import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../app/readable_width.dart';
import '../../app/theme/tokens.dart';
import '../../core/pdf/pdf_service.dart';
import '../../core/saving/document_saver.dart';
import '../../core/saving/page_map.dart';
import '../../core/util/logger.dart';
import '../../l10n/app_localizations.dart';
import '../opening/open_document.dart';
import 'page_ranges.dart';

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

/// Reader → ⋮ → Extract or split (PLAN.md, Phase 11). Saves new PDFs in
/// Documents/PageWick and leaves the document as it is; each new PDF takes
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

  int get _pageCount => widget.document.pdf.pageCount;

  /// Ten pages each for a long document, else one page each.
  static int _defaultSize(int pageCount) => pageCount > 10 ? 10 : 1;

  @override
  void dispose() {
    _pages.dispose();
    _size.dispose();
    _ranges.dispose();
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
    final navigator = Navigator.of(context);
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
    navigator.pop(saved);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final groups = _groups;
    final saving = _progress != null;
    final summary = groups.isEmpty
        ? null
        : _mode == ExtractMode.extract
        ? l10n.extractSummary(groups.single.length)
        : l10n.splitSummary(groups.length);

    Widget field(
      TextEditingController controller, {
      required String label,
      String? hint,
      String? error,
      TextInputType? keyboard,
    }) => TextField(
      controller: controller,
      enabled: !saving,
      keyboardType: keyboard,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        errorText: error,
        border: const OutlineInputBorder(),
      ),
      onChanged: (_) => setState(() {}),
      onSubmitted: (_) {
        if (_groups.isNotEmpty && !saving) _save();
      },
    );

    return PopScope(
      canPop: !saving,
      child: Scaffold(
        appBar: AppBar(title: Text(l10n.extractTitle)),
        body: ListView(
          padding: readableInsets(context, const EdgeInsets.all(Tokens.space4)),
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
              onSelectionChanged: saving
                  ? null
                  : (selection) => setState(() => _mode = selection.single),
            ),
            const SizedBox(height: Tokens.space4),
            if (_mode == ExtractMode.extract) ...[
              Text(
                l10n.extractHint(_pageCount),
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: Tokens.space4),
              field(
                _pages,
                label: l10n.extractPagesLabel,
                hint: l10n.pageRangesExample,
                error: _rangeError(l10n, _pages),
              ),
            ] else ...[
              Text(
                l10n.splitHint(_pageCount),
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: Tokens.space4),
              SegmentedButton<SplitBy>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(
                    value: SplitBy.everyN,
                    label: Text(l10n.splitEveryN),
                  ),
                  ButtonSegment(
                    value: SplitBy.ranges,
                    label: Text(l10n.splitByRanges),
                  ),
                ],
                selected: {_splitBy},
                onSelectionChanged: saving
                    ? null
                    : (selection) =>
                          setState(() => _splitBy = selection.single),
              ),
              const SizedBox(height: Tokens.space4),
              if (_splitBy == SplitBy.everyN)
                field(
                  _size,
                  label: l10n.splitSizeLabel,
                  error: _sizeError(l10n),
                  keyboard: TextInputType.number,
                )
              else
                field(
                  _ranges,
                  label: l10n.splitRangesLabel,
                  hint: l10n.splitRangesExample,
                  error: _rangeError(l10n, _ranges),
                ),
            ],
            const SizedBox(height: Tokens.space3),
            if (summary != null)
              Text(summary, style: theme.textTheme.titleSmall),
            const SizedBox(height: Tokens.space1),
            Text(l10n.extractWhere, style: theme.textTheme.bodySmall),
          ],
        ),
        // Padding, not ReadableWidth: its Center would fill the whole height.
        // The keyboard's height keeps Save above it while typing.
        bottomNavigationBar: Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: SafeArea(
            child: Padding(
              padding: readableInsets(
                context,
                const EdgeInsets.symmetric(
                  horizontal: Tokens.space4,
                  vertical: Tokens.space3,
                ),
              ),
              child: switch (_progress) {
                (final done, final total) => Row(
                  children: [
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          LinearProgressIndicator(value: done / total),
                          const SizedBox(height: Tokens.space2),
                          Text(l10n.extractProgress(done, total)),
                        ],
                      ),
                    ),
                    if (total > 1) ...[
                      const SizedBox(width: Tokens.space3),
                      TextButton(
                        onPressed: _cancelled
                            ? null
                            : () => setState(() => _cancelled = true),
                        child: Text(l10n.cancel),
                      ),
                    ],
                  ],
                ),
                null => FilledButton(
                  onPressed: groups.isEmpty ? null : _save,
                  child: Text(l10n.extractSave),
                ),
              },
            ),
          ),
        ),
      ),
    );
  }
}
