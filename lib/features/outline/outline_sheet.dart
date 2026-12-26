import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../app/parts/floating_panel.dart';
import '../../app/parts/joined_buttons.dart';
import '../../app/parts/large_app_bar.dart' show isShortScreen;
import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';
import '../../l10n/app_localizations.dart';
import '../annotations/annotation_list.dart';
import '../annotations/annotations_panel.dart';
import '../bookmarks/bookmarks_list.dart';
import '../library/all_pdfs.dart' show PdfSearchField;
import '../opening/open_document.dart';
import 'outline_list.dart';
import 'page_picture.dart';

/// What the reader should go to, chosen in the contents sheet.
sealed class ContentsChoice {
  const ContentsChoice();
}

/// An entry in the table of contents.
class GoToDest extends ContentsChoice {
  const GoToDest(this.dest);
  final PdfDest dest;
}

/// A bookmarked page.
class GoToBookmark extends ContentsChoice {
  const GoToBookmark(this.page);
  final int page;
}

/// An annotation: show its area on its page.
class GoToAnnotation extends ContentsChoice {
  const GoToAnnotation(this.entry);
  final AnnotationEntry entry;
}

/// The page grid, from a PDF without a table of contents.
class ShowPages extends ContentsChoice {
  const ShowPages();
}

/// Hand out [entries] (the annotations shown in the list) as [format].
class ExportAnnotations extends ContentsChoice {
  const ExportAnnotations(this.format, this.entries);
  final AnnotationExportFormat format;
  final List<AnnotationEntry> entries;
}

/// The tabs of the contents sheet.
enum ContentsTab { contents, bookmarks, annotations }

/// The table of contents, the bookmarks and the annotations, as tabs in a
/// bottom sheet. Returns what was chosen, or null when the sheet is closed.
/// [opened] is where the entries opened in the table of contents are kept.
Future<ContentsChoice?> showContentsSheet(
  BuildContext context, {
  required OpenedDocument document,
  required Future<List<PdfOutlineNode>> outline,
  required Set<PdfOutlineNode> opened,
  required int currentPage,
  ContentsTab initialTab = ContentsTab.contents,
}) {
  Widget sheet(BuildContext context) => SizedBox(
    // Tall enough for a long outline; each tab scrolls on its own.
    height:
        MediaQuery.sizeOf(context).height * (isShortScreen(context) ? 1 : 0.8),
    child: ContentsTabs(
      document: document,
      outline: outline,
      opened: opened,
      currentPage: currentPage,
      initialTab: initialTab,
      onChoose: (choice) => Navigator.of(context).pop(choice),
    ),
  );

  return showFloatingSheet<ContentsChoice>(context, builder: sheet);
}

class ContentsTabs extends StatefulWidget {
  const ContentsTabs({
    super.key,
    required this.document,
    required this.outline,
    required this.opened,
    required this.currentPage,
    required this.onChoose,
    this.initialTab = ContentsTab.contents,
  });

  final OpenedDocument document;
  final Future<List<PdfOutlineNode>> outline;

  /// See [OutlineList.opened].
  final Set<PdfOutlineNode> opened;

  /// The page being read, whose section stands out.
  final int currentPage;
  final ValueChanged<ContentsChoice> onChoose;
  final ContentsTab initialTab;

  /// A table of contents with more entries than this can be searched.
  static const findAbove = 20;

  @override
  State<ContentsTabs> createState() => _ContentsTabsState();
}

class _ContentsTabsState extends State<ContentsTabs> {
  /// What's typed to find a section; null while not finding.
  TextEditingController? _find;

  @override
  void dispose() {
    _find?.dispose();
    super.dispose();
  }

  void _startFinding() => setState(() => _find = TextEditingController());

  void _stopFinding() {
    final find = _find;
    setState(() => _find = null);
    // Its field is still there until the next frame.
    WidgetsBinding.instance.addPostFrameCallback((_) => find?.dispose());
  }

  void _goTo(PdfOutlineNode node) => widget.onChoose(GoToDest(node.dest!));

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ContentsTabs(:document, :currentPage, :onChoose) = widget;
    final labels = [
      l10n.contentsTitle,
      l10n.bookmarksTitle,
      l10n.annotationsTitle,
    ];
    return DefaultTabController(
      length: labels.length,
      initialIndex: widget.initialTab.index,
      child: FutureBuilder(
        future: widget.outline,
        builder: (context, snapshot) {
          // A broken outline is treated like a missing one.
          final nodes = snapshot.hasError
              ? const <PdfOutlineNode>[]
              : snapshot.data;
          if (nodes == null) {
            return const Center(child: CircularProgressIndicator());
          }
          final find = _find;
          final query = find?.text.trim() ?? '';
          final contents = nodes.isEmpty
              ? _NoContents(
                  document: document,
                  onShowPages: () => onChoose(const ShowPages()),
                )
              : OutlineList(
                  nodes: nodes,
                  currentPage: currentPage,
                  pageCount: document.pdf.pageCount,
                  opened: widget.opened,
                  onSelect: _goTo,
                );
          // Back leaves finding first.
          return PopScope(
            canPop: find == null,
            onPopInvokedWithResult: (didPop, _) {
              if (!didPop) _stopFinding();
            },
            child: Column(
              children: [
                if (find == null)
                  _SheetTop(
                    title: _withoutPdf(document.displayName),
                    labels: labels,
                    onFind: outlineLength(nodes) > ContentsTabs.findAbove
                        ? _startFinding
                        : null,
                  )
                else
                  _FindTop(
                    controller: find,
                    onChanged: () => setState(() {}),
                    onStop: _stopFinding,
                  ),
                Expanded(
                  child: find != null
                      // Until something is typed, the contents stay.
                      ? query.isEmpty
                            ? contents
                            : FoundSections(
                                nodes: nodes,
                                query: query,
                                onSelect: _goTo,
                              )
                      : TabBarView(
                          children: [
                            contents,
                            BookmarksList(
                              document: document,
                              outline: nodes,
                              currentPage: currentPage,
                              onSelect: (page) => onChoose(GoToBookmark(page)),
                            ),
                            AnnotationsList(
                              documentHash: document.hash,
                              onSelect: (entry) =>
                                  onChoose(GoToAnnotation(entry)),
                              onExport: (format, entries) =>
                                  onChoose(ExportAnnotations(format, entries)),
                            ),
                          ],
                        ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  static String _withoutPdf(String name) => name.toLowerCase().endsWith('.pdf')
      ? name.substring(0, name.length - 4)
      : name;
}

const _topPadding = EdgeInsets.fromLTRB(
  Tokens.space4,
  Tokens.space4,
  Tokens.space4,
  Tokens.space2,
);

/// The top of the sheet: the PDF's name with Find and Close, and the tabs as
/// joined buttons.
class _SheetTop extends StatelessWidget {
  const _SheetTop({
    required this.title,
    required this.labels,
    required this.onFind,
  });

  final String title;
  final List<String> labels;

  /// Null when the table of contents is short enough to look through.
  final VoidCallback? onFind;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tabs = DefaultTabController.of(context);
    return Padding(
      padding: _topPadding,
      child: ListenableBuilder(
        listenable: tabs,
        builder: (context, _) => Column(
          spacing: Tokens.space3,
          children: [
            IconButtonTheme(
              data: roundButtons(context),
              child: Row(
                children: [
                  const SizedBox(width: 6),
                  Expanded(
                    child: Semantics(
                      header: true,
                      namesRoute: true,
                      child: Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(
                              fontSize: 22,
                              height: 26 / 22,
                              letterSpacing: -0.4,
                            ),
                      ),
                    ),
                  ),
                  const SizedBox(width: Tokens.space2),
                  if (onFind != null &&
                      tabs.index == ContentsTab.contents.index) ...[
                    IconButton(
                      icon: const Icon(Icons.search),
                      tooltip: l10n.contentsFind,
                      onPressed: onFind,
                    ),
                    const SizedBox(width: Tokens.space2),
                  ],
                  IconButton(
                    icon: const Icon(Icons.close),
                    tooltip: MaterialLocalizations.of(context)
                        .closeButtonTooltip,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            JoinedButtons(
              fill: true,
              choices: [for (final (i, label) in labels.indexed) (i, label)],
              chosen: tabs.index,
              onChosen: tabs.animateTo,
            ),
          ],
        ),
      ),
    );
  }
}

/// The top of the sheet while finding a section.
class _FindTop extends StatelessWidget {
  const _FindTop({
    required this.controller,
    required this.onChanged,
    required this.onStop,
  });

  final TextEditingController controller;
  final VoidCallback onChanged;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: _topPadding,
      child: Row(
        spacing: Tokens.space2,
        children: [
          IconButtonTheme(
            data: roundButtons(context),
            child: IconButton(
              // Not a ✕: the field has one, to clear it.
              icon: const Icon(Icons.arrow_back),
              tooltip: l10n.contentsFindStop,
              onPressed: onStop,
            ),
          ),
          Expanded(
            child: PdfSearchField(
              controller: controller,
              onChanged: onChanged,
              hint: l10n.contentsFind,
              autofocus: true,
            ),
          ),
        ],
      ),
    );
  }
}

/// Instead of a table of contents: the first pages, and a way to all of them.
class _NoContents extends StatelessWidget {
  const _NoContents({required this.document, required this.onShowPages});

  final OpenedDocument document;
  final VoidCallback onShowPages;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final decor = PageWickDecor.of(context);
    final count = document.pdf.pageCount;
    const picture = Size(78, 108);
    // The first page in the middle, on top; the next ones fanned out behind.
    Widget page(int number, double left, double top, double turn) => Positioned(
      left: left,
      top: top,
      child: Transform.rotate(
        angle: turn,
        child: PagePicture(
          document: document.pdf.document,
          pageNumber: number,
          size: picture,
        ),
      ),
    );
    return Center(
      // On a phone on its side it's taller than the sheet.
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(Tokens.space6),
        child: Column(
          children: [
            SizedBox(
              width: 196,
              height: 136,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  if (count > 1) page(2, 0, 16, -0.16),
                  if (count > 2) page(3, 118, 16, 0.16),
                  page(1, 59, 0, 0),
                ],
              ),
            ),
            const SizedBox(height: Tokens.space4),
            Text(
              l10n.contentsEmpty,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge,
            ),
            if (count > 1) ...[
              const SizedBox(height: Tokens.space2),
              Text(
                l10n.contentsEmptyPages(count),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 16,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: Tokens.space6),
              FilledButton.icon(
                icon: const Icon(Icons.grid_view),
                label: Text(l10n.contentsShowPages),
                style: FilledButton.styleFrom(
                  backgroundColor: decor.barMark,
                  foregroundColor: decor.onBarMark,
                  minimumSize: const Size(0, 56),
                ),
                onPressed: onShowPages,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
