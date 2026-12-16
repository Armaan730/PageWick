import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';
import '../../l10n/app_localizations.dart';
import '../settings/reading_defaults_provider.dart';

/// Opens the page grid. Returns the tapped page number, or null on Back.
Future<int?> showThumbnails(
  BuildContext context, {
  required PdfDocument document,
  required int currentPage,
}) => Navigator.of(context).push<int>(
  MaterialPageRoute(
    builder: (_) =>
        ThumbnailsScreen(document: document, currentPage: currentPage),
  ),
);

/// Grid layout shared by the screen and [thumbnailScrollOffset].
abstract final class ThumbnailGrid {
  static const maxTileWidth = 132.0;
  static const spacing = Tokens.space2;
  static const padding = Tokens.space3;

  /// A page preview plus its page number underneath.
  static const tileAspectRatio = 0.62;

  static int columnsFor(double width) => math.max(
    1,
    ((width - 2 * padding + spacing) / (maxTileWidth + spacing)).ceil(),
  );
}

/// How far to scroll so the row holding [pageNumber] starts at the top.
/// The grid builds lazily, so we can't ask an unbuilt tile to scroll itself
/// into view; we compute the row's position instead.
double thumbnailScrollOffset({
  required int pageNumber,
  required double gridWidth,
}) {
  final columns = ThumbnailGrid.columnsFor(gridWidth);
  final inner = gridWidth - 2 * ThumbnailGrid.padding;
  final tileWidth = (inner - (columns - 1) * ThumbnailGrid.spacing) / columns;
  final rowHeight =
      tileWidth / ThumbnailGrid.tileAspectRatio + ThumbnailGrid.spacing;
  final row = (pageNumber - 1) ~/ columns;
  return row * rowHeight;
}

class ThumbnailsScreen extends StatelessWidget {
  const ThumbnailsScreen({
    super.key,
    required this.document,
    required this.currentPage,
  });

  final PdfDocument document;
  final int currentPage;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final decor = PageWickDecor.of(context);
    // The same desk and bars as the reader it came from.
    return Scaffold(
      backgroundColor: decor.readerBackdrop,
      appBar: AppBar(
        title: Text(l10n.pagesTitle),
        backgroundColor: decor.barBackground,
        foregroundColor: decor.onBar,
        shape: Border(bottom: decor.barEdge),
        titleTextStyle: Theme.of(context).appBarTheme.titleTextStyle
            ?.copyWith(color: decor.onBar),
      ),
      body: LayoutBuilder(
        builder: (context, constraints) => _Grid(
          document: document,
          currentPage: currentPage,
          width: constraints.maxWidth,
        ),
      ),
    );
  }
}

class _Grid extends ConsumerStatefulWidget {
  const _Grid({
    required this.document,
    required this.currentPage,
    required this.width,
  });

  final PdfDocument document;
  final int currentPage;
  final double width;

  @override
  ConsumerState<_Grid> createState() => _GridState();
}

class _GridState extends ConsumerState<_Grid> {
  // Starts with the current page's row at the top, so it's in view at once.
  late final _scroll = ScrollController(
    initialScrollOffset: thumbnailScrollOffset(
      pageNumber: widget.currentPage,
      gridWidth: widget.width,
    ),
  );

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final decor = PageWickDecor.of(context);
    final labels = Theme.of(context).textTheme.labelMedium!
        .copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
    final pageColour = ref.watch(pageColourProvider);
    final filter = pageColour.filter;
    // A dark page on a black desk would have no edge.
    final edge = pageColour.isDark ? decor.barLine : null;
    final pageCount = widget.document.pages.length;
    final l10n = AppLocalizations.of(context);
    // Builds only the tiles on screen (plus a little margin), so a
    // 1000-page book doesn't render 1000 previews at once.
    return GridView.builder(
      controller: _scroll,
      padding: const EdgeInsets.all(ThumbnailGrid.padding),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: ThumbnailGrid.columnsFor(widget.width),
        mainAxisSpacing: ThumbnailGrid.spacing,
        crossAxisSpacing: ThumbnailGrid.spacing,
        childAspectRatio: ThumbnailGrid.tileAspectRatio,
      ),
      itemCount: pageCount,
      itemBuilder: (context, index) {
        final page = index + 1;
        final current = page == widget.currentPage;
        // Low resolution: these are small, and PDFium renders one page at
        // a time (PLAN.md, rule 3).
        final pdfPage = widget.document.pages[index];
        Widget preview = PdfPageView(
          document: widget.document,
          pageNumber: page,
          maximumDpi: 72,
          backgroundColor: Colors.white,
          // The frame and shadow are drawn outside the colour filter.
          decoration: const BoxDecoration(color: Colors.white),
        );
        if (filter != null) {
          preview = ColorFiltered(colorFilter: filter, child: preview);
        }
        // Shaped like the page, so the outline and shadow sit on its edges.
        preview = Center(
          child: AspectRatio(
            aspectRatio: pdfPage.width / pdfPage.height,
            child: DecoratedBox(
              decoration: BoxDecoration(boxShadow: [?decor.pageShadow]),
              position: DecorationPosition.background,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: current
                      ? Border.all(color: decor.barMark, width: 2)
                      : edge != null
                      ? Border.all(color: edge)
                      : null,
                ),
                position: DecorationPosition.foreground,
                child: preview,
              ),
            ),
          ),
        );
        // One TalkBack stop per tile: "Page 3 of 120", selected if current.
        return MergeSemantics(
          child: Semantics(
            selected: current,
            child: InkWell(
              onTap: () => Navigator.of(context).pop(page),
              borderRadius: BorderRadius.circular(Tokens.space1),
              child: Column(
                children: [
                  Expanded(child: preview),
                  const SizedBox(height: Tokens.space1),
                  Text(
                    '$page',
                    semanticsLabel: l10n.pageOfCount(page, pageCount),
                    style: labels.copyWith(
                      color: current ? decor.barMark : decor.onBar,
                      fontWeight: current ? FontWeight.w700 : FontWeight.w400,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
